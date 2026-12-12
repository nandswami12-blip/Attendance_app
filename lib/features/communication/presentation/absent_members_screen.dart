import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../attendance/data/attendance_repository.dart';
import '../../attendance/domain/attendance_model.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../domain/communication_models.dart';

class AbsentMembersScreen extends ConsumerStatefulWidget {
  final MandalEvent event;

  const AbsentMembersScreen({super.key, required this.event});

  @override
  ConsumerState<AbsentMembersScreen> createState() =>
      _AbsentMembersScreenState();
}

class _AbsentMembersScreenState extends ConsumerState<AbsentMembersScreen> {
  int _nextCallIndex = 0;
  final Set<String> _calledMemberIds = {};

  Future<void> _confirmAndCall(
    BuildContext context,
    AppLocalizations l10n,
    Member member,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.confirmCallTitle),
        content: Text(
          '${l10n.confirmCallMessage}\n${member.fullName}\n${member.mobileNumber}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton.icon(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
            icon: const Icon(Icons.call, size: 18),
            label: Text(l10n.callMember),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(memberRepositoryProvider).openDialer(member.mobileNumber);
      if (mounted) {
        setState(() => _calledMemberIds.add(member.id));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final attendanceAsync =
        ref.watch(eventAttendanceStreamProvider(widget.event.id));
    final membersAsync = ref.watch(membersStreamProvider);

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.absentMembers,
            subtitle: widget.event.name,
            actions: [
              IconButton(
                icon: const Icon(Icons.chat_outlined, color: Colors.white),
                tooltip: l10n.templateAbsent,
                onPressed: () => context.push(
                  '/events/${widget.event.id}/reminders',
                  extra: {
                    'event': widget.event,
                    'template': ReminderTemplateType.absent,
                  },
                ),
              ),
            ],
          ),
          Expanded(
            child: attendanceAsync.when(
              data: (records) {
                final allMembers = membersAsync.valueOrNull ?? [];
                final memberMap = {for (final m in allMembers) m.id: m};
                final absentRecords = records
                    .where((r) => r.status == AttendanceStatus.absent)
                    .toList();

                if (absentRecords.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.check_circle_outline,
                    message: l10n.noAbsentMembers,
                  );
                }

                final absentMembers = absentRecords
                    .map((r) => memberMap[r.memberId])
                    .whereType<Member>()
                    .toList();

                return Column(
                  children: [
                    if (absentMembers.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: ElevatedButton.icon(
                          onPressed: () async {
                            final idx = _nextCallIndex % absentMembers.length;
                            await _confirmAndCall(
                              context,
                              l10n,
                              absentMembers[idx],
                            );
                            setState(() => _nextCallIndex = idx + 1);
                          },
                          icon: const Icon(Icons.phone_forwarded),
                          label: Text(
                            '${l10n.callNext} (${(_nextCallIndex % absentMembers.length) + 1}/${absentMembers.length})',
                          ),
                        ),
                      ),
                    Expanded(
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: absentMembers.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final m = absentMembers[index];
                          final called = _calledMemberIds.contains(m.id);
                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: called
                                    ? AppColors.successGreen
                                    : AppColors.errorRed,
                                foregroundColor: Colors.white,
                                child: Text('${m.memberNumber}'),
                              ),
                              title: Text(
                                m.fullName,
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(m.mobileNumber),
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (called)
                                    const Padding(
                                      padding: EdgeInsets.only(right: 6),
                                      child: StatusBadge(
                                        label: 'Called',
                                        color: AppColors.successGreen,
                                      ),
                                    ),
                                  IconButton(
                                    icon: const Icon(
                                      Icons.call,
                                      color: AppColors.successGreen,
                                    ),
                                    onPressed: () =>
                                        _confirmAndCall(context, l10n, m),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => EmptyStateView(
                icon: Icons.error_outline,
                message: 'Error: $e',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
