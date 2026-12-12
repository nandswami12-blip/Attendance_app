import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../communication/data/communication_repository.dart';
import '../../communication/domain/communication_models.dart';
import '../data/member_repository.dart';
import '../domain/member_model.dart';

class MemberDetailsScreen extends ConsumerWidget {
  final Member member;

  const MemberDetailsScreen({super.key, required this.member});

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
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.memberDetails,
            actions: [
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
                      child: CircleAvatar(
                        radius: 44,
                        backgroundColor: Colors.white.withValues(alpha: 0.2),
                        backgroundImage: (liveMember.photoUrl != null &&
                                liveMember.photoUrl!.isNotEmpty)
                            ? NetworkImage(liveMember.photoUrl!)
                            : null,
                        child: (liveMember.photoUrl == null ||
                                liveMember.photoUrl!.isEmpty)
                            ? Text(
                                '#${liveMember.memberNumber}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                ),
                              )
                            : null,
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
                Text(
                  liveMember.fullName,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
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
                  leading: const Icon(Icons.email_outlined),
                  title: Text(l10n.emailLabel),
                  subtitle: Text(liveMember.email),
                ),
                if (liveMember.address != null &&
                    liveMember.address!.trim().isNotEmpty) ...[
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.location_on_outlined),
                    title: Text(l10n.addressLabel),
                    subtitle: Text(liveMember.address!),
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
                    subtitle: Text(liveMember.notes!),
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
              onPressed: () async {
                await ref
                    .read(authRepositoryProvider)
                    .sendPasswordResetEmail(liveMember.email);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(l10n.resetEmailSent)),
                  );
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}
