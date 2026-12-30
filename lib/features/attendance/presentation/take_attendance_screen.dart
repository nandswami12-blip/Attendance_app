import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../../reports/data/report_service.dart';
import '../data/attendance_repository.dart';
import '../data/offline_attendance_queue.dart';
import '../domain/attendance_model.dart';
import 'qr_attendance_scanner_screen.dart';

enum _AttendanceFilter { all, pending, present, absent, leave }

class TakeAttendanceScreen extends ConsumerStatefulWidget {
  final MandalEvent event;

  const TakeAttendanceScreen({super.key, required this.event});

  @override
  ConsumerState<TakeAttendanceScreen> createState() =>
      _TakeAttendanceScreenState();
}

class _TakeAttendanceScreenState extends ConsumerState<TakeAttendanceScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  _AttendanceFilter _filter = _AttendanceFilter.all;

  /// Only members with an explicit status (Present, Absent, Leave) exist in
  /// [_draftMarks]. Any active member absent from this map is Pending.
  final Map<String, _MemberMark> _draftMarks = {};
  bool _initializedFromDb = false;
  String? _initializedEventId;
  bool _hasUnsavedChanges = false;
  bool _isSaving = false;
  OfflineAttendanceItem? _pendingOfflineItem;
  bool _isSyncingOffline = false;

  @override
  void initState() {
    super.initState();
    _loadAndAutoSyncOffline();
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant TakeAttendanceScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.event.id != widget.event.id) {
      _draftMarks.clear();
      _initializedFromDb = false;
      _initializedEventId = null;
      _hasUnsavedChanges = false;
      _pendingOfflineItem = null;
      _filter = _AttendanceFilter.all;
      _loadAndAutoSyncOffline();
    }
  }

  Future<void> _loadAndAutoSyncOffline() async {
    final item = await OfflineAttendanceQueue.getForEvent(widget.event.id);
    if (mounted && item != null) {
      setState(() {
        _pendingOfflineItem = item;
        _overlayOfflineItemEntries(item);
      });
    }
    final synced = await OfflineAttendanceQueue.syncAll(
      ref.read(attendanceRepositoryProvider),
    );
    if (!mounted) return;
    if (synced > 0) {
      final remaining =
          await OfflineAttendanceQueue.getForEvent(widget.event.id);
      if (!mounted) return;
      setState(() {
        _pendingOfflineItem = remaining;
        if (remaining == null) _hasUnsavedChanges = false;
      });
      ref.invalidate(eventAttendanceStreamProvider(widget.event.id));
      final isGu = AppLocalizations.of(context)?.localeName == 'gu';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isGu
                ? 'ઓફલાઇન સાચવેલી હાજરી ઓટોમેટિક અપલોડ થઈ ગઈ છે!'
                : 'Offline saved attendance synced automatically!',
          ),
          backgroundColor: AppColors.successGreen,
        ),
      );
    }
  }

  Future<void> _syncPendingOfflineNow(AppLocalizations l10n) async {
    if (_isSyncingOffline) return;
    setState(() => _isSyncingOffline = true);
    final isGu = l10n.localeName == 'gu';
    try {
      final synced = await OfflineAttendanceQueue.syncAll(
        ref.read(attendanceRepositoryProvider),
      );
      final remaining =
          await OfflineAttendanceQueue.getForEvent(widget.event.id);
      if (!mounted) return;
      setState(() {
        _pendingOfflineItem = remaining;
        if (remaining == null) _hasUnsavedChanges = false;
      });
      if (synced > 0 && remaining == null) {
        ref.invalidate(eventAttendanceStreamProvider(widget.event.id));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? 'ઓફલાઇન હાજરી સફળતાપૂર્વક અપલોડ થઈ ગઈ.'
                  : 'Offline attendance uploaded successfully.',
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
      } else if (remaining != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? 'હજુ ઇન્ટરનેટ મળ્યું નથી. નેટવર્ક આવ્યે ફરી પ્રયાસ કરો.'
                  : 'Still offline. Please try again when connected.',
            ),
            backgroundColor: AppColors.warningOrange,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSyncingOffline = false);
    }
  }

  void _overlayOfflineItemEntries(
    OfflineAttendanceItem item, [
    Set<String>? activeIds,
  ]) {
    for (final entry in item.entries) {
      final memberId = entry['memberId'] as String?;
      if (memberId == null || memberId.isEmpty) continue;
      if (activeIds != null && !activeIds.contains(memberId)) continue;
      final status = AttendanceStatus.fromString(entry['status'] as String?);
      final type = AttendanceType.fromString(entry['attendanceType'] as String?);
      _draftMarks[memberId] = _MemberMark(status, type);
    }
    _hasUnsavedChanges = true;
  }

  void _syncInitialRecords(
    List<Member> activeMembers,
    List<AttendanceRecord> existing,
  ) {
    final sameEvent = _initializedEventId == widget.event.id;
    if (_initializedFromDb &&
        sameEvent &&
        existing.isEmpty &&
        _draftMarks.isNotEmpty) {
      return;
    }

    final activeIds = {for (final m in activeMembers) m.id};
    if (!_initializedFromDb || !sameEvent || !_hasUnsavedChanges) {
      _draftMarks.clear();
      for (final rec in existing) {
        if (activeIds.contains(rec.memberId)) {
          _draftMarks[rec.memberId] = _MemberMark(
            rec.status,
            rec.attendanceType,
            rec.editReason,
          );
        }
      }
      final pendingOffline = _pendingOfflineItem;
      if (pendingOffline != null) {
        _overlayOfflineItemEntries(pendingOffline, activeIds);
      }
    } else {
      // Preserve existing unsaved manual selections while STILL hydrating any
      // newly arrived QR check-in / DB records for Pending members live.
      for (final rec in existing) {
        if (activeIds.contains(rec.memberId) &&
            !_draftMarks.containsKey(rec.memberId)) {
          _draftMarks[rec.memberId] = _MemberMark(
            rec.status,
            rec.attendanceType,
            rec.editReason,
          );
        }
      }
    }

    _initializedFromDb = true;
    _initializedEventId = widget.event.id;
  }

  Future<void> _showBigEventQrDialog(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final qrPayload = 'NKM-EVENT:${widget.event.id}';

    await showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.backgroundWarm,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppColors.goldBright, width: 2),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.3),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
                decoration: const BoxDecoration(
                  gradient: LinearGradient(
                    colors: AppColors.maroonRoyalGradient,
                  ),
                  border: Border(
                    bottom: BorderSide(color: AppColors.goldBright, width: 1.5),
                  ),
                ),
                child: Row(
                  children: [
                    const Icon(
                      Icons.qr_code_2_rounded,
                      color: AppColors.goldLight,
                      size: 28,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TranslatedText(
                            widget.event.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: AppColors.goldLight,
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${isGu ? 'વિભાગ' : 'Vibhag'} ${widget.event.vibhag} • ${widget.event.date} • ${widget.event.time}',
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 12,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: Colors.white),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(18),
                        border:
                            Border.all(color: AppColors.goldBright, width: 2),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.goldDeep.withValues(alpha: 0.25),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: QrImageView(
                        data: qrPayload,
                        version: QrVersions.auto,
                        size: 250,
                        backgroundColor: Colors.white,
                        eyeStyle: const QrEyeStyle(
                          eyeShape: QrEyeShape.square,
                          color: AppColors.primaryDarkMaroon,
                        ),
                        dataModuleStyle: const QrDataModuleStyle(
                          dataModuleShape: QrDataModuleShape.square,
                          color: AppColors.primaryDarkMaroon,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    Consumer(
                      builder: (_, dialogRef, __) {
                        final members =
                            dialogRef.watch(membersStreamProvider).valueOrNull ??
                                [];
                        final vibhagActive = members
                            .where((m) =>
                                m.isActive && m.vibhag == widget.event.vibhag)
                            .toList();
                        final records = dialogRef
                                .watch(
                                    eventAttendanceStreamProvider(widget.event.id))
                                .valueOrNull ??
                            [];
                        final presentCount = records
                            .where((r) => r.status == AttendanceStatus.present)
                            .length;
                        final pendingCount =
                            (vibhagActive.length - records.length)
                                .clamp(0, vibhagActive.length);
                        return Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.surfaceCream,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(color: AppColors.goldBorder),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Text(
                                isGu
                                    ? 'હાજર: $presentCount'
                                    : 'Present: $presentCount',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: AppColors.successGreen,
                                ),
                              ),
                              Container(
                                width: 1,
                                height: 18,
                                color: AppColors.goldBorder,
                              ),
                              Text(
                                isGu
                                    ? 'બાકી: $pendingCount'
                                    : 'Pending: $pendingCount',
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 15,
                                  color: AppColors.secondarySaffron,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 10),
                    Text(
                      isGu
                          ? 'દરેક સભ્ય પોતાના ફોનમાં "QR સ્કેન હાજરી" ખોલીને આ QR સ્કેન કરે એટલે ઓટોમેટિક હાજરી થઈ જશે. બાકી સભ્યોને તમે પાછળથી ગેરહાજર કે રજા કરી શકશો.'
                          : 'Each member opens "Scan QR Attendance" on their phone and scans this code to check in automatically. Remaining members can be marked Absent or Leave manually.',
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () => Navigator.of(ctx).pop(),
                      child: Text(isGu ? 'યાદીમાં પાછા જાઓ' : 'Back to List'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAdminMemberScanner(
    List<Member> activeMembers,
    AppLocalizations l10n,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final memberMap = {for (final m in activeMembers) m.id: m};

    await Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => QrAttendanceScannerScreen(
          mode: QrScannerMode.adminScanMemberIds,
          eventName: widget.event.name,
          eligibleMembers: activeMembers,
          onAdminMemberScanned: (memberId) {
            final mem = memberMap[memberId];
            if (mem == null) {
              return isGu
                  ? '! આ સભ્ય આ વિભાગમાં મળ્યા નથી'
                  : '! Member not found in this Vibhag';
            }
            setState(() {
              _draftMarks[memberId] = const _MemberMark(
                AttendanceStatus.present,
                AttendanceType.offline,
              );
              _hasUnsavedChanges = true;
            });
            return isGu
                ? '✓ #${mem.memberNumber} ${mem.fullName} — હાજર!'
                : '✓ #${mem.memberNumber} ${mem.fullName} — Present!';
          },
        ),
      ),
    );
  }

  String _pendingLabel(AppLocalizations l10n) =>
      l10n.localeName == 'gu' ? 'બાકી' : 'Pending';

  String _retryLabel(AppLocalizations l10n) =>
      l10n.localeName == 'gu' ? 'ફરી પ્રયાસ કરો' : 'Retry';

  Future<void> _markAllPendingPresent({
    required List<Member> activeMembers,
    required AppLocalizations l10n,
  }) async {
    final pendingMembers =
        activeMembers.where((m) => !_draftMarks.containsKey(m.id)).toList();
    if (pendingMembers.isEmpty) return;

    final isGu = l10n.localeName == 'gu';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          isGu ? 'બાકી સભ્યોને હાજર કરો' : 'Mark Pending as Present',
        ),
        content: Text(
          isGu
              ? '${pendingMembers.length} બાકી સભ્યોને હાજર તરીકે ચિહ્નિત કરવાની ખાતરી કરો. પહેલાથી ચિહ્નિત હાજરી બદલાશે નહીં.'
              : 'Mark ${pendingMembers.length} pending member(s) as Present for "${widget.event.name}"? Previously marked statuses will not be overwritten.',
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

    setState(() {
      for (final m in pendingMembers) {
        _draftMarks[m.id] = const _MemberMark(AttendanceStatus.present);
      }
      _hasUnsavedChanges = true;
    });
  }

  String _formatSaveError(AppLocalizations l10n, Object error) {
    final isGu = l10n.localeName == 'gu';
    final raw = error.toString();
    if (raw.contains('Completed attendance can only be edited by Main Admin')) {
      return l10n.pastAttendanceAdminOnly;
    }
    if (raw.contains('Permission denied') || raw.contains('Only Main Admin')) {
      return isGu
          ? 'આ ક્રિયા માટે તમારી પાસે પરવાનગી નથી.'
          : 'Permission denied for this attendance action.';
    }
    if (raw.contains('Reason is required')) {
      return l10n.fieldRequired;
    }
    if (raw.contains('remain pending')) {
      return isGu
          ? 'બાકી સભ્યો બાકી હોય ત્યાં સુધી હાજરી પૂર્ણ કરી શકાતી નથી.'
          : 'Cannot complete attendance while members remain pending.';
    }
    return isGu
        ? 'હાજરી સાચવવામાં ભૂલ આવી. કૃપા કરીને ફરી પ્રયાસ કરો. ($raw)'
        : 'Failed to save attendance. Please try again. ($raw)';
  }

  Future<void> _saveWithConfirmation({
    required AppLocalizations l10n,
    required List<Member> activeMembers,
    required bool markCompleted,
  }) async {
    if (_isSaving || !_initializedFromDb) return;

    int present = 0, absent = 0, leave = 0, pending = 0;
    for (final m in activeMembers) {
      final mark = _draftMarks[m.id];
      if (mark == null) {
        pending++;
      } else if (mark.status == AttendanceStatus.present) {
        present++;
      } else if (mark.status == AttendanceStatus.leave) {
        leave++;
      } else {
        absent++;
      }
    }

    final isGu = l10n.localeName == 'gu';
    if (markCompleted && pending > 0) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text(l10n.completeAttendance),
          content: Text(
            isGu
                ? 'હજુ $pending સભ્યોની હાજરી બાકી છે. હાજરી પૂર્ણ કરવા માટે તમામ સભ્યોને હાજર, ગેરહાજર અથવા રજા તરીકે ચિહ્નિત કરો.'
                : '$pending member(s) are still Pending. Please mark every member as Present, Absent, or Leave before completing attendance.',
          ),
          actions: [
            ElevatedButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: Text(l10n.confirm),
            ),
          ],
        ),
      );
      return;
    }

    if (!markCompleted && (present + absent + leave) == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            isGu
                ? 'સાચવવા માટે ઓછામાં ઓછા એક સભ્યની હાજરી પસંદ કરો.'
                : 'Select at least one member status before saving progress.',
          ),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          markCompleted ? l10n.completeAttendance : l10n.attendanceSummaryTitle,
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${l10n.totalMembers}: ${activeMembers.length}'),
            const SizedBox(height: 6),
            Text('${l10n.statusPresent}: $present'),
            Text('${l10n.statusAbsent}: $absent'),
            Text('${l10n.statusLeave}: $leave'),
            if (!markCompleted) Text('${_pendingLabel(l10n)}: $pending'),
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
    final entries = <Map<String, dynamic>>[];
    try {
      // Never save Pending members as Absent; send only explicitly marked entries.
      for (final m in activeMembers) {
        final mark = _draftMarks[m.id];
        if (mark == null) continue;
        entries.add({
          'memberId': m.id,
          'memberNumber': m.memberNumber,
          'memberName': m.fullName,
          'status': mark.status.value,
          'attendanceType':
              mark.status == AttendanceStatus.present ? mark.type?.value : null,
        });
      }

      await ref.read(attendanceRepositoryProvider).saveAttendanceBatch(
            event: widget.event,
            entries: entries,
            markCompleted: markCompleted,
          );
      ref.invalidate(scopedAttendanceProvider);

      await OfflineAttendanceQueue.removeForEvent(widget.event.id);
      _pendingOfflineItem = null;
      _hasUnsavedChanges = false;
      if (!mounted) return;

      if (markCompleted && absent > 0) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: Text(l10n.attendanceSaved),
            content: Text(
              isGu
                  ? '$absent ગેરહાજર સભ્યો માટે ઇન-એપ ચેટ રિમાઇન્ડર શેડ્યૂલ કરવામાં આવ્યું છે (આવતીકાલે સવારે 9:00).'
                  : 'Attendance completed. In-app chat reminders for $absent absent member(s) have been queued for tomorrow 09:00 AM.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: Text(l10n.cancel),
              ),
              ElevatedButton.icon(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  context.push(
                    '/events/${widget.event.id}/absent',
                    extra: widget.event,
                  );
                },
                icon: const Icon(Icons.message_outlined, size: 18),
                label: Text(l10n.absentMembers),
              ),
            ],
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.attendanceSaved),
            backgroundColor: AppColors.successGreen,
          ),
        );
      }
      if (mounted && markCompleted) context.pop();
    } catch (e) {
      if (!mounted) return;
      if (OfflineAttendanceQueue.isLikelyNetworkError(e) && entries.isNotEmpty) {
        final offlineItem = OfflineAttendanceItem(
          eventId: widget.event.id,
          eventName: widget.event.name,
          eventDate: widget.event.date,
          vibhag: widget.event.vibhag,
          markCompleted: markCompleted,
          entries: entries,
          queuedAt: DateTime.now(),
        );
        await OfflineAttendanceQueue.enqueue(offlineItem);
        if (!mounted) return;
        setState(() {
          _pendingOfflineItem = offlineItem;
          _hasUnsavedChanges = false;
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? 'ઇન્ટરનેટ નથી — હાજરી ફોનમાં ઓફલાઇન સાચવી લીધી છે. નેટવર્ક આવશે એટલે ઓટોમેટિક અપલોડ થશે.'
                  : 'No internet — attendance saved offline on this device. Will sync automatically when online.',
            ),
            backgroundColor: AppColors.warningOrange,
            duration: const Duration(seconds: 5),
          ),
        );
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(_formatSaveError(l10n, e)),
          backgroundColor: AppColors.errorRed,
          duration: const Duration(seconds: 5),
        ),
      );
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _editPastMemberAttendance(
    Member member,
    AppLocalizations l10n,
  ) async {
    final current = _draftMarks[member.id];
    var status = current?.status ?? AttendanceStatus.present;
    final reasonCtrl = TextEditingController();
    final formKey = GlobalKey<FormState>();

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: TranslatedText(
            member.fullName,
            isPersonName: true,
            prefix: '${member.memberNumber}. ',
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      label: Text(l10n.statusPresent),
                      selected: status == AttendanceStatus.present,
                      onSelected: (_) =>
                          setDialogState(() => status = AttendanceStatus.present),
                    ),
                    ChoiceChip(
                      label: Text(l10n.statusAbsent),
                      selected: status == AttendanceStatus.absent,
                      onSelected: (_) =>
                          setDialogState(() => status = AttendanceStatus.absent),
                    ),
                    ChoiceChip(
                      label: Text(l10n.statusLeave),
                      selected: status == AttendanceStatus.leave,
                      onSelected: (_) =>
                          setDialogState(() => status = AttendanceStatus.leave),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: reasonCtrl,
                  decoration: InputDecoration(
                    labelText: l10n.editAttendanceReasonLabel,
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? l10n.fieldRequired : null,
                ),
              ],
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
        ),
      ),
    );

    if (saved == true) {
      try {
        await ref.read(attendanceRepositoryProvider).editPastAttendance(
              eventId: widget.event.id,
              memberId: member.id,
              newStatus: status,
              newType: null,
              reason: reasonCtrl.text.trim(),
            );
        ref.invalidate(scopedAttendanceProvider);
        if (!mounted) return;
        setState(() {
          _draftMarks[member.id] = _MemberMark(
            status,
            null,
            reasonCtrl.text.trim(),
          );
        });
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(l10n.attendanceSaved),
            backgroundColor: AppColors.successGreen,
          ),
        );
      } catch (e) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_formatSaveError(l10n, e)),
            backgroundColor: AppColors.errorRed,
            duration: const Duration(seconds: 5),
          ),
        );
      }
    }
  }

  Widget _filterChip({
    required _AttendanceFilter target,
    required String label,
    required int count,
    required Color accent,
  }) {
    final selected = _filter == target;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: ChoiceChip(
        label: Text(
          '$label ($count)',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : AppColors.textPrimary,
          ),
        ),
        selected: selected,
        selectedColor: accent,
        backgroundColor: AppColors.surfaceWhite,
        side: BorderSide(
          color: selected ? accent : AppColors.goldBorder.withValues(alpha: 0.8),
        ),
        showCheckmark: false,
        onSelected: (_) => setState(() => _filter = target),
      ),
    );
  }

  Widget _statusButton({
    required String label,
    required IconData icon,
    required bool selected,
    required Color activeColor,
    required VoidCallback? onTap,
  }) {
    final lightTone = Color.lerp(activeColor, Colors.white, 0.22)!;
    final darkTone = Color.lerp(activeColor, Colors.black, 0.22)!;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 5),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: selected
                  ? [lightTone, activeColor, darkTone]
                  : const [Color(0xFFFFFFFF), Color(0xFFF6E9CC)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.goldLight : AppColors.goldBorder,
              width: selected ? 1.6 : 1.2,
            ),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: activeColor.withValues(alpha: 0.45),
                      offset: const Offset(0, 3),
                      blurRadius: 6,
                    ),
                  ]
                : [
                    BoxShadow(
                      color: AppColors.goldDeep.withValues(alpha: 0.22),
                      offset: const Offset(0, 2.5),
                      blurRadius: 4,
                    ),
                    const BoxShadow(
                      color: Colors.white,
                      offset: Offset(-1, -1),
                      blurRadius: 2,
                    ),
                  ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : activeColor,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final currentUser = ref.watch(currentAppUserProvider).valueOrNull;
    final isMainAdmin = currentUser?.isMainAdmin == true;
    final isPastCompleted =
        widget.event.attendanceStatus == EventAttendanceStatus.completed;
    final isLockedForCaller = isPastCompleted && !isMainAdmin;

    final membersAsync = ref.watch(membersStreamProvider);
    final existingAsync =
        ref.watch(eventAttendanceStreamProvider(widget.event.id));

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: SafeArea(
          top: false,
          child: Column(
          children: [
            CurvedMaroonHeader(
              title: widget.event.name,
              subtitle: '${widget.event.date} • ${widget.event.time}',
              actions: (!isLockedForCaller && _initializedFromDb)
                  ? [
                      IconButton(
                        icon: const Icon(
                          Icons.qr_code_2_rounded,
                          color: AppColors.goldLight,
                        ),
                        tooltip: isGu
                            ? 'મોટો ઇવેન્ટ QR બતાવો'
                            : 'Show Big Event QR',
                        onPressed: () => _showBigEventQrDialog(context, l10n),
                      ),
                      IconButton(
                        icon: const Icon(Icons.done_all, color: Colors.white),
                        tooltip: isGu
                            ? 'બાકી સભ્યોને હાજર કરો'
                            : 'Mark Pending Present',
                        onPressed: () {
                          final active = (membersAsync.valueOrNull ?? [])
                              .where((m) =>
                                  m.isActive &&
                                  m.vibhag == widget.event.vibhag)
                              .toList();
                          _markAllPendingPresent(
                            activeMembers: active,
                            l10n: l10n,
                          );
                        },
                      ),
                    ]
                  : null,
            ),
            Expanded(
              child: membersAsync.when(
                data: (allMembers) {
                  if (existingAsync.hasError && !existingAsync.hasValue) {
                    return EmptyStateView(
                      icon: Icons.error_outline,
                      message: 'Error: ${existingAsync.error}',
                      actionLabel: _retryLabel(l10n),
                      onAction: () => ref.invalidate(
                        eventAttendanceStreamProvider(widget.event.id),
                      ),
                    );
                  }
                  if (!existingAsync.hasValue) {
                    return const Center(child: CircularProgressIndicator());
                  }

                  final activeMembers = allMembers
                      .where((m) => m.isActive && m.vibhag == widget.event.vibhag)
                      .toList();
                  final existing = existingAsync.requireValue;
                  _syncInitialRecords(activeMembers, existing);

                  int present = 0, absent = 0, leave = 0, pending = 0;
                  for (final m in activeMembers) {
                    final mark = _draftMarks[m.id];
                    if (mark == null) {
                      pending++;
                    } else if (mark.status == AttendanceStatus.present) {
                      present++;
                    } else if (mark.status == AttendanceStatus.leave) {
                      leave++;
                    } else {
                      absent++;
                    }
                  }
                  final total = activeMembers.length;
                  final marked = present + absent + leave;
                  final progress = total == 0 ? 0.0 : marked / total;
                  final completionPct = progress * 100;

                  final q = _searchQuery.toLowerCase();
                  final filteredMembers = activeMembers.where((m) {
                    if (q.isNotEmpty) {
                      final matchesQuery = m.fullName.toLowerCase().contains(q) ||
                          m.memberNumber.toString().contains(q) ||
                          m.mobileNumber.toLowerCase().contains(q);
                      if (!matchesQuery) return false;
                    }
                    final mark = _draftMarks[m.id];
                    switch (_filter) {
                      case _AttendanceFilter.all:
                        return true;
                      case _AttendanceFilter.pending:
                        return mark == null;
                      case _AttendanceFilter.present:
                        return mark?.status == AttendanceStatus.present;
                      case _AttendanceFilter.absent:
                        return mark?.status == AttendanceStatus.absent;
                      case _AttendanceFilter.leave:
                        return mark?.status == AttendanceStatus.leave;
                    }
                  }).toList();

                  return Column(
                    children: [
                      if (isPastCompleted && !isMainAdmin)
                        Container(
                          width: double.infinity,
                          color: AppColors.warningOrange.withValues(alpha: 0.15),
                          padding: const EdgeInsets.symmetric(
                              horizontal: 14, vertical: 8),
                          child: Text(
                            l10n.pastAttendanceAdminOnly,
                            style: const TextStyle(
                              color: AppColors.warningOrange,
                              fontWeight: FontWeight.w600,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      if (_pendingOfflineItem != null)
                        Container(
                          width: double.infinity,
                          margin: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.warningOrange.withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppColors.warningOrange.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Row(
                            children: [
                              const Icon(
                                Icons.cloud_off_rounded,
                                color: AppColors.warningOrange,
                                size: 20,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  isGu
                                      ? 'ઓફલાઇન કતાર (${_pendingOfflineItem!.entries.length} સભ્યો) — સર્વર પર અપલોડ બાકી'
                                      : 'Offline Queue (${_pendingOfflineItem!.entries.length} entries) — pending sync',
                                  style: const TextStyle(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12.5,
                                  ),
                                ),
                              ),
                              TextButton.icon(
                                onPressed: _isSyncingOffline
                                    ? null
                                    : () => _syncPendingOfflineNow(l10n),
                                icon: _isSyncingOffline
                                    ? const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(Icons.sync_rounded, size: 16),
                                label: Text(isGu ? 'સિંક કરો' : 'Sync Now'),
                              ),
                            ],
                          ),
                        ),
                      // Maroon + Cream + Gold Summary & Progress Card
                      RoyalFiligreeCard(
                        margin: const EdgeInsets.fromLTRB(12, 10, 12, 6),
                        padding: const EdgeInsets.all(12),
                        glowColor: AppColors.accentGold,
                        cornerLength: 14,
                        child: Column(
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  '${isGu ? 'પૂર્ણ થયેલ' : 'Marked'}: $marked / $total',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  '${completionPct.toStringAsFixed(0)}%',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13.5,
                                    color: AppColors.primaryMaroon,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: LinearProgressIndicator(
                                value: progress,
                                minHeight: 7,
                                backgroundColor: AppColors.backgroundWarm,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  pending == 0 && total > 0
                                      ? AppColors.successGreen
                                      : AppColors.primaryMaroon,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceAround,
                              children: [
                                _MiniStat(l10n.totalMembers, total,
                                    AppColors.primaryMaroon),
                                _MiniStat(l10n.statusPresent, present,
                                    AppColors.successGreen),
                                _MiniStat(l10n.statusAbsent, absent,
                                    AppColors.errorRed),
                                _MiniStat(l10n.statusLeave, leave,
                                    AppColors.warningOrange),
                                _MiniStat(_pendingLabel(l10n), pending,
                                    AppColors.secondarySaffron),
                              ],
                            ),
                          ],
                        ),
                      ),
                      // Big Event QR & Member Scanner Row
                      if (!isPastCompleted)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                          child: Row(
                            children: [
                              Expanded(
                                flex: 3,
                                child: ElevatedButton.icon(
                                  onPressed: () =>
                                      _showBigEventQrDialog(context, l10n),
                                  style: ElevatedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 10),
                                  ),
                                  icon: const Icon(Icons.qr_code_2_rounded,
                                      size: 20),
                                  label: Text(
                                    isGu
                                        ? 'મોટો ઇવેન્ટ QR બતાવો'
                                        : 'Show Big Event QR',
                                    style: const TextStyle(fontSize: 12.5),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                flex: 2,
                                child: OutlinedButton.icon(
                                  onPressed: () => _openAdminMemberScanner(
                                    activeMembers,
                                    l10n,
                                  ),
                                  style: OutlinedButton.styleFrom(
                                    minimumSize: const Size(0, 44),
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8),
                                  ),
                                  icon: const Icon(Icons.qr_code_scanner_rounded,
                                      size: 18),
                                  label: Text(
                                    isGu ? 'ID સ્કેન' : 'Scan ID',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      // Search + Bulk Pending Action Row
                      Padding(
                        padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _searchCtrl,
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v.trim()),
                                decoration: InputDecoration(
                                  hintText: l10n.searchMembersHint,
                                  prefixIcon: const Icon(Icons.search),
                                  isDense: true,
                                  suffixIcon: _searchQuery.isNotEmpty
                                      ? IconButton(
                                          icon: const Icon(Icons.clear),
                                          onPressed: () {
                                            _searchCtrl.clear();
                                            setState(() => _searchQuery = '');
                                          },
                                        )
                                      : null,
                                ),
                              ),
                            ),
                            if (!isPastCompleted && pending > 0) ...[
                              const SizedBox(width: 8),
                              OutlinedButton.icon(
                                onPressed: () => _markAllPendingPresent(
                                  activeMembers: activeMembers,
                                  l10n: l10n,
                                ),
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                ),
                                icon: const Icon(Icons.done_all, size: 18),
                                label: Text(
                                  isGu ? 'બાકી હાજર' : 'Pending ✓',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      // Status Filter Chips
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 6),
                        child: Row(
                          children: [
                            _filterChip(
                              target: _AttendanceFilter.all,
                              label: l10n.filterAll,
                              count: total,
                              accent: AppColors.primaryMaroon,
                            ),
                            _filterChip(
                              target: _AttendanceFilter.pending,
                              label: _pendingLabel(l10n),
                              count: pending,
                              accent: AppColors.secondarySaffron,
                            ),
                            _filterChip(
                              target: _AttendanceFilter.present,
                              label: l10n.statusPresent,
                              count: present,
                              accent: AppColors.successGreen,
                            ),
                            _filterChip(
                              target: _AttendanceFilter.absent,
                              label: l10n.statusAbsent,
                              count: absent,
                              accent: AppColors.errorRed,
                            ),
                            _filterChip(
                              target: _AttendanceFilter.leave,
                              label: l10n.statusLeave,
                              count: leave,
                              accent: AppColors.warningOrange,
                            ),
                          ],
                        ),
                      ),
                      // Member List
                      Expanded(
                        child: filteredMembers.isEmpty
                            ? EmptyStateView(
                                icon: Icons.people_outline,
                                message: l10n.noMembersFound,
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(12, 4, 12, 16),
                                itemCount: filteredMembers.length,
                                separatorBuilder: (_, __) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, index) {
                                  final m = filteredMembers[index];
                                  final mark = _draftMarks[m.id];
                                  final status = mark?.status;
                                  final isPending = mark == null;

                                  return Animated3DEntrance(
                                    index: index,
                                    child: RoyalFiligreeCard(
                                      cornerLength: 12,
                                      glowColor: status ==
                                              AttendanceStatus.present
                                          ? AppColors.royalEmerald
                                          : (status == AttendanceStatus.absent
                                              ? AppColors.errorRed
                                              : AppColors.secondarySaffron),
                                      padding: const EdgeInsets.all(12),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    TranslatedText(
                                                      m.fullName,
                                                      prefix: '#${m.memberNumber} • ',
                                                      style: RoyalFonts.display(
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        fontSize: 15,
                                                        color: AppColors
                                                            .primaryMaroon,
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      m.mobileNumber,
                                                      style: const TextStyle(
                                                        fontSize: 12.5,
                                                        color: AppColors
                                                            .textSecondary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              if (isPending)
                                                StatusBadge(
                                                  label: _pendingLabel(l10n),
                                                  color:
                                                      AppColors.secondarySaffron,
                                                ),
                                              if (isPastCompleted &&
                                                  isMainAdmin)
                                                IconButton(
                                                  icon: const Icon(
                                                      Icons.edit_note),
                                                  tooltip: l10n.editMember,
                                                  onPressed: () =>
                                                      _editPastMemberAttendance(
                                                          m, l10n),
                                                ),
                                            ],
                                          ),
                                          if (mark?.editReason != null &&
                                              mark!.editReason!.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              '${l10n.editAttendanceReasonLabel}: ${mark.editReason}',
                                              style: const TextStyle(
                                                fontSize: 11.5,
                                                color: AppColors.textSecondary,
                                                fontStyle: FontStyle.italic,
                                              ),
                                            ),
                                          ],
                                          const SizedBox(height: 10),
                                          Row(
                                            children: [
                                              _statusButton(
                                                label: l10n.statusPresent,
                                                icon: Icons.check_circle_outline,
                                                selected: status ==
                                                    AttendanceStatus.present,
                                                activeColor:
                                                    AppColors.successGreen,
                                                onTap: isLockedForCaller
                                                    ? null
                                                    : () => setState(() {
                                                          _draftMarks[m.id] =
                                                              const _MemberMark(
                                                            AttendanceStatus
                                                                .present,
                                                          );
                                                          _hasUnsavedChanges =
                                                              true;
                                                        }),
                                              ),
                                              const SizedBox(width: 8),
                                              _statusButton(
                                                label: l10n.statusAbsent,
                                                icon: Icons.cancel_outlined,
                                                selected: status ==
                                                    AttendanceStatus.absent,
                                                activeColor: AppColors.errorRed,
                                                onTap: isLockedForCaller
                                                    ? null
                                                    : () => setState(() {
                                                          _draftMarks[m.id] =
                                                              const _MemberMark(
                                                            AttendanceStatus
                                                                .absent,
                                                          );
                                                          _hasUnsavedChanges =
                                                              true;
                                                        }),
                                              ),
                                              const SizedBox(width: 8),
                                              _statusButton(
                                                label: l10n.statusLeave,
                                                icon: Icons.schedule_outlined,
                                                selected: status ==
                                                    AttendanceStatus.leave,
                                                activeColor:
                                                    AppColors.warningOrange,
                                                onTap: isLockedForCaller
                                                    ? null
                                                    : () => setState(() {
                                                          _draftMarks[m.id] =
                                                              const _MemberMark(
                                                            AttendanceStatus
                                                                .leave,
                                                          );
                                                          _hasUnsavedChanges =
                                                              true;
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
                      if (!isLockedForCaller)
                        SafeArea(
                          top: false,
                          child: Container(
                            padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                            decoration: BoxDecoration(
                              color: AppColors.surfaceWhite,
                              border: Border(
                                top: BorderSide(
                                  color: AppColors.goldBorder
                                      .withValues(alpha: 0.6),
                                ),
                              ),
                            ),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (pending > 0)
                                  Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: Text(
                                      isGu
                                          ? 'પૂર્ણ કરવા માટે $pending બાકી સભ્યોની હાજરી ભરો (અથવા પ્રોગ્રેસ સાચવો)'
                                          : '$pending pending remaining — Save Progress now or mark all to Complete',
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                  ),
                                Row(
                                  children: [
                                    Expanded(
                                      child: OutlinedButton(
                                        onPressed:
                                            (_isSaving || !_initializedFromDb)
                                                ? null
                                                : () => _saveWithConfirmation(
                                                      l10n: l10n,
                                                      activeMembers:
                                                          activeMembers,
                                                      markCompleted: false,
                                                    ),
                                        child: Text(l10n.saveProgress),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: ElevatedButton(
                                        onPressed: (_isSaving ||
                                                !_initializedFromDb ||
                                                pending > 0)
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
                  actionLabel: _retryLabel(l10n),
                  onAction: () => ref.invalidate(membersStreamProvider),
                ),
              ),
            ),
          ],
        ),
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
            fontWeight: FontWeight.bold,
            fontSize: 15,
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

class _MemberMark {
  final AttendanceStatus status;
  final AttendanceType? type;
  final String? editReason;

  const _MemberMark(this.status, [this.type, this.editReason]);
}
