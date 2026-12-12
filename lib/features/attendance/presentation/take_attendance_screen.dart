import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../communication/domain/communication_models.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../data/attendance_repository.dart';
import '../domain/attendance_model.dart';

class _MemberMark {
  AttendanceStatus status;
  AttendanceType? type;
  String? editReason;
  _MemberMark(this.status, [this.type, this.editReason]);
}

enum _AttendanceFilter { all, online, offline, absent, leave }

class TakeAttendanceScreen extends ConsumerStatefulWidget {
  final MandalEvent event;

  const TakeAttendanceScreen({super.key, required this.event});

  @override
  ConsumerState<TakeAttendanceScreen> createState() =>
      _TakeAttendanceScreenState();
}

class _TakeAttendanceScreenState extends ConsumerState<TakeAttendanceScreen> {
  final Map<String, _MemberMark> _draftMarks = {};
  bool _initializedFromDb = false;
  bool _hasUnsavedChanges = false;
  String _searchQuery = '';
  _AttendanceFilter _filter = _AttendanceFilter.all;
  bool _isSaving = false;

  void _syncInitialRecords(
    List<Member> activeMembers,
    List<AttendanceRecord> existing,
  ) {
    if (_initializedFromDb) return;
    final byMember = {for (final r in existing) r.memberId: r};
    for (final m in activeMembers) {
      final rec = byMember[m.id];
      if (rec != null) {
        _draftMarks[m.id] =
            _MemberMark(rec.status, rec.attendanceType, rec.editReason);
      } else {
        _draftMarks[m.id] = _MemberMark(AttendanceStatus.absent, null);
      }
    }
    _initializedFromDb = true;
  }

  Future<void> _bulkMarkAll({
    required List<Member> activeMembers,
    required AttendanceStatus status,
    required AttendanceType? type,
    required String label,
    required AppLocalizations l10n,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: Text(
          'Mark all ${activeMembers.length} active members as $label?',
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
    if (confirmed != true) return;
    setState(() {
      for (final m in activeMembers) {
        _draftMarks[m.id] = _MemberMark(status, type, _draftMarks[m.id]?.editReason);
      }
      _hasUnsavedChanges = true;
    });
  }

  Future<void> _saveWithConfirmation({
    required AppLocalizations l10n,
    required List<Member> activeMembers,
    required bool markCompleted,
  }) async {
    int online = 0, offline = 0, absent = 0, leave = 0;
    for (final m in activeMembers) {
      final mark = _draftMarks[m.id] ?? _MemberMark(AttendanceStatus.absent);
      if (mark.status == AttendanceStatus.present) {
        if (mark.type == AttendanceType.online) {
          online++;
        } else {
          offline++;
        }
      } else if (mark.status == AttendanceStatus.leave) {
        leave++;
      } else {
        absent++;
      }
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.attendanceSummaryTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${l10n.totalMembers}: ${activeMembers.length}'),
            const SizedBox(height: 6),
            Text('${l10n.presentOnline}: $online'),
            Text('${l10n.presentOffline}: $offline'),
            Text('${l10n.statusAbsent}: $absent'),
            Text('${l10n.statusLeave}: $leave'),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(minimumSize: const Size(110, 42)),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSaving = true);
    try {
      final entries = activeMembers.map((m) {
        final mark = _draftMarks[m.id] ?? _MemberMark(AttendanceStatus.absent);
        return {
          'memberId': m.id,
          'memberNumber': m.memberNumber,
          'memberName': m.fullName,
          'status': mark.status.value,
          'attendanceType':
              mark.status == AttendanceStatus.present ? mark.type?.value : null,
        };
      }).toList();

      await ref.read(attendanceRepositoryProvider).saveAttendanceBatch(
            event: widget.event,
            entries: entries,
            markCompleted: markCompleted,
          );

      _hasUnsavedChanges = false;
      if (!mounted) return;

      if (markCompleted && absent > 0) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.attendanceSaved),
            content: Text('${l10n.statusAbsent}: $absent'),
            actions: [
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.push(
                    '/events/${widget.event.id}/absent',
                    extra: widget.event,
                  );
                },
                child: Text(l10n.absentMembers),
              ),
              TextButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.push(
                    '/events/${widget.event.id}/reminders',
                    extra: {
                      'event': widget.event,
                      'template': ReminderTemplateType.absent,
                    },
                  );
                },
                child: Text(l10n.sendReminder),
              ),
              ElevatedButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.pop();
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size(80, 40)),
                child: Text(l10n.confirm),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.attendanceSaved)),
        );
        context.pop();
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _editPastMemberAttendance({
    required AppLocalizations l10n,
    required Member member,
    required _MemberMark current,
  }) async {
    AttendanceStatus newStatus = current.status;
    AttendanceType? newType = current.type;
    final reasonCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            title: Text(
                '${l10n.editPastAttendanceTitle} • #${member.memberNumber}'),
            content: SingleChildScrollView(
              child: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      member.fullName,
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        ChoiceChip(
                          label: Text(l10n.presentOnline),
                          selected: newStatus == AttendanceStatus.present &&
                              newType == AttendanceType.online,
                          onSelected: (_) => setDialogState(() {
                            newStatus = AttendanceStatus.present;
                            newType = AttendanceType.online;
                          }),
                        ),
                        ChoiceChip(
                          label: Text(l10n.presentOffline),
                          selected: newStatus == AttendanceStatus.present &&
                              newType == AttendanceType.offline,
                          onSelected: (_) => setDialogState(() {
                            newStatus = AttendanceStatus.present;
                            newType = AttendanceType.offline;
                          }),
                        ),
                        ChoiceChip(
                          label: Text(l10n.statusAbsent),
                          selected: newStatus == AttendanceStatus.absent,
                          onSelected: (_) => setDialogState(() {
                            newStatus = AttendanceStatus.absent;
                            newType = null;
                          }),
                        ),
                        ChoiceChip(
                          label: Text(l10n.statusLeave),
                          selected: newStatus == AttendanceStatus.leave,
                          onSelected: (_) => setDialogState(() {
                            newStatus = AttendanceStatus.leave;
                            newType = null;
                          }),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: reasonCtrl,
                      maxLines: 2,
                      decoration: InputDecoration(
                        labelText: l10n.editAttendanceReasonLabel,
                      ),
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? l10n.fieldRequired
                          : null,
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.cancel),
              ),
              ElevatedButton(
                onPressed: () {
                  if (formKey.currentState!.validate()) {
                    Navigator.of(ctx).pop(true);
                  }
                },
                style: ElevatedButton.styleFrom(minimumSize: const Size(100, 42)),
                child: Text(l10n.confirm),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed == true) {
      await ref.read(attendanceRepositoryProvider).editPastAttendance(
            eventId: widget.event.id,
            memberId: member.id,
            newStatus: newStatus,
            newType: newType,
            reason: reasonCtrl.text,
          );
      setState(() {
        _draftMarks[member.id] =
            _MemberMark(newStatus, newType, reasonCtrl.text.trim());
      });
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.attendanceSaved)),
        );
      }
    }
  }

  Widget _styledStatusChip({
    required String label,
    required bool selected,
    required Color activeColor,
    required VoidCallback? onTap,
  }) {
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? Colors.white : AppColors.textPrimary,
        ),
      ),
      selected: selected,
      selectedColor: activeColor,
      backgroundColor: AppColors.surfaceCream,
      showCheckmark: false,
      onSelected: onTap == null ? null : (_) => onTap(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currentUser = ref.watch(currentAppUserProvider).valueOrNull;
    final isMainAdmin = currentUser?.isMainAdmin == true;
    final isPastCompleted =
        widget.event.attendanceStatus == EventAttendanceStatus.completed;
    final isLockedForCoAdmin = isPastCompleted && !isMainAdmin;

    final membersAsync = ref.watch(membersStreamProvider);
    final existingAsync =
        ref.watch(eventAttendanceStreamProvider(widget.event.id));

    return PopScope(
      canPop: !_hasUnsavedChanges || isPastCompleted,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final discard = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.confirm),
            content: const Text('Discard unsaved attendance changes?'),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(false),
                child: Text(l10n.cancel),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(ctx).pop(true),
                style: ElevatedButton.styleFrom(minimumSize: const Size(90, 40)),
                child: Text(l10n.confirm),
              ),
            ],
          ),
        );
        if (discard == true && context.mounted) {
          setState(() => _hasUnsavedChanges = false);
          Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        body: Column(
          children: [
            CurvedMaroonHeader(
              title: l10n.attendance,
              subtitle: widget.event.name,
              actions: !isPastCompleted
                  ? [
                      PopupMenuButton<String>(
                        icon: const Icon(Icons.done_all, color: Colors.white),
                        onSelected: (val) {
                          final active = (membersAsync.valueOrNull ?? [])
                              .where((m) => m.isActive)
                              .toList();
                          if (val == 'all_offline') {
                            _bulkMarkAll(
                              activeMembers: active,
                              status: AttendanceStatus.present,
                              type: AttendanceType.offline,
                              label: l10n.presentOffline,
                              l10n: l10n,
                            );
                          } else if (val == 'all_absent') {
                            _bulkMarkAll(
                              activeMembers: active,
                              status: AttendanceStatus.absent,
                              type: null,
                              label: l10n.statusAbsent,
                              l10n: l10n,
                            );
                          }
                        },
                        itemBuilder: (_) => [
                          PopupMenuItem(
                            value: 'all_offline',
                            child: Text('Mark All ${l10n.presentOffline}'),
                          ),
                          PopupMenuItem(
                            value: 'all_absent',
                            child: Text('Mark All ${l10n.statusAbsent}'),
                          ),
                        ],
                      ),
                    ]
                  : null,
            ),
            Expanded(
              child: membersAsync.when(
                data: (allMembers) {
                  final activeMembers =
                      allMembers.where((m) => m.isActive).toList();
                  final existing = existingAsync.valueOrNull ?? [];
                  _syncInitialRecords(activeMembers, existing);

                  int online = 0, offline = 0, absent = 0, leave = 0;
                  for (final m in activeMembers) {
                    final mark = _draftMarks[m.id] ??
                        _MemberMark(AttendanceStatus.absent);
                    if (mark.status == AttendanceStatus.present) {
                      if (mark.type == AttendanceType.online) {
                        online++;
                      } else {
                        offline++;
                      }
                    } else if (mark.status == AttendanceStatus.leave) {
                      leave++;
                    } else {
                      absent++;
                    }
                  }
                  final presentPct = activeMembers.isEmpty
                      ? 0.0
                      : ((online + offline) / activeMembers.length);

                  final filtered = activeMembers.where((m) {
                    final mark = _draftMarks[m.id] ??
                        _MemberMark(AttendanceStatus.absent);
                    if (_filter == _AttendanceFilter.online &&
                        !(mark.status == AttendanceStatus.present &&
                            mark.type == AttendanceType.online)) {
                      return false;
                    }
                    if (_filter == _AttendanceFilter.offline &&
                        !(mark.status == AttendanceStatus.present &&
                            mark.type == AttendanceType.offline)) {
                      return false;
                    }
                    if (_filter == _AttendanceFilter.absent &&
                        mark.status != AttendanceStatus.absent) {
                      return false;
                    }
                    if (_filter == _AttendanceFilter.leave &&
                        mark.status != AttendanceStatus.leave) {
                      return false;
                    }
                    if (_searchQuery.isEmpty) return true;
                    final q = _searchQuery.toLowerCase();
                    return m.fullName.toLowerCase().contains(q) ||
                        m.memberNumber.toString().contains(q) ||
                        m.mobileNumber.contains(q);
                  }).toList();

                  return Column(
                    children: [
                      if (isLockedForCoAdmin)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(10),
                          color: AppColors.warningOrange.withValues(alpha: 0.14),
                          child: Text(
                            l10n.pastAttendanceAdminOnly,
                            style: const TextStyle(
                              color: AppColors.warningOrange,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      // Live Summary Card + Progress Bar
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.surfaceWhite,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: AppColors.goldBorder.withValues(alpha: 0.75),
                          ),
                        ),
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _MiniStat(
                                    l10n.presentOnline, online, Colors.teal),
                                _MiniStat(l10n.presentOffline, offline,
                                    AppColors.successGreen),
                                _MiniStat(l10n.statusAbsent, absent,
                                    AppColors.errorRed),
                                _MiniStat(l10n.statusLeave, leave,
                                    AppColors.warningOrange),
                              ],
                            ),
                            const SizedBox(height: 8),
                            LinearProgressIndicator(
                              value: presentPct,
                              minHeight: 6,
                              borderRadius: BorderRadius.circular(4),
                              color: AppColors.successGreen,
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                        child: TextField(
                          onChanged: (v) =>
                              setState(() => _searchQuery = v.trim()),
                          decoration: InputDecoration(
                            hintText: l10n.searchMembersHint,
                            prefixIcon: const Icon(Icons.search),
                          ),
                        ),
                      ),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 4),
                        child: Row(
                          children: [
                            FilterChip(
                              label: Text('${l10n.filterAll} (${activeMembers.length})'),
                              selected: _filter == _AttendanceFilter.all,
                              onSelected: (_) =>
                                  setState(() => _filter = _AttendanceFilter.all),
                            ),
                            const SizedBox(width: 6),
                            FilterChip(
                              label: Text('${l10n.presentOnline} ($online)'),
                              selected: _filter == _AttendanceFilter.online,
                              onSelected: (_) => setState(
                                  () => _filter = _AttendanceFilter.online),
                            ),
                            const SizedBox(width: 6),
                            FilterChip(
                              label: Text('${l10n.presentOffline} ($offline)'),
                              selected: _filter == _AttendanceFilter.offline,
                              onSelected: (_) => setState(
                                  () => _filter = _AttendanceFilter.offline),
                            ),
                            const SizedBox(width: 6),
                            FilterChip(
                              label: Text('${l10n.statusAbsent} ($absent)'),
                              selected: _filter == _AttendanceFilter.absent,
                              onSelected: (_) => setState(
                                  () => _filter = _AttendanceFilter.absent),
                            ),
                            const SizedBox(width: 6),
                            FilterChip(
                              label: Text('${l10n.statusLeave} ($leave)'),
                              selected: _filter == _AttendanceFilter.leave,
                              onSelected: (_) => setState(
                                  () => _filter = _AttendanceFilter.leave),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
                          itemCount: filtered.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final m = filtered[index];
                            final mark = _draftMarks[m.id] ??
                                _MemberMark(AttendanceStatus.absent);

                            return Card(
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        CircleAvatar(
                                          radius: 20,
                                          backgroundColor:
                                              AppColors.primaryMaroon,
                                          backgroundImage: (m.photoUrl != null &&
                                                  m.photoUrl!.isNotEmpty)
                                              ? NetworkImage(m.photoUrl!)
                                              : null,
                                          child: (m.photoUrl == null ||
                                                  m.photoUrl!.isEmpty)
                                              ? Text(
                                                  '${m.memberNumber}',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.bold,
                                                  ),
                                                )
                                              : null,
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      '${m.memberNumber}. ${m.fullName}',
                                                      style: const TextStyle(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                      ),
                                                    ),
                                                  ),
                                                  if (mark.editReason != null &&
                                                      mark.editReason!
                                                          .isNotEmpty)
                                                    Tooltip(
                                                      message: mark.editReason!,
                                                      child: const StatusBadge(
                                                        label: 'Edited',
                                                        color: AppColors
                                                            .accentGold,
                                                      ),
                                                    ),
                                                ],
                                              ),
                                              Text(
                                                m.mobileNumber,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: AppColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (isPastCompleted && isMainAdmin)
                                          IconButton(
                                            icon: const Icon(Icons.edit_note),
                                            tooltip: l10n.editPastAttendanceTitle,
                                            onPressed: () =>
                                                _editPastMemberAttendance(
                                              l10n: l10n,
                                              member: m,
                                              current: mark,
                                            ),
                                          ),
                                      ],
                                    ),
                                    const SizedBox(height: 10),
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 6,
                                      children: [
                                        _styledStatusChip(
                                          label: l10n.presentOnline,
                                          selected: mark.status ==
                                                  AttendanceStatus.present &&
                                              mark.type == AttendanceType.online,
                                          activeColor: Colors.teal,
                                          onTap: isPastCompleted
                                              ? null
                                              : () => setState(() {
                                                    _draftMarks[m.id] =
                                                        _MemberMark(
                                                      AttendanceStatus.present,
                                                      AttendanceType.online,
                                                    );
                                                    _hasUnsavedChanges = true;
                                                  }),
                                        ),
                                        _styledStatusChip(
                                          label: l10n.presentOffline,
                                          selected: mark.status ==
                                                  AttendanceStatus.present &&
                                              mark.type ==
                                                  AttendanceType.offline,
                                          activeColor: AppColors.successGreen,
                                          onTap: isPastCompleted
                                              ? null
                                              : () => setState(() {
                                                    _draftMarks[m.id] =
                                                        _MemberMark(
                                                      AttendanceStatus.present,
                                                      AttendanceType.offline,
                                                    );
                                                    _hasUnsavedChanges = true;
                                                  }),
                                        ),
                                        _styledStatusChip(
                                          label: l10n.statusAbsent,
                                          selected: mark.status ==
                                              AttendanceStatus.absent,
                                          activeColor: AppColors.errorRed,
                                          onTap: isPastCompleted
                                              ? null
                                              : () => setState(() {
                                                    _draftMarks[m.id] =
                                                        _MemberMark(
                                                      AttendanceStatus.absent,
                                                      null,
                                                    );
                                                    _hasUnsavedChanges = true;
                                                  }),
                                        ),
                                        _styledStatusChip(
                                          label: l10n.statusLeave,
                                          selected: mark.status ==
                                              AttendanceStatus.leave,
                                          activeColor: AppColors.warningOrange,
                                          onTap: isPastCompleted
                                              ? null
                                              : () => setState(() {
                                                    _draftMarks[m.id] =
                                                        _MemberMark(
                                                      AttendanceStatus.leave,
                                                      null,
                                                    );
                                                    _hasUnsavedChanges = true;
                                                  }),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      if (!isPastCompleted)
                        SafeArea(
                          top: false,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton(
                                    onPressed: _isSaving
                                        ? null
                                        : () => _saveWithConfirmation(
                                              l10n: l10n,
                                              activeMembers: activeMembers,
                                              markCompleted: false,
                                            ),
                                    child: Text(l10n.saveProgress),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: ElevatedButton(
                                    onPressed: _isSaving
                                        ? null
                                        : () => _saveWithConfirmation(
                                              l10n: l10n,
                                              activeMembers: activeMembers,
                                              markCompleted: true,
                                            ),
                                    child: Text(l10n.completeAttendance),
                                  ),
                                ),
                              ],
                            ),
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
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  final String label;
  final int count;
  final Color color;

  const _MiniStat(this.label, this.count, this.color);

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '$count',
          style: TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}
