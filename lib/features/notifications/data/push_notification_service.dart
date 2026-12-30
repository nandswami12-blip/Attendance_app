import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import 'notification_service.dart';

enum PushPermissionState {
  granted,
  denied,
  disabled,
  unconfigured,
}

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  try {
    if (Firebase.apps.isEmpty) {
      await Firebase.initializeApp();
    }
    await LocalNotificationHelper.init();

    // If FCM sent a data-only payload without a `notification` block, render it
    // locally so heads-up banners still appear even when the app is killed.
    if (message.notification == null) {
      final data = message.data;
      final type = (data['type'] as String?) ?? '';
      final title = (data['title'] as String?)?.trim() ?? '';
      final body = (data['body'] as String?)?.trim() ?? '';
      if (title.isNotEmpty || body.isNotEmpty) {
        final isChat = type == 'chat_message' ||
            type == 'broadcast' ||
            type == 'absent_reminder';
        final convId = (data['conversation_id'] as String?)?.trim() ?? '';
        final route = (data['route'] as String?)?.trim() ??
            (isChat ? '/my-chat' : '/notifications');
        await LocalNotificationHelper.showNotification(
          title: title.isNotEmpty ? title : 'નંદ કિશોર મંડળ લોયાધામ',
          body: body,
          isChat: isChat,
          payload: route,
          conversationId: convId.isNotEmpty ? convId : null,
          dedupeKey: message.messageId != null ? 'fcm:${message.messageId}' : null,
        );
      }
    }
  } catch (_) {
    // Firebase config files may not be added yet.
  }
}

class PushNotificationService {
  PushNotificationService._();
  static final PushNotificationService instance = PushNotificationService._();

  bool _initialized = false;
  bool _firebaseAvailable = false;
  String? _currentToken;
  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _openedAppSub;
  bool _initialMessageChecked = false;
  Future<PushPermissionState>? _inFlightPermissionRequest;

  bool get isFirebaseAvailable => _firebaseAvailable;

  String get _platformName {
    if (kIsWeb) return 'web';
    switch (defaultTargetPlatform) {
      case TargetPlatform.iOS:
      case TargetPlatform.macOS:
        return 'ios';
      default:
        return 'android';
    }
  }

  Future<void> init() async {
    if (_initialized) return;
    _initialized = true;
    await LocalNotificationHelper.init();

    try {
      if (Firebase.apps.isEmpty) {
        await Firebase.initializeApp();
      }
      _firebaseAvailable = Firebase.apps.isNotEmpty;
    } catch (e) {
      _firebaseAvailable = false;
      debugPrint('[PushNotificationService] Firebase not configured yet: $e');
      return;
    }

    if (!_firebaseAvailable) return;

    FirebaseMessaging.onBackgroundMessage(firebaseMessagingBackgroundHandler);

    try {
      await FirebaseMessaging.instance
          .setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
    } catch (_) {}

    _tokenRefreshSub?.cancel();
    _tokenRefreshSub = FirebaseMessaging.instance.onTokenRefresh.listen(
      (newToken) => _saveTokenToSupabase(newToken),
    );

    _foregroundSub?.cancel();
    _foregroundSub = FirebaseMessaging.onMessage.listen(_handleForegroundMessage);

    _openedAppSub?.cancel();
    _openedAppSub = FirebaseMessaging.onMessageOpenedApp.listen(_handleMessageTap);

    await checkInitialMessage();
    if (SupabaseConfig.isConfigured &&
        Supabase.instance.client.auth.currentUser != null) {
      unawaited(registerCurrentToken());
    }
  }

  String _buildRouteFromData(Map<String, dynamic> data) {
    final route = (data['route'] as String?)?.trim() ?? '';
    if (route.isEmpty) {
      final type = (data['type'] as String?) ?? '';
      if (type == 'chat_message' || type == 'broadcast' || type == 'absent_reminder') {
        return '/my-chat';
      }
      final eventId = (data['event_id'] as String?)?.trim() ?? '';
      if (eventId.isNotEmpty) return '/events/$eventId';
      return '/notifications';
    }
    if (route.startsWith('/chat/conversation/')) {
      final title = (data['conv_title'] as String?)?.trim() ?? '';
      final subtitle = (data['conv_subtitle'] as String?)?.trim() ?? '';
      if (title.isNotEmpty || subtitle.isNotEmpty) {
        return Uri(
          path: route,
          queryParameters: {
            if (title.isNotEmpty) 'title': title,
            if (subtitle.isNotEmpty) 'subtitle': subtitle,
          },
        ).toString();
      }
    }
    return route;
  }

  void _handleForegroundMessage(RemoteMessage msg) {
    final data = msg.data;
    final type = (data['type'] as String?) ?? '';
    final convId = (data['conversation_id'] as String?)?.trim() ?? '';

    if (type == 'chat_message' || type == 'broadcast') {
      if (SupabaseConfig.isConfigured &&
          Supabase.instance.client.auth.currentUser != null) {
        unawaited(
          Supabase.instance.client
              .rpc(
                'mark_messages_delivered',
                params: {
                  'p_conversation_id': convId.isNotEmpty ? convId : null,
                },
              )
              .then<void>((_) {})
              .catchError((_) {}),
        );
      }
    }

    // WhatsApp UX: don't pop up a banner for the exact chat currently open on screen
    if (type == 'chat_message' &&
        convId.isNotEmpty &&
        LocalNotificationHelper.activeConversationId == convId) {
      return;
    }

    final notif = msg.notification;
    final title =
        notif?.title ?? (data['title'] as String?) ?? 'નંદ કિશોર મંડળ લોયાધામ';
    final body = notif?.body ?? (data['body'] as String?) ?? '';
    if (title.isEmpty && body.isEmpty) return;

    final isChat = type == 'chat_message' ||
        type == 'broadcast' ||
        type == 'absent_reminder';
    final msgId = (data['message_id'] as String?)?.trim() ?? '';
    final eventId = (data['event_id'] as String?)?.trim() ?? '';
    final dedupeKey = msgId.isNotEmpty
        ? 'msg:$msgId'
        : eventId.isNotEmpty
            ? 'event:$eventId'
            : (msg.messageId != null ? 'fcm:${msg.messageId}' : null);

    if (convId.isNotEmpty) {
      LocalNotificationHelper.markFcmConversationShown(convId);
    }

    LocalNotificationHelper.showNotification(
      title: title,
      body: body,
      isChat: isChat,
      payload: _buildRouteFromData(data),
      conversationId: convId.isNotEmpty ? convId : null,
      dedupeKey: dedupeKey,
    );
  }

  void _handleMessageTap(RemoteMessage msg) {
    final route = _buildRouteFromData(msg.data);
    LocalNotificationHelper.handleTapPayload(route);
  }

  Future<void> checkInitialMessage() async {
    if (_initialMessageChecked || !_firebaseAvailable) return;
    _initialMessageChecked = true;
    try {
      final initialMsg = await FirebaseMessaging.instance.getInitialMessage();
      if (initialMsg != null) {
        _handleMessageTap(initialMsg);
      }
    } catch (_) {
      // Ignore
    }
  }

  Future<PushPermissionState> getPermissionState() async {
    if (!_firebaseAvailable) return PushPermissionState.unconfigured;
    try {
      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      switch (settings.authorizationStatus) {
        case AuthorizationStatus.authorized:
        case AuthorizationStatus.provisional:
          return PushPermissionState.granted;
        case AuthorizationStatus.denied:
          return PushPermissionState.denied;
        case AuthorizationStatus.notDetermined:
          return PushPermissionState.disabled;
      }
    } catch (_) {
      return PushPermissionState.unconfigured;
    }
  }

  Future<PushPermissionState> requestPermissionAndRegister() {
    if (_inFlightPermissionRequest != null) {
      return _inFlightPermissionRequest!;
    }
    final future = _requestPermissionAndRegisterImpl().whenComplete(() {
      _inFlightPermissionRequest = null;
    });
    _inFlightPermissionRequest = future;
    return future;
  }

  Future<PushPermissionState> _requestPermissionAndRegisterImpl() async {
    await LocalNotificationHelper.requestLocalPermission();

    if (!_firebaseAvailable) {
      await init();
    }
    if (!_firebaseAvailable) return PushPermissionState.unconfigured;

    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.authorized ||
          settings.authorizationStatus == AuthorizationStatus.provisional) {
        await registerCurrentToken();
        return PushPermissionState.granted;
      }
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        return PushPermissionState.denied;
      }
      return PushPermissionState.disabled;
    } catch (e) {
      debugPrint('[PushNotificationService] requestPermission failed: $e');
      return PushPermissionState.denied;
    }
  }

  Future<void> registerCurrentToken() async {
    if (!_firebaseAvailable || !SupabaseConfig.isConfigured) return;
    if (Supabase.instance.client.auth.currentUser == null) return;

    try {
      final settings =
          await FirebaseMessaging.instance.getNotificationSettings();
      final allowed =
          settings.authorizationStatus == AuthorizationStatus.authorized ||
              settings.authorizationStatus == AuthorizationStatus.provisional;
      if (!allowed) return;

      final token = await FirebaseMessaging.instance.getToken();
      if (token != null && token.isNotEmpty) {
        await _saveTokenToSupabase(token);
      }
    } catch (e) {
      debugPrint('[PushNotificationService] registerCurrentToken failed: $e');
    }
  }

  Future<void> _saveTokenToSupabase(String token) async {
    _currentToken = token;
    if (!SupabaseConfig.isConfigured) return;
    if (Supabase.instance.client.auth.currentUser == null) return;
    try {
      await Supabase.instance.client.rpc(
        'upsert_push_token',
        params: {
          'p_token': token,
          'p_platform': _platformName,
          'p_enabled': true,
        },
      );
    } catch (e) {
      debugPrint('[PushNotificationService] upsert_push_token failed: $e');
    }
  }

  Future<void> removeCurrentTokenOnLogout() async {
    if (!SupabaseConfig.isConfigured) return;
    if (Supabase.instance.client.auth.currentUser == null) return;

    try {
      var token = _currentToken;
      if (token == null && _firebaseAvailable) {
        token = await FirebaseMessaging.instance.getToken();
      }
      if (token != null && token.isNotEmpty) {
        await Supabase.instance.client.rpc(
          'remove_push_token',
          params: {'p_token': token},
        );
      }
    } catch (e) {
      debugPrint('[PushNotificationService] remove_push_token failed: $e');
    } finally {
      _currentToken = null;
    }
  }
}
