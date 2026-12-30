import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../communication/data/communication_repository.dart';
import '../../communication/domain/communication_models.dart';
import '../data/member_repository.dart';
import '../domain/member_model.dart';
import 'widgets/member_id_card_dialog.dart';

class MemberDetailsScreen extends ConsumerWidget {
  final Member member;

  const MemberDetailsScreen({super.key, required this.member});

  static String _formatAppActiveSubtitle(Member m, bool isGu) {
    final platform = (m.appPlatform ?? '').trim();
    final platformLabel =
        platform.isNotEmpty ? ' • ${platform.toUpperCase()}' : '';
    final dt = m.lastAppActiveAt?.toLocal();
    if (dt == null) {
      return isGu
          ? 'ફોનમાં એપ ઇન્સ્ટોલ છે ✓$platformLabel'
          : 'Installed & active$platformLabel';
    }
    final d = '${dt.day.toString().padLeft(2, '0')}/${dt.month.toString().padLeft(2, '0')}/${dt.year}';
    final h12 = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    final t = '$h12:${dt.minute.toString().padLeft(2, '0')} $period';
    return isGu
        ? 'એપ ઇન્સ્ટોલ છે ✓ • છેલ્લું સક્રિય: $d $t$platformLabel'
        : 'Installed ✓ • Last active: $d $t$platformLabel';
  }

  Future<void> _confirmStatusToggle(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Member current,
  ) async {
    final nextStatus = current.isActive ? 'inactive' : 'active';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.confirmStatusChange),
        content: Text(
          current.isActive
              ? l10n.deactivateWarning
              : '${l10n.activateMember}: ${current.fullName}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(minimumSize: const Size(100, 42)),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await ref.read(memberRepositoryProvider).toggleMemberStatus(
            memberId: current.id,
            newStatus: nextStatus,
          );
    }
  }

  Future<void> _confirmPermanentDelete(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Member current,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isGu ? 'સભ્યને નિષ્ક્રિય કરો?' : 'Deactivate Member?',
        ),
        content: Text(
          isGu
              ? '${current.fullName} (#${current.memberNumber}) ને નિષ્ક્રિય (Inactive) કરવામાં આવશે. તેમની પાછલી બધી હાજરી અને ડેટા સુરક્ષિત રહેશે અને જરૂર પડે ત્યારે ફરી સક્રિય કરી શકાશે.'
              : '${current.fullName} (#${current.memberNumber}) will be marked Inactive. All past attendance and data will remain safely preserved.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.warningOrange,
              minimumSize: const Size(110, 42),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isGu ? 'નિષ્ક્રિય કરો' : 'Deactivate'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      try {
        await ref
            .read(memberRepositoryProvider)
            .toggleMemberStatus(memberId: current.id, newStatus: 'inactive');
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? '${current.fullName} ને નિષ્ક્રિય કર્યા (જૂનો ડેટા સુરક્ષિત છે).'
                  : '${current.fullName} deactivated (old data preserved).',
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
        Navigator.of(context).pop();
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _confirmPromoteToCoAdmin(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Member current,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isGu ? 'સહ-એડમિન બનાવો?' : 'Make Co-Admin?',
        ),
        content: Text(
          isGu
              ? '${current.fullName} (વિભાગ ${current.vibhag}) ને સહ-એડમિન બનાવવા માંગો છો? પછી તમે સહ-એડમિન પેનલમાંથી તેમની પરવાનગીઓ સેટ કરી શકશો.'
              : 'Promote ${current.fullName} (Vibhag ${current.vibhag}) to Co-Admin? You can configure their permissions in Co-Admin Management.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryMaroon,
              minimumSize: const Size(110, 42),
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(isGu ? 'સહ-એડમિન બનાવો' : 'Promote'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      try {
        await ref
            .read(memberRepositoryProvider)
            .promoteToCoAdmin(memberId: current.id);
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? '${current.fullName} હવે સહ-એડમિન બની ગયા છે!'
                  : '${current.fullName} is now a Co-Admin!',
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
      } catch (e) {
        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('$e'),
            backgroundColor: AppColors.errorRed,
          ),
        );
      }
    }
  }

  Future<void> _showSetTempPasswordDialog(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    Member current,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final digits = current.mobileNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final defaultLast6 =
        digits.length >= 6 ? digits.substring(digits.length - 6) : 'Mandal@123';
    final passCtrl = TextEditingController(text: defaultLast6);
    final formKey = GlobalKey<FormState>();
    var isSaving = false;
    String? errText;

    final savedPass = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isGu
                ? 'નવો અસ્થાયી પાસવર્ડ આપો'
                : 'Set Temporary Password',
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isGu
                      ? '${current.fullName} માટે નવો પ્રારંભિક/અસ્થાયી પાસવર્ડ સેટ કરો:'
                      : 'Set a temporary login password for ${current.fullName}:',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: passCtrl,
                  decoration: InputDecoration(
                    labelText: isGu
                        ? 'અસ્થાયી પાસવર્ડ (ઓછામાં ઓછા 6 અક્ષરો)'
                        : 'Temporary Password (min 6 chars)',
                    prefixIcon: const Icon(Icons.vpn_key_outlined),
                  ),
                  validator: (v) => (v == null || v.trim().length < 6)
                      ? (isGu
                          ? 'ઓછામાં ઓછા 6 અક્ષરો લખો'
                          : 'Enter at least 6 characters')
                      : null,
                ),
                if (errText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errText!,
                    style: const TextStyle(
                      color: AppColors.errorRed,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(110, 40)),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        isSaving = true;
                        errText = null;
                      });
                      try {
                        final newPass = passCtrl.text.trim();
                        await ref
                            .read(memberRepositoryProvider)
                            .setMemberTempPassword(
                              memberId: current.id,
                              newPassword: newPass,
                            );
                        if (ctx.mounted) Navigator.of(ctx).pop(newPass);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            isSaving = false;
                            errText = e.toString();
                          });
                        }
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(l10n.save),
            ),
          ],
        ),
      ),
    );

    if (savedPass == null || !context.mounted) return;

    final loginDetailsMsg = isGu
        ? 'જય સ્વામિનારાયણ ${current.fullName} 🙏\n\n'
            'નંદ કિશોર મંડળ લોયાધામ એપની લોગિન વિગત:\n'
            '📱 મોબાઈલ: ${current.mobileNumber}\n'
            '🔑 અસ્થાયી પાસવર્ડ: $savedPass\n\n'
            'લોગિન કર્યા પછી સેટિંગ્સ → પાસવર્ડ બદલો માં જઈને તમારો નવો પાસવર્ડ રાખી લેજો.'
        : 'Jay Swaminarayan ${current.fullName} 🙏\n\n'
            'Nand Kishor Mandal Loyadham App Login:\n'
            '📱 Mobile: ${current.mobileNumber}\n'
            '🔑 Temporary Password: $savedPass\n\n'
            'Please change your password in Settings → Change Password after logging in.';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isGu ? 'પાસવર્ડ સેટ થઈ ગયો ✓' : 'Temporary Password Set ✓',
        ),
        content: SelectableText(loginDetailsMsg),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: loginDetailsMsg));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(isGu ? 'કોપી થઈ ગયું!' : 'Copied!'),
                ),
              );
            },
            icon: const Icon(Icons.copy),
            label: Text(isGu ? 'કોપી કરો' : 'Copy'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.successGreen,
              minimumSize: const Size(140, 42),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              ref.read(communicationRepositoryProvider).openWhatsAppForMember(
                    mobileNumber: current.mobileNumber,
                    message: loginDetailsMsg,
                  );
            },
            icon: const Icon(Icons.chat),
            label: Text(isGu ? 'WhatsApp મોકલો' : 'Send WhatsApp'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final currentUser = ref.watch(currentAppUserProvider).valueOrNull;
    final members = ref.watch(membersStreamProvider).valueOrNull ?? [];
    final liveMember = members.firstWhere(
      (m) => m.id == member.id,
      orElse: () => member,
    );

    final canEdit = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canEditMember ?? false);
    final canToggleStatus = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canToggleMemberStatus ?? false);

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: l10n.memberDetails,
            actions: [
              IconButton(
                icon: const Icon(Icons.qr_code_2, color: Colors.white),
                tooltip: l10n.localeName == 'gu' ? 'ડિજિટલ ID કાર્ડ' : 'ID Card',
                onPressed: () => showMemberIdCardDialog(context, liveMember),
              ),
              if (canEdit)
                IconButton(
                  icon: const Icon(Icons.edit_outlined, color: Colors.white),
                  tooltip: l10n.editMember,
                  onPressed: () => context.push(
                    '/members/${liveMember.id}/edit',
                    extra: liveMember,
                  ),
                ),
            ],
            bottomContent: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.spa_outlined,
                      color: AppColors.accentGold.withValues(alpha: 0.85),
                      size: 24,
                    ),
                    const SizedBox(width: 14),
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border:
                            Border.all(color: AppColors.accentGold, width: 2.5),
                      ),
                      child: GestureDetector(
                        onTap: liveMember.displayPhotoUrl == null
                            ? null
                            : () => showDialog<void>(
                                  context: context,
                                  builder: (ctx) => Dialog(
                                    backgroundColor: Colors.black,
                                    insetPadding: const EdgeInsets.all(16),
                                    child: Stack(
                                      children: [
                                        InteractiveViewer(
                                          child: Center(
                                            child: Image.network(
                                              liveMember.displayPhotoUrl!,
                                              fit: BoxFit.contain,
                                            ),
                                          ),
                                        ),
                                        Positioned(
                                          top: 8,
                                          right: 8,
                                          child: IconButton(
                                            icon: const Icon(
                                              Icons.close,
                                              color: Colors.white,
                                            ),
                                            onPressed: () =>
                                                Navigator.of(ctx).pop(),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                        child: CircleAvatar(
                          radius: 44,
                          backgroundColor: Colors.white.withValues(alpha: 0.2),
                          child: liveMember.displayPhotoUrl != null
                              ? ClipOval(
                                  child: Image.network(
                                    liveMember.displayPhotoUrl!,
                                    width: 88,
                                    height: 88,
                                    fit: BoxFit.cover,
                                    alignment: const Alignment(0, -0.78),
                                    errorBuilder: (_, __, ___) => Text(
                                      '#${liveMember.memberNumber}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                )
                              : Text(
                                  '#${liveMember.memberNumber}',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Icon(
                      Icons.spa_outlined,
                      color: AppColors.accentGold.withValues(alpha: 0.85),
                      size: 24,
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TranslatedText(
                  liveMember.fullName,
                  isPersonName: true,
                  style: RoyalFonts.display(
                    fontSize: 20.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.goldLight,
                    shadows: const [
                      Shadow(
                        color: Color(0xCC240202),
                        offset: Offset(0, 2),
                        blurRadius: 3,
                      ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 4),
                Text(
                  '${l10n.memberNumberLabel} : ${liveMember.memberNumber} • ${liveMember.isActive ? l10n.statusActive : l10n.statusInactive}',
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppColors.accentGold,
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                  decoration: BoxDecoration(
                    color: (liveMember.appInstalled
                            ? AppColors.successGreen
                            : AppColors.errorRed)
                        .withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: liveMember.appInstalled
                          ? const Color(0xFF81C784)
                          : const Color(0xFFFFAB91),
                      width: 1.1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        liveMember.appInstalled
                            ? Icons.smartphone_rounded
                            : Icons.mobile_off_outlined,
                        size: 15,
                        color: liveMember.appInstalled
                            ? const Color(0xFFA5D6A7)
                            : const Color(0xFFFFCCBC),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        liveMember.appInstalled
                            ? (l10n.localeName == 'gu'
                                ? 'ફોનમાં એપ ઇન્સ્ટોલ છે ✓'
                                : 'App Installed on Phone ✓')
                            : (l10n.localeName == 'gu'
                                ? 'ફોનમાં એપ ઇન્સ્ટોલ નથી'
                                : 'App Not Installed Yet'),
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [

          Card(
            child: Column(
              children: [
                ListTile(
                  leading: const Icon(Icons.phone_outlined),
                  title: Text(l10n.mobileNumber),
                  subtitle: Text(liveMember.mobileNumber),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Consumer(
                        builder: (context, ref, _) {
                          final consent = ref
                              .watch(memberConsentStreamProvider(liveMember.id))
                              .valueOrNull;
                          if (consent?.hasConsented != true) {
                            return const SizedBox.shrink();
                          }
                          return IconButton(
                            icon: const Icon(Icons.chat,
                                color: AppColors.successGreen),
                            tooltip: l10n.openWhatsapp,
                            onPressed: () => ref
                                .read(communicationRepositoryProvider)
                                .openWhatsAppForMember(
                                  mobileNumber: liveMember.mobileNumber,
                                  message:
                                      'Jay Swaminarayan ${liveMember.fullName}',
                                ),
                          );
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.call,
                            color: AppColors.successGreen),
                        onPressed: () => ref
                            .read(memberRepositoryProvider)
                            .openDialer(liveMember.mobileNumber),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: Icon(
                    liveMember.appInstalled
                        ? Icons.smartphone_rounded
                        : (liveMember.isLoggedOut
                            ? Icons.logout_rounded
                            : Icons.mobile_off_outlined),
                    color: liveMember.appInstalled
                        ? AppColors.successGreen
                        : (liveMember.isLoggedOut
                            ? AppColors.warningOrange
                            : AppColors.errorRed),
                  ),
                  title: Text(
                    l10n.localeName == 'gu'
                        ? 'ફોનમાં એપ ઇન્સ્ટોલ સ્થિતિ'
                        : 'Phone App Install Status',
                  ),
                  subtitle: Text(
                    liveMember.appInstalled
                        ? _formatAppActiveSubtitle(
                            liveMember, l10n.localeName == 'gu')
                        : (liveMember.isLoggedOut
                            ? (l10n.localeName == 'gu'
                                ? 'એપ ઇન્સ્ટોલ હતી, હાલ લોગઆઉટ કરેલ છે'
                                : 'App was installed, currently logged out')
                            : (liveMember.isUninstalled
                                ? (l10n.localeName == 'gu'
                                    ? 'ફોનમાંથી એપ અનઇન્સ્ટોલ કરેલ છે'
                                    : 'App uninstalled from phone')
                                : (l10n.localeName == 'gu'
                                    ? 'આ સભ્યના ફોનમાં એપ ઇન્સ્ટોલ કે લોગિન થયેલ નથી'
                                    : 'Not installed / signed in on phone yet'))),
                    style: TextStyle(
                      color: liveMember.appInstalled
                          ? AppColors.successGreen
                          : (liveMember.isLoggedOut
                              ? AppColors.warningOrange
                              : AppColors.errorRed),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.email_outlined),
                  title: Text(l10n.emailLabel),
                  subtitle: Text(
                    liveMember.email.trim().toLowerCase().endsWith('@loyadham.app')
                        ? ''
                        : liveMember.email.trim(),
                  ),
                ),
                if (liveMember.address != null &&
                    liveMember.address!.trim().isNotEmpty) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.location_on_outlined),
                    title: Text(l10n.addressLabel),
                    subtitle: TranslatedText(liveMember.address!),
                  ),
                ],
                if (liveMember.dateOfBirth != null &&
                    liveMember.dateOfBirth!.trim().isNotEmpty) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.cake_outlined),
                    title: Text(l10n.dobLabel),
                    subtitle: Text(liveMember.dateOfBirth!),
                  ),
                ],
                if (liveMember.notes != null &&
                    liveMember.notes!.trim().isNotEmpty) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.notes_outlined),
                    title: Text(l10n.notesLabel),
                    subtitle: TranslatedText(liveMember.notes!),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          Consumer(
            builder: (context, ref, _) {
              final consent = ref
                  .watch(memberConsentStreamProvider(liveMember.id))
                  .valueOrNull;
              final hasConsented = consent?.hasConsented ?? false;
              return Card(
                child: ListTile(
                  leading: Icon(
                    Icons.chat_outlined,
                    color: hasConsented
                        ? AppColors.successGreen
                        : AppColors.textSecondary,
                  ),
                  title: Text(l10n.whatsappConsent),
                  subtitle: Text(
                    hasConsented ? l10n.consentGranted : l10n.consentNotGranted,
                  ),
                  trailing: canEdit
                      ? Switch(
                          value: hasConsented,
                          onChanged: (val) async {
                            await ref
                                .read(communicationRepositoryProvider)
                                .updateConsent(
                                  memberId: liveMember.id,
                                  hasConsented: val,
                                  method: val
                                      ? ConsentMethod.inPerson
                                      : ConsentMethod.withdrawn,
                                );
                          },
                        )
                      : null,
                ),
              );
            },
          ),
          const SizedBox(height: 14),

          OutlinedButton.icon(
            onPressed: () => context.push(
              '/members/${liveMember.id}/attendance',
              extra: liveMember,
            ),
            icon: const Icon(Icons.history),
            label: Text(l10n.viewAttendanceHistory),
          ),
          if (currentUser?.isMainAdmin == true) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () =>
                  _showSetTempPasswordDialog(context, ref, l10n, liveMember),
              icon: const Icon(Icons.vpn_key_outlined),
              label: Text(
                l10n.localeName == 'gu'
                    ? 'નવો અસ્થાયી પાસવર્ડ આપો / WhatsApp મોકલો'
                    : 'Set Temp Password & Send on WhatsApp',
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () async {
                try {
                  final id = liveMember.email.trim().isNotEmpty
                      ? liveMember.email.trim()
                      : liveMember.mobileNumber.trim();
                  await ref
                      .read(authRepositoryProvider)
                      .sendPasswordResetForIdentifier(id);
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(l10n.resetEmailSent),
                        backgroundColor: AppColors.successGreen,
                      ),
                    );
                  }
                } catch (e) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('$e'),
                        backgroundColor: AppColors.errorRed,
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.lock_reset_outlined),
              label: Text(l10n.sendPasswordReset),
            ),
          ],
          if (canToggleStatus) ...[
            const SizedBox(height: 12),
            ElevatedButton.icon(
              onPressed: () =>
                  _confirmStatusToggle(context, ref, l10n, liveMember),
              style: ElevatedButton.styleFrom(
                backgroundColor: liveMember.isActive
                    ? AppColors.warningOrange
                    : AppColors.successGreen,
              ),
              icon: Icon(
                liveMember.isActive ? Icons.person_off : Icons.person_add,
              ),
              label: Text(
                liveMember.isActive
                    ? l10n.deactivateMember
                    : l10n.activateMember,
              ),
            ),
          ],
          if (currentUser?.isMainAdmin == true) ...[
            if (liveMember.isActive) ...[
              const SizedBox(height: 12),
              ElevatedButton.icon(
                onPressed: () =>
                    _confirmPromoteToCoAdmin(context, ref, l10n, liveMember),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryMaroon,
                  foregroundColor: AppColors.goldLight,
                ),
                icon: const Icon(Icons.admin_panel_settings_outlined),
                label: Text(
                  l10n.localeName == 'gu'
                      ? 'સહ-એડમિન બનાવો (Make Co-Admin)'
                      : 'Make Co-Admin',
                ),
              ),
            ],
          ],
              ],
            ),
          ),
        ],
      ),
      ),
    );
  }
}
