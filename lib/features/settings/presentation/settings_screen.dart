import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/models/app_user.dart';
import '../../../core/services/app_update_service.dart';
import '../../../core/services/biometric_lock_service.dart';
import '../../../core/theme/theme_controller.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_providers.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../../notifications/data/notification_service.dart';
import '../../notifications/data/push_notification_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  String _roleLabel(AppLocalizations l10n, UserRole role) {
    switch (role) {
      case UserRole.mainAdmin:
        return l10n.roleMainAdmin;
      case UserRole.coAdmin:
        return l10n.roleCoAdmin;
      case UserRole.member:
        return l10n.roleMember;
    }
  }

  Future<void> _confirmLogout(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context)!;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.logoutConfirmTitle),
        content: Text(l10n.logoutConfirmMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(96, 42),
            ),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await ref.read(authRepositoryProvider).signOut();
      ref.read(currentAppUserProvider.notifier).clear();
      if (context.mounted) {
        context.go('/login');
      }
    }
  }

  void _showAboutDialog(BuildContext context, AppLocalizations l10n) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.appTitle, textAlign: TextAlign.center),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const MandalLogo(size: 90),
            const SizedBox(height: 12),
            Text(
              l10n.jaySwaminarayan,
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.primaryMaroon,
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'Version 1.0.0',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final currentLocale = ref.watch(localeControllerProvider);
    final user = ref.watch(currentAppUserProvider).valueOrNull;

    String? profilePhotoUrl;
    if (user != null) {
      if (user.memberId != null && user.memberId!.isNotEmpty) {
        final members = ref.watch(membersStreamProvider).valueOrNull;
        if (members != null) {
          for (final m in members) {
            if (m.id == user.memberId) {
              profilePhotoUrl = Member.normalizePhotoUrl(m.photoUrl) ??
                  Member.normalizePhotoUrl(m.chatPhotoUrl);
              break;
            }
          }
        }
      }
      if (profilePhotoUrl == null && user.isMainAdmin) {
        profilePhotoUrl = ref.watch(adminChatPhotoProvider).valueOrNull;
      }
    }

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: l10n.settings,
            bottomContent: user != null
                ? Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3.5),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: const LinearGradient(
                            colors: AppColors.goldMetallicGradient,
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.accentGold.withValues(alpha: 0.45),
                              blurRadius: 14,
                              spreadRadius: 1,
                            ),
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.35),
                              offset: const Offset(0, 4),
                              blurRadius: 6,
                            ),
                          ],
                        ),
                        child: CircleAvatar(
                          radius: 34,
                          backgroundColor: AppColors.primaryDarkMaroon,
                          child: profilePhotoUrl != null
                              ? ClipOval(
                                  child: Image.network(
                                    profilePhotoUrl,
                                    width: 68,
                                    height: 68,
                                    fit: BoxFit.cover,
                                    alignment: const Alignment(0, -0.78),
                                    errorBuilder: (_, __, ___) => Embossed3DText(
                                      user.name.isNotEmpty
                                          ? user.name[0].toUpperCase()
                                          : '?',
                                      fontSize: 28,
                                      isGold: true,
                                    ),
                                  ),
                                )
                              : Embossed3DText(
                                  user.name.isNotEmpty
                                      ? user.name[0].toUpperCase()
                                      : '?',
                                  fontSize: 28,
                                  isGold: true,
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Embossed3DText(
                        user.name,
                        fontSize: 19,
                        isGold: true,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _roleLabel(l10n, user.role),
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.goldLight,
                        ),
                      ),
                    ],
                  )
                : null,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (user != null) ...[
                  Animated3DEntrance(
                    index: 0,
                    child: Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: Icon(
                            Icons.phone_outlined,
                            color: AppColors.isDark(context)
                                ? AppColors.goldLight
                                : AppColors.primaryMaroon,
                          ),
                          title: Text(user.mobileNumber),
                        ),
                        if (user.email.trim().isNotEmpty &&
                            !user.email
                                .trim()
                                .toLowerCase()
                                .endsWith('@loyadham.app')) ...[
                          const Divider(height: 1),
                          ListTile(
                            leading: Icon(
                              Icons.email_outlined,
                              color: AppColors.isDark(context)
                                  ? AppColors.goldLight
                                  : AppColors.primaryMaroon,
                            ),
                            title: Text(user.email.trim()),
                          ),
                        ],
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.verified_user_outlined,
                              color: AppColors.successGreen),
                          title: Text(
                            l10n.localeName == 'gu'
                                ? 'સક્રિય સેશન'
                                : 'Active Session',
                          ),
                          subtitle: Text(
                            l10n.localeName == 'gu'
                                ? 'લોગઆઉટ ન કરો ત્યાં સુધી તમે સાઇન ઇન રહેશો'
                                : 'You stay signed in until you log out',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        if (user.isMainAdmin) ...[
                          const Divider(height: 1),
                          _BiometricLockSwitchTile(
                            isGu: l10n.localeName == 'gu',
                          ),
                        ],
                      ],
                    ),
                  ),
                  ),
                  const SizedBox(height: 14),
                ],
                Animated3DEntrance(
                  index: 1,
                  child: Card(
                    child: SwitchListTile(
                      secondary: Icon(
                        AppColors.isDark(context)
                            ? Icons.dark_mode_rounded
                            : Icons.light_mode_rounded,
                        color: AppColors.isDark(context)
                            ? AppColors.goldLight
                            : AppColors.primaryMaroon,
                      ),
                      title: Text(
                        l10n.localeName == 'gu' ? 'ડાર્ક મોડ (Dark Mode)' : 'Dark Mode',
                      ),
                      subtitle: Text(
                        l10n.localeName == 'gu'
                            ? 'રાત્રે આંખોને આરામદાયક ડાર્ક થીમ'
                            : 'Switch between Light and Dark theme',
                        style: const TextStyle(fontSize: 12),
                      ),
                      value: ref.watch(themeControllerProvider) == ThemeMode.dark,
                      activeThumbColor: AppColors.isDark(context)
                          ? AppColors.goldBright
                          : AppColors.primaryMaroon,
                      onChanged: (_) =>
                          ref.read(themeControllerProvider.notifier).toggle(),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Animated3DEntrance(
                  index: 1,
                  child: Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.selectLanguage,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.english),
                          trailing: currentLocale.languageCode == 'en'
                              ? const Icon(Icons.check_circle,
                                  color: AppColors.successGreen)
                              : const Icon(Icons.radio_button_unchecked),
                          onTap: () {
                            ref
                                .read(localeControllerProvider.notifier)
                                .setLocale(const Locale('en'));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('Language set to English')),
                            );
                          },
                        ),
                        const Divider(height: 1),
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          title: Text(l10n.gujarati),
                          trailing: currentLocale.languageCode == 'gu'
                              ? const Icon(Icons.check_circle,
                                  color: AppColors.successGreen)
                              : const Icon(Icons.radio_button_unchecked),
                          onTap: () {
                            ref
                                .read(localeControllerProvider.notifier)
                                .setLocale(const Locale('gu'));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('ભાષા ગુજરાતી પસંદ થઈ')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                ),
                ),
                const SizedBox(height: 14),
                const Animated3DEntrance(
                  index: 2,
                  child: _PushNotificationSettingsCard(),
                ),
                const SizedBox(height: 14),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          Icons.lock_outline,
                          color: AppColors.isDark(context)
                              ? AppColors.goldLight
                              : AppColors.primaryMaroon,
                        ),
                        title: Text(l10n.changePassword),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/change-password'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.lock_reset_outlined,
                          color: AppColors.isDark(context)
                              ? AppColors.goldLight
                              : AppColors.primaryMaroon,
                        ),
                        title: Text(l10n.sendPasswordReset),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/forgot-password'),
                      ),
                      if (user?.isMainAdmin == true) ...[
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.backup_outlined,
                            color: AppColors.isDark(context)
                                ? AppColors.goldLight
                                : AppColors.primaryMaroon,
                          ),
                          title: Text(l10n.backupRestore),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/admin/backup'),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: Icon(
                            Icons.upload_file_outlined,
                            color: AppColors.isDark(context)
                                ? AppColors.goldLight
                                : AppColors.primaryMaroon,
                          ),
                          title: Text(l10n.localeName == 'gu'
                              ? 'એપ અપડેટ જાહેર કરો (Admin)'
                              : 'Publish App Update (Admin)'),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () =>
                              AppUpdateService.showPublishUpdateDialog(context),
                        ),
                      ],
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.system_update_outlined,
                          color: AppColors.isDark(context)
                              ? AppColors.goldLight
                              : AppColors.primaryMaroon,
                        ),
                        title: Text(l10n.localeName == 'gu'
                            ? 'એપ અપડેટ તપાસો'
                            : 'Check for App Update'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => AppUpdateService.checkAndPrompt(
                          context,
                          manual: true,
                        ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: Icon(
                          Icons.info_outline,
                          color: AppColors.isDark(context)
                              ? AppColors.goldLight
                              : AppColors.primaryMaroon,
                        ),
                        title: Text(l10n.aboutMandal),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showRoyalAboutMandalDialog(
                          context,
                          appTitle: l10n.appTitle,
                          jaySwaminarayan: l10n.jaySwaminarayan,
                          isGu: l10n.localeName == 'gu',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                ElevatedButton.icon(
                  onPressed: () => _confirmLogout(context, ref),
                  icon: const Icon(Icons.logout),
                  label: Text(l10n.logout),
                ),
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _PushNotificationSettingsCard extends StatefulWidget {
  const _PushNotificationSettingsCard();

  @override
  State<_PushNotificationSettingsCard> createState() =>
      _PushNotificationSettingsCardState();
}

class _PushNotificationSettingsCardState
    extends State<_PushNotificationSettingsCard> with WidgetsBindingObserver {
  static const MethodChannel _deviceChannel =
      MethodChannel('mandal/device_settings');

  PushPermissionState _state = PushPermissionState.disabled;
  bool _loading = true;
  bool _batteryUnrestricted = true;
  bool _testingPush = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadState();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadState();
    }
  }

  Future<void> _loadState() async {
    final s = await PushNotificationService.instance.getPermissionState();
    var unrestricted = true;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        unrestricted = await _deviceChannel
                .invokeMethod<bool>('isIgnoringBatteryOptimizations') ??
            true;
      } catch (_) {}
    }
    if (!mounted) return;
    setState(() {
      _state = s;
      _batteryUnrestricted = unrestricted;
      _loading = false;
    });
  }

  Future<void> _requestPermission() async {
    setState(() => _loading = true);
    final s =
        await PushNotificationService.instance.requestPermissionAndRegister();
    if (!mounted) return;
    setState(() {
      _state = s;
      _loading = false;
    });
  }

  Future<void> _requestBatteryUnrestricted() async {
    try {
      await _deviceChannel.invokeMethod<bool>('requestIgnoreBatteryOptimizations');
    } catch (_) {}
  }

  Future<void> _openSystemNotificationSettings() async {
    try {
      await _deviceChannel.invokeMethod<bool>('openAppNotificationSettings');
    } catch (_) {}
  }

  Future<void> _sendTestPush(bool isGu) async {
    if (_testingPush) return;
    setState(() => _testingPush = true);
    try {
      await PushNotificationService.instance.requestPermissionAndRegister();
      var fcmSent = 0;
      var tokensFound = 0;
      var fcmConfigured = true;
      if (SupabaseConfig.isConfigured) {
        final res = await Supabase.instance.client.functions.invoke(
          'send-push-notification',
          body: const {'kind': 'test_push'},
        );
        final data = res.data;
        if (data is Map) {
          if (data['sent'] != null) {
            fcmSent = (data['sent'] as num).toInt();
          }
          if (data['tokens_found'] != null) {
            tokensFound = (data['tokens_found'] as num).toInt();
          }
          if (data['fcm_configured'] is bool) {
            fcmConfigured = data['fcm_configured'] as bool;
          }
        }
      }
      if (fcmSent == 0) {
        await LocalNotificationHelper.showNotification(
          title: isGu
              ? '🔔 લોકલ ટેસ્ટ નોટિફિકેશન'
              : '🔔 Local Test Notification',
          body: isGu
              ? 'જય સ્વામિનારાયણ 🙏 તમારા ફોનમાં અવાજ અને બેનર બરાબર ચાલે છે.'
              : 'Jay Swaminarayan 🙏 Notification banner & sound work on this phone.',
          isChat: true,
          payload: '/notifications',
        );
      }
      if (!mounted) return;
      final String msg;
      if (fcmSent > 0) {
        msg = isGu
            ? 'ટેસ્ટ Push નોટિફિકેશન મોકલ્યું છે ($fcmSent ડિવાઇસ)!'
            : 'Test FCM Push sent to $fcmSent device(s)!';
      } else if (!fcmConfigured) {
        msg = isGu
            ? 'Supabase માં FCM Secrets (FCM_PROJECT_ID / FCM_CLIENT_EMAIL / FCM_PRIVATE_KEY) સેટ નથી.'
            : 'FCM Secrets are missing in Supabase Edge Functions.';
      } else if (tokensFound == 0) {
        msg = isGu
            ? 'આ ફોનનું Push ટોકન રજીસ્ટર નથી — ઉપર નોટિફિકેશન ચાલુ કરો.'
            : 'No push token registered for this phone — enable permission above.';
      } else {
        msg = isGu
            ? 'લોકલ ટેસ્ટ નોટિફિકેશન મોકલ્યું (FCM ચેક કરો).'
            : 'Local test notification shown (check FCM configuration).';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: fcmSent > 0
              ? AppColors.successGreen
              : AppColors.warningOrange,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(isGu ? 'ટેસ્ટ નિષ્ફળ: $e' : 'Test failed: $e'),
          backgroundColor: AppColors.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _testingPush = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final isAndroid = !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
    final String statusText;
    final Color statusColor;
    final IconData statusIcon;

    switch (_state) {
      case PushPermissionState.granted:
        statusText = l10n.pushStatusGranted;
        statusColor = AppColors.successGreen;
        statusIcon = Icons.notifications_active_outlined;
      case PushPermissionState.denied:
        statusText = l10n.pushStatusDenied;
        statusColor = AppColors.errorRed;
        statusIcon = Icons.notifications_off_outlined;
      case PushPermissionState.disabled:
        statusText = l10n.pushStatusDisabled;
        statusColor = AppColors.warningOrange;
        statusIcon = Icons.notifications_paused_outlined;
      case PushPermissionState.unconfigured:
        statusText = l10n.pushStatusUnconfigured;
        statusColor = AppColors.textSecondary;
        statusIcon = Icons.notifications_none;
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(statusIcon, color: statusColor),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        l10n.pushNotificationsTitle,
                        style: const TextStyle(
                          fontSize: 15.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _loading ? '...' : statusText,
                        style: TextStyle(fontSize: 12.5, color: statusColor),
                      ),
                    ],
                  ),
                ),
                if (isAndroid)
                  IconButton(
                    icon: const Icon(Icons.tune_rounded,
                        color: AppColors.primaryMaroon, size: 20),
                    tooltip: isGu
                        ? 'ફોન નોટિફિકેશન સેટિંગ્સ'
                        : 'System Notification Settings',
                    onPressed: _openSystemNotificationSettings,
                  ),
              ],
            ),
            if (!_loading &&
                (_state == PushPermissionState.disabled ||
                    _state == PushPermissionState.denied)) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _requestPermission,
                  icon: const Icon(Icons.notifications_active_outlined, size: 18),
                  label: Text(l10n.enableNotifications),
                ),
              ),
            ],
            if (!_loading) ...[
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: _testingPush ? null : () => _sendTestPush(isGu),
                  icon: _testingPush
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_to_mobile_rounded, size: 18),
                  label: Text(
                    isGu ? 'ટેસ્ટ નોટિફિકેશન મોકલો' : 'Send Test Notification',
                  ),
                ),
              ),
            ],
            if (!_loading && isAndroid) ...[
              const Divider(height: 20),
              Row(
                children: [
                  Icon(
                    _batteryUnrestricted
                        ? Icons.battery_saver_rounded
                        : Icons.battery_alert_rounded,
                    color: _batteryUnrestricted
                        ? AppColors.successGreen
                        : AppColors.warningOrange,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _batteryUnrestricted
                          ? (isGu
                              ? 'બેકગ્રાઉન્ડ બેટરી છૂટ ચાલુ છે (નોટિફિકેશન સમયસર આવશે)'
                              : 'Unrestricted battery enabled (reliable alerts)')
                          : (isGu
                              ? 'MI/Vivo/Oppo જેવા ફોનમાં નોટિફિકેશન અને અલાર્મ ન અટકે તે માટે Unrestricted Battery પસંદ કરો.'
                              : 'Allow Unrestricted battery so background alerts & alarms arrive on time.'),
                      style: TextStyle(
                        fontSize: 12,
                        color: _batteryUnrestricted
                            ? AppColors.successGreen
                            : AppColors.textMuted(context),
                      ),
                    ),
                  ),
                ],
              ),
              if (!_batteryUnrestricted) ...[
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _requestBatteryUnrestricted,
                    style: ElevatedButton.styleFrom(
                      minimumSize: const Size.fromHeight(40),
                    ),
                    icon: const Icon(Icons.bolt_rounded, size: 18),
                    label: Text(
                      isGu
                          ? 'બેટરી છૂટ ચાલુ કરો (Unrestricted)'
                          : 'Allow Unrestricted Battery',
                    ),
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _BiometricLockSwitchTile extends StatefulWidget {
  final bool isGu;

  const _BiometricLockSwitchTile({required this.isGu});

  @override
  State<_BiometricLockSwitchTile> createState() =>
      _BiometricLockSwitchTileState();
}

class _BiometricLockSwitchTileState extends State<_BiometricLockSwitchTile> {
  bool _enabled = false;
  bool _loaded = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final val = await BiometricLockService.isEnabled();
    if (mounted) {
      setState(() {
        _enabled = val;
        _loaded = true;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SwitchListTile(
      secondary: Icon(
        Icons.fingerprint_rounded,
        color: AppColors.isDark(context)
            ? AppColors.goldLight
            : AppColors.primaryMaroon,
      ),
      title: Text(
        widget.isGu ? 'ફિંગરપ્રિન્ટ / Face ID લોક' : 'Biometric App Lock',
      ),
      subtitle: Text(
        widget.isGu
            ? 'Main Admin માટે એપ ખોલતી વખતે લોક'
            : 'Require biometric/PIN when opening app',
        style: const TextStyle(fontSize: 12),
      ),
      value: _enabled,
      activeThumbColor: AppColors.isDark(context)
          ? AppColors.goldBright
          : AppColors.primaryMaroon,
      onChanged: !_loaded
          ? null
          : (val) async {
              if (val) {
                final ok = await BiometricLockService.authenticate(
                  isGu: widget.isGu,
                );
                if (!ok) return;
              }
              await BiometricLockService.setEnabled(val);
              if (mounted) {
                setState(() => _enabled = val);
              }
            },
    );
  }
}
