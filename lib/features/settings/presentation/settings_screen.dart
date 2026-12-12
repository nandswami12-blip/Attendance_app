import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/locale_controller.dart';
import '../../../core/models/app_user.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../../auth/presentation/auth_controller.dart';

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

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.settings,
            bottomContent: user != null
                ? Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(3),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(
                              color: AppColors.accentGold, width: 2.5),
                        ),
                        child: CircleAvatar(
                          radius: 34,
                          backgroundColor: Colors.white.withValues(alpha: 0.16),
                          foregroundColor: Colors.white,
                          child: Text(
                            user.name.isNotEmpty
                                ? user.name[0].toUpperCase()
                                : '?',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        user.name,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      Text(
                        _roleLabel(l10n, user.role),
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppColors.accentGold,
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
                  Card(
                    child: Column(
                      children: [
                        ListTile(
                          leading: const Icon(Icons.phone_outlined,
                              color: AppColors.primaryMaroon),
                          title: Text(user.mobileNumber),
                        ),
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.email_outlined,
                              color: AppColors.primaryMaroon),
                          title: Text(user.email),
                        ),
                        const Divider(height: 1),
                        const ListTile(
                          leading: Icon(Icons.verified_user_outlined,
                              color: AppColors.successGreen),
                          title: Text('Active Session'),
                          subtitle: Text(
                            'You stay signed in until you log out',
                            style: TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                Card(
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
                const SizedBox(height: 14),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        leading: const Icon(Icons.lock_outline,
                            color: AppColors.primaryMaroon),
                        title: Text(l10n.changePassword),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/change-password'),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.lock_reset_outlined,
                            color: AppColors.primaryMaroon),
                        title: Text(l10n.sendPasswordReset),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => context.push('/forgot-password'),
                      ),
                      if (user?.isMainAdmin == true) ...[
                        const Divider(height: 1),
                        ListTile(
                          leading: const Icon(Icons.backup_outlined,
                              color: AppColors.primaryMaroon),
                          title: Text(l10n.backupRestore),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () => context.push('/admin/backup'),
                        ),
                      ],
                      const Divider(height: 1),
                      ListTile(
                        leading: const Icon(Icons.info_outline,
                            color: AppColors.primaryMaroon),
                        title: Text(l10n.aboutMandal),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _showAboutDialog(context, l10n),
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
    );
  }
}
