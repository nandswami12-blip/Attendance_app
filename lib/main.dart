import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'core/config/supabase_config.dart';
import 'core/l10n/locale_controller.dart';
import 'core/models/app_user.dart';
import 'core/router/app_router.dart';
import 'core/services/biometric_lock_service.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'core/widgets/offline_banner_overlay.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/presentation/auth_controller.dart';
import 'features/attendance/data/attendance_repository.dart';
import 'features/attendance/data/offline_attendance_queue.dart';
import 'features/chat/data/chat_providers.dart';
import 'features/chat/data/chat_repository.dart';
import 'features/chat/domain/chat_conversation.dart';
import 'features/notifications/data/notification_service.dart';
import 'features/notifications/data/push_notification_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.portraitUp,
    DeviceOrientation.portraitDown,
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);

  // Global crash guard so unexpected errors never crash the app silently
  FlutterError.onError = (details) {
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('[UncaughtError] $error');
    return true;
  };
  ErrorWidget.builder = (details) {
    return Material(
      color: const Color(0xFFFFF8EC),
      child: Center(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(
                Icons.temple_hindu_rounded,
                color: Color(0xFF7A1C1C),
                size: 36,
              ),
              SizedBox(height: 8),
              Text(
                '🙏 જય સ્વામિનારાયણ\nઆ ભાગ લોડ કરવામાં નાની તકલીફ આવી.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: Color(0xFF7A1C1C),
                  fontWeight: FontWeight.w600,
                  fontSize: 13.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  };

  if (SupabaseConfig.isConfigured) {
    try {
      await Supabase.initialize(
        url: SupabaseConfig.url,
        anonKey: SupabaseConfig.anonKey,
      );
    } catch (e) {
      debugPrint('[Startup] Supabase.initialize failed: $e');
    }
  }

  try {
    await PushNotificationService.instance.init();
  } catch (e) {
    debugPrint('[Startup] PushNotificationService.init failed: $e');
  }

  final prefs = await SharedPreferences.getInstance();

  runApp(
    ProviderScope(
      overrides: [
        sharedPreferencesProvider.overrideWithValue(prefs),
      ],
      child: const NandKishorMandalApp(),
    ),
  );
}

class NandKishorMandalApp extends ConsumerStatefulWidget {
  const NandKishorMandalApp({super.key});

  @override
  ConsumerState<NandKishorMandalApp> createState() =>
      _NandKishorMandalAppState();
}

class _NandKishorMandalAppState extends ConsumerState<NandKishorMandalApp>
    with WidgetsBindingObserver {
  StreamSubscription<AuthState>? _authSub;
  StreamSubscription<List<Map<String, dynamic>>>? _mainAdminDeviceSub;
  String? _watchedDeviceUid;
  String? _biometricCheckedUid;
  bool _biometricLocked = false;
  bool _biometricPromptInProgress = false;
  DateTime? _lastBiometricUnlockAt;
  String? _pendingNotificationRoute;
  String? _watchedUid;
  bool _memberChatPrimed = false;
  bool _inboxChatPrimed = false;
  final Map<String, int> _lastSeenConvMsgMs = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    LocalNotificationHelper.setOnNotificationTap(_handleNotificationTap);
    if (SupabaseConfig.isConfigured) {
      _authSub = Supabase.instance.client.auth.onAuthStateChange.listen((data) {
        if (data.event == AuthChangeEvent.passwordRecovery &&
            mounted &&
            !AuthRepository.isPerformingInlineOtpReset) {
          ref.read(appRouterProvider).go('/change-password');
        }
        if ((data.event == AuthChangeEvent.tokenRefreshed ||
                data.event == AuthChangeEvent.signedIn) &&
            data.session != null) {
          Supabase.instance.client.realtime.setAuth(data.session!.accessToken);
        }
      });
    }
  }

  void _handleNotificationTap(String route) {
    final user = ref.read(currentAppUserProvider).valueOrNull;
    if (user == null) {
      _pendingNotificationRoute = route;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(appRouterProvider).push(route);
    });
  }

  Future<void> _checkMainAdminBiometric(AppUser? user, {bool forcePrompt = false}) async {
    if (user == null || !user.isMainAdmin) {
      if (_biometricLocked && mounted) {
        setState(() => _biometricLocked = false);
      }
      _biometricCheckedUid = null;
      return;
    }
    if (_biometricPromptInProgress) return;
    if (forcePrompt &&
        _lastBiometricUnlockAt != null &&
        DateTime.now().difference(_lastBiometricUnlockAt!).inSeconds < 5) {
      return;
    }
    if (!forcePrompt && _biometricCheckedUid == user.uid) return;
    _biometricCheckedUid = user.uid;
    final enabled = await BiometricLockService.isEnabled();
    if (!enabled || !mounted) return;
    _biometricPromptInProgress = true;
    setState(() => _biometricLocked = true);
    final isGu = ref.read(localeControllerProvider).languageCode == 'gu';
    final ok = await BiometricLockService.authenticate(isGu: isGu);
    _biometricPromptInProgress = false;
    if (ok && mounted) {
      _lastBiometricUnlockAt = DateTime.now();
      setState(() => _biometricLocked = false);
    }
  }

  void _resetChatWatchState(String? uid) {
    if (_watchedUid == uid) return;
    _watchedUid = uid;
    _memberChatPrimed = false;
    _inboxChatPrimed = false;
    _lastSeenConvMsgMs.clear();
    if (uid != null && SupabaseConfig.isConfigured) {
      final platform =
          defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      unawaited(ref.read(chatRepositoryProvider).markMessagesDelivered());
      unawaited(
        ref
            .read(chatRepositoryProvider)
            .markMemberAppInstalled(platform: platform),
      );
      unawaited(PushNotificationService.instance.requestPermissionAndRegister());
      unawaited(
        OfflineAttendanceQueue.syncAll(ref.read(attendanceRepositoryProvider)),
      );
    }
  }

  void _syncMainAdminDeviceWatcher(AppUser? user) {
    final targetUid =
        (user != null && user.isMainAdmin && SupabaseConfig.isConfigured)
            ? user.uid
            : null;
    if (_watchedDeviceUid == targetUid) return;
    _watchedDeviceUid = targetUid;
    _mainAdminDeviceSub?.cancel();
    _mainAdminDeviceSub = null;
    if (targetUid == null) return;

    _mainAdminDeviceSub = resilientRealtimeStream(
      () => Supabase.instance.client
          .from('users')
          .stream(primaryKey: ['id'])
          .eq('id', targetUid),
    ).listen((rows) async {
      if (!mounted || rows.isEmpty) return;
      final remoteDevice =
          (rows.first['active_device_id'] as String? ?? '').trim();
      if (remoteDevice.isEmpty) return;
      final myDevice =
          await ref.read(authRepositoryProvider).getOrCreateDeviceId();
      if (remoteDevice != myDevice && mounted) {
        await ref.read(authRepositoryProvider).signOut();
        ref.read(currentAppUserProvider.notifier).clear();
        ref.read(appRouterProvider).go('/login');
      }
    });
  }

  void _maybeNotifyMemberChat(ChatConversation? conv, {AppUser? user}) {
    if (conv == null) {
      _memberChatPrimed = true;
      return;
    }
    if (conv.memberUnreadCount > 0 &&
        conv.lastSenderRole != 'member' &&
        !(user?.role == UserRole.coAdmin && conv.lastSenderRole == 'co_admin') &&
        !conv.isLastMessageDelivered) {
      unawaited(
        ref
            .read(chatRepositoryProvider)
            .markMessagesDelivered(conversationId: conv.id),
      );
    }
    final msgMs = conv.lastMessageAt?.millisecondsSinceEpoch ?? 0;
    if (!_memberChatPrimed) {
      _memberChatPrimed = true;
      _lastSeenConvMsgMs[conv.id] = msgMs;
      return;
    }
    final prevMs = _lastSeenConvMsgMs[conv.id] ?? 0;
    _lastSeenConvMsgMs[conv.id] = msgMs;
    if (msgMs <= prevMs || conv.memberUnreadCount <= 0) return;
    if (conv.lastSenderRole == 'member') return;
    if (user?.role == UserRole.coAdmin && conv.lastSenderRole == 'co_admin') {
      return;
    }
    if (LocalNotificationHelper.activeConversationId == conv.id) return;
    if (LocalNotificationHelper.wasFcmConversationRecentlyShown(conv.id)) {
      return;
    }

    final route = conv.isCoAdminChannel
        ? '/my-chat?channel=co_admin'
        : '/my-chat?channel=main_admin';
    LocalNotificationHelper.showNotification(
      title: conv.isCoAdminChannel
          ? '💬 સહ-એડમિન • નંદ કિશોર મંડળ'
          : '💬 નંદ કિશોર મંડળ',
      body: conv.lastMessagePreview?.isNotEmpty == true
          ? conv.lastMessagePreview!
          : 'નવો સંદેશ આવ્યો છે',
      isChat: true,
      payload: route,
      conversationId: conv.id,
      dedupeKey: 'rt_msg:${conv.id}:$msgMs',
    );
  }

  void _maybeNotifyInboxChats(List<ChatConversation> list, {AppUser? user}) {
    if (!_inboxChatPrimed) {
      _inboxChatPrimed = true;
      for (final conv in list) {
        _lastSeenConvMsgMs[conv.id] =
            conv.lastMessageAt?.millisecondsSinceEpoch ?? 0;
      }
      return;
    }
    final isMainAdmin = user?.role == UserRole.mainAdmin;
    for (final conv in list) {
      final isIncomingForCaller = conv.lastSenderRole == 'member' ||
          (isMainAdmin && conv.lastSenderRole == 'co_admin');
      if (conv.adminUnreadCount > 0 &&
          isIncomingForCaller &&
          !conv.isLastMessageDelivered) {
        unawaited(
          ref
              .read(chatRepositoryProvider)
              .markMessagesDelivered(conversationId: conv.id),
        );
      }
      final msgMs = conv.lastMessageAt?.millisecondsSinceEpoch ?? 0;
      final prevMs = _lastSeenConvMsgMs[conv.id] ?? 0;
      _lastSeenConvMsgMs[conv.id] = msgMs;
      if (msgMs <= prevMs || conv.adminUnreadCount <= 0) continue;
      if (!isIncomingForCaller) continue;
      if (LocalNotificationHelper.activeConversationId == conv.id) continue;
      if (LocalNotificationHelper.wasFcmConversationRecentlyShown(conv.id)) {
        continue;
      }

      final name = conv.memberName?.isNotEmpty == true
          ? conv.memberName!
          : 'Member';
      final numLabel =
          conv.memberNumber != null ? ' (#${conv.memberNumber})' : '';
      final vibhagLabel = conv.memberVibhag?.isNotEmpty == true
          ? ' • વિભાગ ${conv.memberVibhag}'
          : '';
      final route = Uri(
        path: '/chat/conversation/${conv.id}',
        queryParameters: {
          'title': '$name$vibhagLabel',
          if (conv.memberNumber != null) 'subtitle': '#${conv.memberNumber}',
        },
      ).toString();

      LocalNotificationHelper.showNotification(
        title: '💬 $name$numLabel$vibhagLabel',
        body: conv.lastMessagePreview?.isNotEmpty == true
            ? conv.lastMessagePreview!
            : 'નવો સંદેશ આવ્યો છે',
        isChat: true,
        payload: route,
        conversationId: conv.id,
        dedupeKey: 'rt_msg:${conv.id}:$msgMs',
      );
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && SupabaseConfig.isConfigured) {
      _syncRealtimeTokenOnResume();
      final user = ref.read(currentAppUserProvider).valueOrNull;
      if (user?.isMainAdmin == true) {
        _checkMainAdminBiometric(user, forcePrompt: true);
      }
    }
  }

  Future<void> _syncRealtimeTokenOnResume() async {
    try {
      await SupabaseConfig.ensureFreshSession();
      if (Supabase.instance.client.auth.currentSession == null) {
        if (mounted && ref.read(currentAppUserProvider).valueOrNull != null) {
          ref.read(currentAppUserProvider.notifier).clear();
          ref.read(appRouterProvider).go('/login');
        }
        return;
      }
      final currentUser = ref.read(currentAppUserProvider).valueOrNull;
      if (currentUser?.isMainAdmin == true) {
        final validDevice = await ref
            .read(authRepositoryProvider)
            .isCurrentMainAdminDeviceValid();
        if (!validDevice && mounted) {
          await ref.read(authRepositoryProvider).signOut();
          ref.read(currentAppUserProvider.notifier).clear();
          ref.read(appRouterProvider).go('/login');
          return;
        }
      }
      final platform =
          defaultTargetPlatform == TargetPlatform.iOS ? 'ios' : 'android';
      unawaited(ref.read(chatRepositoryProvider).markMessagesDelivered());
      unawaited(
        ref
            .read(chatRepositoryProvider)
            .markMemberAppInstalled(platform: platform),
      );
      unawaited(PushNotificationService.instance.requestPermissionAndRegister());
      unawaited(
        OfflineAttendanceQueue.syncAll(ref.read(attendanceRepositoryProvider)),
      );
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _mainAdminDeviceSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final locale = ref.watch(localeControllerProvider);
    final themeMode = ref.watch(themeControllerProvider);
    final router = ref.watch(appRouterProvider);
    final currentUser = ref.watch(currentAppUserProvider).valueOrNull;

    _resetChatWatchState(currentUser?.uid);
    _syncMainAdminDeviceWatcher(currentUser);
    _checkMainAdminBiometric(currentUser);

    ref.listen<AsyncValue<AppUser?>>(currentAppUserProvider, (prev, next) {
      final user = next.valueOrNull;
      final pending = _pendingNotificationRoute;
      if (user != null && pending != null) {
        _pendingNotificationRoute = null;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          ref.read(appRouterProvider).push(pending);
        });
      }
    });

    if (currentUser != null) {
      ref.watch(appNotificationsStreamProvider);
      if (currentUser.role == UserRole.member) {
        ref.listen<AsyncValue<ChatConversation?>>(
          myChatConversationProvider,
          (_, next) {
            final conv = next.valueOrNull;
            if (next.hasValue) {
              _maybeNotifyMemberChat(conv, user: currentUser);
            }
          },
        );
        ref.listen<AsyncValue<List<ChatConversation>>>(
          myCoAdminChatConversationsProvider,
          (_, next) {
            final list = next.valueOrNull;
            if (list != null) {
              for (final conv in list) {
                _maybeNotifyMemberChat(conv, user: currentUser);
              }
            }
          },
        );
      } else {
        if (currentUser.role == UserRole.coAdmin) {
          ref.listen<AsyncValue<ChatConversation?>>(
            myChatConversationProvider,
            (_, next) {
              final conv = next.valueOrNull;
              if (next.hasValue) {
                _maybeNotifyMemberChat(conv, user: currentUser);
              }
            },
          );
        }
        ref.listen<AsyncValue<List<ChatConversation>>>(
          chatInboxConversationsProvider,
          (_, next) {
            final list = next.valueOrNull;
            if (list != null) {
              _maybeNotifyInboxChats(list, user: currentUser);
            }
          },
        );
      }
    }

    return MaterialApp.router(
      debugShowCheckedModeBanner: false,
      title: 'NAND KISHOR MANDAL LOYADHAM',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: themeMode,
      locale: locale,
      supportedLocales: const [
        Locale('en'),
        Locale('gu'),
      ],
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: router,
      builder: (context, child) {
        final content = OfflineBannerOverlay(
          child: child ?? const SizedBox.shrink(),
        );
        if (!_biometricLocked || currentUser?.isMainAdmin != true) {
          return content;
        }
        final isGu = locale.languageCode == 'gu';
        return Stack(
          children: [
            content,
            Positioned.fill(
              child: Material(
                color: const Color(0xFF4A0E0E),
                child: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(28),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.fingerprint_rounded,
                            size: 72,
                            color: Color(0xFFFBE7A1),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            isGu
                                ? 'મુખ્ય એડમિન સુરક્ષા લોક'
                                : 'Main Admin Security Lock',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            isGu
                                ? 'એપ ખોલવા માટે ફિંગરપ્રિન્ટ, Face ID અથવા PIN થી અનલોક કરો'
                                : 'Unlock with Fingerprint, Face ID, or PIN to continue',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13.5,
                              color: Color(0xFFF3D88B),
                            ),
                          ),
                          const SizedBox(height: 24),
                          ElevatedButton.icon(
                            onPressed: () => _checkMainAdminBiometric(
                              currentUser,
                              forcePrompt: true,
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFFD4AF37),
                              foregroundColor: const Color(0xFF4A0E0E),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 24,
                                vertical: 12,
                              ),
                            ),
                            icon: const Icon(Icons.lock_open_rounded),
                            label: Text(isGu ? 'અનલોક કરો' : 'Unlock App'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
