import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/vibhag_switcher_pill.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_providers.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../data/report_service.dart';

enum _RangePreset { all, month, year, custom }

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _tabIndex = 0; // 0 = Event-wise, 1 = Member-wise, 2 = Top 10 Leaderboard
  _RangePreset _preset = _RangePreset.all;
  bool _onlyCompletedEvents = false;
  int _memberSortMode = 0; // 0 = number, 1 = highest %, 2 = lowest %
  String? _selectedEventId;
  String? _selectedMemberId;
  DateTime? _startDate;
  DateTime? _endDate;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _isExporting = false;

  Future<void> _openMemberChat(Member m) async {
    try {
      final cid = await ref
          .read(chatRepositoryProvider)
          .getOrCreateConversation(memberId: m.id);
      if (!mounted) return;
      context.push(
        '/chat/conversation/$cid',
        extra: {
          'title': '${m.memberNumber}. ${m.fullName}',
          'subtitle': m.mobileNumber,
          'memberId': m.id,
        },
      );
    } catch (_) {}
  }

  Widget _memberAvatar(Member m) {
    final photo = m.displayChatPhotoUrl;
    return Container(
      padding: const EdgeInsets.all(1.5),
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        gradient: LinearGradient(colors: AppColors.goldMetallicGradient),
      ),
      child: CircleAvatar(
        radius: 19,
        backgroundColor: AppColors.primaryMaroon,
        child: photo != null
            ? ClipOval(
                child: Image.network(
                  photo,
                  width: 38,
                  height: 38,
                  fit: BoxFit.cover,
                  alignment: const Alignment(0, -0.78),
                  errorBuilder: (_, __, ___) => Text(
                    '${m.memberNumber}',
                    style: const TextStyle(
                      color: AppColors.goldLight,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              )
            : Text(
                '${m.memberNumber}',
                style: const TextStyle(
                  color: AppColors.goldLight,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.invalidate(scopedAttendanceProvider);
      }
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectPreset(_RangePreset preset) async {
    final now = DateTime.now();
    if (preset == _RangePreset.all) {
      setState(() {
        _preset = preset;
        _startDate = null;
        _endDate = null;
      });
    } else if (preset == _RangePreset.month) {
      setState(() {
        _preset = preset;
        _startDate = DateTime(now.year, now.month, 1);
        _endDate = DateTime(now.year, now.month + 1, 0);
      });
    } else if (preset == _RangePreset.year) {
      setState(() {
        _preset = preset;
        _startDate = DateTime(now.year, 1, 1);
        _endDate = DateTime(now.year, 12, 31);
      });
    } else {
      final range = await showDateRangePicker(
        context: context,
        firstDate: DateTime(2020),
        lastDate: DateTime(2035),
      );
      if (range != null) {
        setState(() {
          _preset = preset;
          _startDate = range.start;
          _endDate = range.end;
        });
      }
    }
  }

  List<MemberReportRow> _buildLeaderboard(List<MemberReportRow> rows) {
    final sorted = rows.where((r) => r.totalEvents > 0).toList()
      ..sort((a, b) {
        final pctCmp = b.percentage.compareTo(a.percentage);
        if (pctCmp != 0) return pctCmp;
        final presCmp = b.present.compareTo(a.present);
        if (presCmp != 0) return presCmp;
        return a.member.memberNumber.compareTo(b.member.memberNumber);
      });
    return sorted.take(10).toList();
  }

  String _periodLabel(AppLocalizations l10n) {
    switch (_preset) {
      case _RangePreset.month:
        return l10n.thisMonth;
      case _RangePreset.year:
        return l10n.thisYear;
      case _RangePreset.custom:
        if (_startDate != null && _endDate != null) {
          return '${_startDate!.day}/${_startDate!.month}/${_startDate!.year} - ${_endDate!.day}/${_endDate!.month}/${_endDate!.year}';
        }
        return l10n.customRange;
      case _RangePreset.all:
        return l10n.filterAll;
    }
  }

  Future<void> _exportMemberCertificate(
    MemberReportRow row,
    int rank,
    AppLocalizations l10n,
  ) async {
    setState(() => _isExporting = true);
    try {
      final isGu = l10n.localeName == 'gu';
      await ReportService.exportCertificatePdf(
        member: row.member,
        presentCount: row.present,
        totalEvents: row.totalEvents,
        percentage: row.percentage,
        periodLabel: _periodLabel(l10n),
        rank: rank,
        isGu: isGu,
      );
    } catch (e) {
      if (!mounted) return;
      final isGu = Localizations.localeOf(context).languageCode == 'gu';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppErrorFormatter.format(e, isGu: isGu)),
          backgroundColor: AppColors.errorRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Future<void> _export({
    required String format,
    required AppLocalizations l10n,
    required List<EventReportRow> eventRows,
    required List<MemberReportRow> memberRows,
  }) async {
    setState(() => _isExporting = true);
    try {
      final isEventTab = _tabIndex == 0;
      final isLeaderboardTab = _tabIndex == 2;
      final isGu = l10n.localeName == 'gu';
      final effectiveMemberRows =
          isLeaderboardTab ? _buildLeaderboard(memberRows) : memberRows;
      final title = isEventTab
          ? l10n.eventWiseReport
          : isLeaderboardTab
              ? (isGu ? 'ટોપ 10 હાજરી લીડરબોર્ડ' : 'Top 10 Leaderboard')
              : l10n.memberWiseReport;
      final fileName = isEventTab
          ? 'event_report'
          : isLeaderboardTab
              ? 'top10_leaderboard'
              : 'member_report';

      final hasLegacyModes = isEventTab
          ? eventRows.any((r) => r.online > 0 || r.offline > 0)
          : effectiveMemberRows.any((r) => r.online > 0 || r.offline > 0);

      final headers = isEventTab
          ? [
              l10n.eventNameLabel,
              l10n.eventDateLabel,
              l10n.totalMembers,
              l10n.statusPresent,
              if (hasLegacyModes) l10n.presentOnline,
              if (hasLegacyModes) l10n.presentOffline,
              l10n.statusAbsent,
              l10n.statusLeave,
              l10n.attendancePercentage,
            ]
          : [
              l10n.memberNumberLabel,
              l10n.fullName,
              l10n.events,
              l10n.statusPresent,
              if (hasLegacyModes) l10n.presentOnline,
              if (hasLegacyModes) l10n.presentOffline,
              l10n.statusAbsent,
              l10n.statusLeave,
              l10n.attendancePercentage,
            ];

      final rows = isEventTab
          ? eventRows
              .map((r) => [
                    r.event.name,
                    r.event.date,
                    '${r.total}',
                    '${r.present}',
                    if (hasLegacyModes) '${r.online}',
                    if (hasLegacyModes) '${r.offline}',
                    '${r.absent}',
                    '${r.leave}',
                    '${r.percentage.toStringAsFixed(1)}%',
                  ])
              .toList()
          : effectiveMemberRows
              .map((r) => [
                    '${r.member.memberNumber}',
                    r.member.fullName,
                    '${r.totalEvents}',
                    '${r.present}',
                    if (hasLegacyModes) '${r.online}',
                    if (hasLegacyModes) '${r.offline}',
                    '${r.absent}',
                    '${r.leave}',
                    '${r.percentage.toStringAsFixed(1)}%',
                  ])
              .toList();

      if (format == 'preview') {
        await ReportService.previewPdf(
          title: title,
          headers: headers,
          rows: rows,
        );
      } else if (format == 'pdf') {
        await ReportService.exportPdf(
          title: title,
          headers: headers,
          rows: rows,
          fileName: fileName,
        );
      } else if (format == 'excel') {
        await ReportService.exportExcel(
          title: title,
          headers: headers,
          rows: rows,
          fileName: fileName,
        );
      } else {
        await ReportService.exportCsv(
          title: title,
          headers: headers,
          rows: rows,
          fileName: fileName,
        );
      }
    } finally {
      if (mounted) setState(() => _isExporting = false);
    }
  }

  Widget _tabPill(int index, String label) {
    final selected = _tabIndex == index;
    return Expanded(
      child: InkWell(
        onTap: () => setState(() => _tabIndex = index),
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 4),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryMaroon : AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(22),
            border: Border.all(
              color: selected ? AppColors.primaryMaroon : AppColors.goldBorder,
            ),
          ),
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final activeVibhag = ref.watch(activeVibhagProvider);
    final events = (ref.watch(eventsStreamProvider).valueOrNull ?? [])
        .where((e) => e.vibhag == activeVibhag)
        .toList();
    final recordsAsync = ref.watch(
      scopedAttendanceProvider(
        AttendanceQueryScope(
          eventId: _selectedEventId,
          memberId: _selectedMemberId,
        ),
      ),
    );
    final rawRecords = recordsAsync.valueOrNull ?? [];
    final eventIds = events.map((e) => e.id).toSet();
    final records =
        rawRecords.where((r) => eventIds.contains(r.eventId)).toList();
    final recordedMemberIds = records.map((r) => r.memberId).toSet();
    final members = (ref.watch(membersStreamProvider).valueOrNull ?? [])
        .where(
          (m) =>
              m.vibhag == activeVibhag || recordedMemberIds.contains(m.id),
        )
        .toList();

    final rawEventRows = ReportService.buildEventReport(
      events: events,
      records: records,
      startDate: _startDate,
      endDate: _endDate,
      eventId: _selectedEventId,
      memberId: _selectedMemberId,
    );
    final allEventRows = _onlyCompletedEvents
        ? rawEventRows
            .where((r) =>
                r.event.status != EventStatus.cancelled && r.total > 0)
            .toList()
        : rawEventRows;
    final allMemberRows = ReportService.buildMemberReport(
      members: members,
      records: records,
      startDate: _startDate,
      endDate: _endDate,
      eventId: _selectedEventId,
      memberId: _selectedMemberId,
    );

    final q = _searchQuery.toLowerCase();
    final eventRows = q.isEmpty
        ? allEventRows
        : allEventRows
            .where((r) =>
                r.event.name.toLowerCase().contains(q) ||
                r.event.date.contains(q))
            .toList();
    final memberRows = q.isEmpty
        ? List<MemberReportRow>.from(allMemberRows)
        : allMemberRows
            .where((r) =>
                r.member.fullName.toLowerCase().contains(q) ||
                r.member.memberNumber.toString().contains(q))
            .toList();

    if (_memberSortMode == 1) {
      memberRows.sort((a, b) => b.percentage.compareTo(a.percentage));
    } else if (_memberSortMode == 2) {
      memberRows.sort((a, b) {
        if (a.totalEvents == 0 && b.totalEvents > 0) return 1;
        if (b.totalEvents == 0 && a.totalEvents > 0) return -1;
        return a.percentage.compareTo(b.percentage);
      });
    }

    final totalPresentSum = _tabIndex == 0
        ? eventRows.fold<int>(0, (s, r) => s + r.present)
        : memberRows.fold<int>(0, (s, r) => s + r.present);
    final totalAbsentSum = _tabIndex == 0
        ? eventRows.fold<int>(0, (s, r) => s + r.absent)
        : memberRows.fold<int>(0, (s, r) => s + r.absent);
    final totalLeaveSum = _tabIndex == 0
        ? eventRows.fold<int>(0, (s, r) => s + r.leave)
        : memberRows.fold<int>(0, (s, r) => s + r.leave);

    final isGu = l10n.localeName == 'gu';
    final leaderboardRows = _buildLeaderboard(memberRows);
    final recordedEventRows = eventRows.where((r) => r.total > 0).toList();
    final recordedMemberRows =
        memberRows.where((r) => r.totalEvents > 0).toList();
    final avgPct = _tabIndex == 0
        ? (recordedEventRows.isEmpty
            ? 0.0
            : recordedEventRows.fold<double>(0, (s, r) => s + r.percentage) /
                recordedEventRows.length)
        : (recordedMemberRows.isEmpty
            ? 0.0
            : recordedMemberRows.fold<double>(0, (s, r) => s + r.percentage) /
                recordedMemberRows.length);

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: l10n.reports,
            actions: [
              IconButton(
                icon: const Icon(Icons.print_outlined, color: Colors.white),
                onPressed: _isExporting
                    ? null
                    : () => _export(
                          format: 'preview',
                          l10n: l10n,
                          eventRows: eventRows,
                          memberRows: memberRows,
                        ),
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Column(
              children: [
                const Center(child: VibhagSwitcherPill()),
                const SizedBox(height: 8),
                Row(
                  children: [
                    _tabPill(0, l10n.eventWiseReport),
                    const SizedBox(width: 8),
                    _tabPill(1, l10n.memberWiseReport),
                    const SizedBox(width: 8),
                    _tabPill(2, isGu ? 'ટોપ 10' : 'Top 10'),
                  ],
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: _tabIndex == 0
                    ? l10n.eventNameLabel
                    : l10n.searchMembersHint,
                prefixIcon: const Icon(Icons.search),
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
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Row(
              children: [
                FilterChip(
                  label: Text(l10n.filterAll),
                  selected: _preset == _RangePreset.all,
                  onSelected: (_) => _selectPreset(_RangePreset.all),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(l10n.thisMonth),
                  selected: _preset == _RangePreset.month,
                  onSelected: (_) => _selectPreset(_RangePreset.month),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(l10n.thisYear),
                  selected: _preset == _RangePreset.year,
                  onSelected: (_) => _selectPreset(_RangePreset.year),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  label: Text(l10n.customRange),
                  selected: _preset == _RangePreset.custom,
                  onSelected: (_) => _selectPreset(_RangePreset.custom),
                ),
                const SizedBox(width: 10),
                if (_tabIndex == 0)
                  FilterChip(
                    label: Text(
                      isGu ? 'ફક્ત પૂર્ણ થયેલ' : 'Recorded Only',
                    ),
                    selected: _onlyCompletedEvents,
                    onSelected: (sel) =>
                        setState(() => _onlyCompletedEvents = sel),
                  ),
                if (_tabIndex == 1)
                  ActionChip(
                    backgroundColor: AppColors.creamCard,
                    side: const BorderSide(color: AppColors.goldBorder),
                    avatar: Icon(
                      _memberSortMode == 0
                          ? Icons.format_list_numbered
                          : _memberSortMode == 1
                              ? Icons.arrow_downward_rounded
                              : Icons.arrow_upward_rounded,
                      size: 16,
                      color: AppColors.primaryMaroon,
                    ),
                    label: Text(
                      _memberSortMode == 0
                          ? (isGu ? 'ક્રમ: નંબર' : 'Sort: #No')
                          : _memberSortMode == 1
                              ? (isGu ? 'વધુ હાજરી ↓' : 'Highest % ↓')
                              : (isGu ? 'ઓછી હાજરી ↑' : 'Lowest % ↑'),
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                    onPressed: () => setState(
                      () => _memberSortMode = (_memberSortMode + 1) % 3,
                    ),
                  ),
              ],
            ),
          ),
          // Single-Event & Single-Member Selectors
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    initialValue: _selectedEventId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.events,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 11),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l10n.filterAll),
                      ),
                      ...events.map(
                        (e) => DropdownMenuItem<String?>(
                          value: e.id,
                          child: TranslatedText(
                            e.name,
                            suffix: ' (${e.date})',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) => setState(() => _selectedEventId = val),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String?>(
                    initialValue: _selectedMemberId,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: l10n.members,
                      isDense: true,
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 11),
                    ),
                    items: [
                      DropdownMenuItem<String?>(
                        value: null,
                        child: Text(l10n.filterAll),
                      ),
                      ...members.map(
                        (m) => DropdownMenuItem<String?>(
                          value: m.id,
                          child: TranslatedText(
                            m.fullName,
                            prefix: '${m.memberNumber}. ',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ],
                    onChanged: (val) => setState(() => _selectedMemberId = val),
                  ),
                ),
              ],
            ),
          ),
          // Summary Strip
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.cardBg(context),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.cardBorder(context),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${_tabIndex == 0 ? l10n.events : l10n.members}: ${_tabIndex == 0 ? eventRows.length : memberRows.length}',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          color: AppColors.textMain(context),
                        ),
                      ),
                      Text(
                        '${l10n.attendancePercentage}: ${avgPct.toStringAsFixed(1)}%',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.isDark(context)
                              ? AppColors.goldLight
                              : AppColors.primaryMaroon,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '✓ ${l10n.statusPresent}: $totalPresentSum  •  ✕ ${l10n.statusAbsent}: $totalAbsentSum  •  ${l10n.statusLeave}: $totalLeaveSum',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textMuted(context),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: recordsAsync.hasError && !recordsAsync.hasValue
                ? EmptyStateView(
                    icon: Icons.error_outline,
                    message: 'Error: ${recordsAsync.error}',
                    actionLabel: isGu ? 'ફરી પ્રયાસ કરો' : 'Retry',
                    onAction: () => ref.invalidate(scopedAttendanceProvider),
                  )
                : recordsAsync.isLoading && !recordsAsync.hasValue
                    ? const Center(child: CircularProgressIndicator())
                    : RefreshIndicator(
                        color: AppColors.primaryMaroon,
                        onRefresh: () async {
                          ref.invalidate(eventsStreamProvider);
                          ref.invalidate(membersStreamProvider);
                          ref.invalidate(scopedAttendanceProvider);
                          await Future<void>.delayed(
                              const Duration(milliseconds: 400));
                        },
                        child: _tabIndex == 0
                            ? (eventRows.isEmpty
                                ? ListView(
                                    children: [
                                      EmptyStateView(
                                        icon: Icons.bar_chart_outlined,
                                        message: l10n.noEventsFound,
                                      ),
                                    ],
                                  )
                                : ListView.separated(
                                    padding: const EdgeInsets.all(16),
                                    itemCount: eventRows.length,
                                    separatorBuilder: (_, __) =>
                                        const SizedBox(height: 8),
                                    itemBuilder: (_, i) {
                                      final r = eventRows[i];
                                      final isCancelled =
                                          r.event.status ==
                                                  EventStatus.cancelled &&
                                              r.total == 0;
                                      final isPending =
                                          !isCancelled && r.total == 0;
                                      return RoyalFiligreeCard(
                                        cornerLength: 12,
                                        child: ListTile(
                                          onTap: () => context.push(
                                            '/events/${r.event.id}',
                                            extra: r.event,
                                          ),
                                          title: TranslatedText(
                                            r.event.name,
                                            suffix: ' (${r.event.date})',
                                            style: const TextStyle(
                                                fontWeight: FontWeight.w700),
                                          ),
                                          subtitle: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                isCancelled
                                                    ? (isGu
                                                        ? 'કાર્યક્રમ રદ થયેલ છે'
                                                        : 'Event cancelled')
                                                    : isPending
                                                        ? (isGu
                                                            ? 'હાજરી હજી નોંધાયેલ નથી'
                                                            : 'Attendance not recorded yet')
                                                        : '${l10n.statusPresent}: ${r.present} • ${l10n.statusAbsent}: ${r.absent} • ${l10n.statusLeave}: ${r.leave}',
                                              ),
                                              if (!isCancelled &&
                                                  !isPending) ...[
                                                const SizedBox(height: 5),
                                                ClipRRect(
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                  child: LinearProgressIndicator(
                                                    value: (r.percentage / 100)
                                                        .clamp(0.0, 1.0),
                                                    minHeight: 5,
                                                    backgroundColor:
                                                        AppColors.goldLight
                                                            .withValues(
                                                                alpha: 0.45),
                                                    valueColor:
                                                        AlwaysStoppedAnimation(
                                                      r.percentage >= 75
                                                          ? AppColors
                                                              .successGreen
                                                          : r.percentage >= 40
                                                              ? AppColors
                                                                  .warningOrange
                                                              : AppColors
                                                                  .errorRed,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                          trailing: isCancelled
                                              ? StatusBadge(
                                                  label:
                                                      isGu ? 'રદ' : 'Cancelled',
                                                  color: AppColors.errorRed,
                                                )
                                              : isPending
                                                  ? StatusBadge(
                                                      label: isGu
                                                          ? 'બાકી'
                                                          : 'Pending',
                                                      color: AppColors
                                                          .warningOrange,
                                                    )
                                                  : StatusBadge(
                                                      label:
                                                          '${r.percentage.toStringAsFixed(1)}%',
                                                      color: r.percentage >= 75
                                                          ? AppColors
                                                              .successGreen
                                                          : r.percentage >= 40
                                                              ? AppColors
                                                                  .warningOrange
                                                              : AppColors
                                                                  .errorRed,
                                                    ),
                                        ),
                                      );
                                    },
                                  ))
                            : _tabIndex == 1
                                ? (memberRows.isEmpty
                                    ? ListView(
                                        children: [
                                          EmptyStateView(
                                            icon: Icons.people_outline,
                                            message: l10n.noMembersFound,
                                          ),
                                        ],
                                      )
                                    : ListView.separated(
                                        padding: const EdgeInsets.all(16),
                                        itemCount: memberRows.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 8),
                                        itemBuilder: (_, i) {
                                          final r = memberRows[i];
                                          final pctColor = r.totalEvents == 0
                                              ? AppColors.warningOrange
                                              : (r.percentage >= 75
                                                  ? AppColors.successGreen
                                                  : r.percentage >= 40
                                                      ? AppColors.warningOrange
                                                      : AppColors.errorRed);
                                          return RoyalFiligreeCard(
                                            cornerLength: 12,
                                            child: ListTile(
                                              leading: _memberAvatar(r.member),
                                              onTap: () => context.push(
                                                '/members/${r.member.id}',
                                                extra: r.member,
                                              ),
                                              title: TranslatedText(
                                                r.member.fullName,
                                                isPersonName: true,
                                                prefix:
                                                    '${r.member.memberNumber}. ',
                                                style: const TextStyle(
                                                    fontWeight: FontWeight.w700),
                                              ),
                                              subtitle: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${l10n.statusPresent}: ${r.present}/${r.totalEvents} • ${l10n.statusAbsent}: ${r.absent} • ${l10n.statusLeave}: ${r.leave}',
                                                  ),
                                                  if (r.totalEvents > 0) ...[
                                                    const SizedBox(height: 5),
                                                    ClipRRect(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4),
                                                      child:
                                                          LinearProgressIndicator(
                                                        value:
                                                            (r.percentage / 100)
                                                                .clamp(
                                                                    0.0, 1.0),
                                                        minHeight: 5,
                                                        backgroundColor:
                                                            AppColors.goldLight
                                                                .withValues(
                                                                    alpha:
                                                                        0.45),
                                                        valueColor:
                                                            AlwaysStoppedAnimation(
                                                          pctColor,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              trailing: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  IconButton(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    icon: const Icon(
                                                      Icons.call_outlined,
                                                      size: 18,
                                                      color: AppColors
                                                          .royalEmerald,
                                                    ),
                                                    onPressed: () => ref
                                                        .read(
                                                            memberRepositoryProvider)
                                                        .openDialer(r.member
                                                            .mobileNumber),
                                                  ),
                                                  IconButton(
                                                    visualDensity:
                                                        VisualDensity.compact,
                                                    icon: const Icon(
                                                      Icons.chat_outlined,
                                                      size: 18,
                                                      color: AppColors
                                                          .primaryMaroon,
                                                    ),
                                                    onPressed: () =>
                                                        _openMemberChat(
                                                            r.member),
                                                  ),
                                                  StatusBadge(
                                                    label: r.totalEvents == 0
                                                        ? (isGu
                                                            ? 'બાકી'
                                                            : 'Pending')
                                                        : '${r.percentage.toStringAsFixed(1)}%',
                                                    color: pctColor,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          );
                                        },
                                      ))
                                : (leaderboardRows.isEmpty
                                    ? ListView(
                                        children: [
                                          EmptyStateView(
                                            icon: Icons.emoji_events_outlined,
                                            message: l10n.noMembersFound,
                                          ),
                                        ],
                                      )
                                    : ListView.separated(
                                        padding: const EdgeInsets.all(16),
                                        itemCount: leaderboardRows.length,
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(height: 10),
                                        itemBuilder: (_, i) {
                                          final r = leaderboardRows[i];
                                          final rank = i + 1;
                                          final medalColor = rank == 1
                                              ? const Color(0xFFD4AF37)
                                              : rank == 2
                                                  ? const Color(0xFF9E9E9E)
                                                  : rank == 3
                                                      ? const Color(0xFFB87333)
                                                      : AppColors.primaryMaroon;
                                          return Animated3DEntrance(
                                            index: i,
                                            child: RoyalFiligreeCard(
                                              glowColor: medalColor,
                                              borderColor: rank <= 3
                                                  ? medalColor
                                                  : AppColors.goldBorder,
                                              cornerLength: 12,
                                              child: ListTile(
                                                leading: CircleAvatar(
                                                  backgroundColor: medalColor
                                                      .withValues(alpha: 0.18),
                                                  child: Text(
                                                    '#$rank',
                                                    style: TextStyle(
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color: medalColor ==
                                                              const Color(
                                                                  0xFFD4AF37)
                                                          ? AppColors
                                                              .primaryMaroon
                                                          : medalColor,
                                                    ),
                                                  ),
                                                ),
                                                title: TranslatedText(
                                                  r.member.fullName,
                                                  isPersonName: true,
                                                  prefix:
                                                      '${r.member.memberNumber}. ',
                                                  style: const TextStyle(
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                ),
                                                subtitle: Text(
                                                  isGu
                                                      ? 'હાજર: ${r.present}/${r.totalEvents} (${r.percentage.toStringAsFixed(1)}%)'
                                                      : 'Present: ${r.present}/${r.totalEvents} (${r.percentage.toStringAsFixed(1)}%)',
                                                ),
                                                trailing: IconButton(
                                                  tooltip: isGu
                                                      ? 'સન્માન પ્રમાણપત્ર PDF શેર કરો'
                                                      : 'Share Certificate PDF',
                                                  onPressed: _isExporting
                                                      ? null
                                                      : () =>
                                                          _exportMemberCertificate(
                                                            r,
                                                            rank,
                                                            l10n,
                                                          ),
                                                  icon: const Icon(
                                                    Icons
                                                        .workspace_premium_rounded,
                                                    color:
                                                        AppColors.primaryMaroon,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          );
                                        },
                                      )),
                      ),
          ),
          // 1-Tap Export Action Bar
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      onPressed: _isExporting
                          ? null
                          : () => _export(
                                format: 'pdf',
                                l10n: l10n,
                                eventRows: eventRows,
                                memberRows: memberRows,
                              ),
                      icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                      label: const Text('PDF'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isExporting
                          ? null
                          : () => _export(
                                format: 'excel',
                                l10n: l10n,
                                eventRows: eventRows,
                                memberRows: memberRows,
                              ),
                      icon: const Icon(Icons.table_chart_outlined, size: 18),
                      label: const Text('Excel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _isExporting
                          ? null
                          : () => _export(
                                format: 'csv',
                                l10n: l10n,
                                eventRows: eventRows,
                                memberRows: memberRows,
                              ),
                      icon: const Icon(Icons.description_outlined, size: 18),
                      label: const Text('CSV'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
