import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../events/data/event_repository.dart';
import '../../members/data/member_repository.dart';
import '../data/report_service.dart';

enum _RangePreset { all, month, year, custom }

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  int _tabIndex = 0; // 0 = Event-wise, 1 = Member-wise
  _RangePreset _preset = _RangePreset.all;
  DateTime? _startDate;
  DateTime? _endDate;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';
  bool _isExporting = false;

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

  Future<void> _export({
    required String format,
    required AppLocalizations l10n,
    required List<EventReportRow> eventRows,
    required List<MemberReportRow> memberRows,
  }) async {
    setState(() => _isExporting = true);
    try {
      final isEventTab = _tabIndex == 0;
      final title = isEventTab ? l10n.eventWiseReport : l10n.memberWiseReport;
      final fileName = isEventTab ? 'event_report' : 'member_report';

      final headers = isEventTab
          ? [
              l10n.eventNameLabel,
              l10n.eventDateLabel,
              l10n.totalMembers,
              l10n.statusPresent,
              l10n.presentOnline,
              l10n.presentOffline,
              l10n.statusAbsent,
              l10n.statusLeave,
              l10n.attendancePercentage,
            ]
          : [
              l10n.memberNumberLabel,
              l10n.fullName,
              l10n.events,
              l10n.statusPresent,
              l10n.presentOnline,
              l10n.presentOffline,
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
                    '${r.online}',
                    '${r.offline}',
                    '${r.absent}',
                    '${r.leave}',
                    '${r.percentage.toStringAsFixed(1)}%',
                  ])
              .toList()
          : memberRows
              .map((r) => [
                    '${r.member.memberNumber}',
                    r.member.fullName,
                    '${r.totalEvents}',
                    '${r.present}',
                    '${r.online}',
                    '${r.offline}',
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
          padding: const EdgeInsets.symmetric(vertical: 10),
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
            style: TextStyle(
              fontSize: 13,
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
    final events = ref.watch(eventsStreamProvider).valueOrNull ?? [];
    final members = ref.watch(membersStreamProvider).valueOrNull ?? [];
    final records = ref.watch(allAttendanceStreamProvider).valueOrNull ?? [];

    final allEventRows = ReportService.buildEventReport(
      events: events,
      records: records,
      startDate: _startDate,
      endDate: _endDate,
    );
    final allMemberRows = ReportService.buildMemberReport(
      members: members,
      records: records,
      startDate: _startDate,
      endDate: _endDate,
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
        ? allMemberRows
        : allMemberRows
            .where((r) =>
                r.member.fullName.toLowerCase().contains(q) ||
                r.member.memberNumber.toString().contains(q))
            .toList();

    final avgPct = _tabIndex == 0
        ? (eventRows.isEmpty
            ? 0.0
            : eventRows.fold<double>(0, (s, r) => s + r.percentage) /
                eventRows.length)
        : (memberRows.isEmpty
            ? 0.0
            : memberRows.fold<double>(0, (s, r) => s + r.percentage) /
                memberRows.length);

    return Scaffold(
      body: Column(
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: Row(
              children: [
                _tabPill(0, l10n.eventWiseReport),
                const SizedBox(width: 10),
                _tabPill(1, l10n.memberWiseReport),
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
              ],
            ),
          ),
          // Summary Strip
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppColors.surfaceCream,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: AppColors.goldBorder.withValues(alpha: 0.7),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_tabIndex == 0 ? l10n.events : l10n.members}: ${_tabIndex == 0 ? eventRows.length : memberRows.length}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    '${l10n.attendancePercentage}: ${avgPct.toStringAsFixed(1)}%',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryMaroon,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Expanded(
            child: _tabIndex == 0
                ? (eventRows.isEmpty
                    ? EmptyStateView(
                        icon: Icons.bar_chart_outlined,
                        message: l10n.noEventsFound,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: eventRows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final r = eventRows[i];
                          return Card(
                            child: ListTile(
                              title: Text(
                                '${r.event.name} (${r.event.date})',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${l10n.statusPresent}: ${r.present} (${l10n.presentOnline}: ${r.online}, ${l10n.presentOffline}: ${r.offline}) • ${l10n.statusAbsent}: ${r.absent} • ${l10n.statusLeave}: ${r.leave}',
                              ),
                              trailing: StatusBadge(
                                label: '${r.percentage.toStringAsFixed(1)}%',
                                color: AppColors.primaryMaroon,
                              ),
                            ),
                          );
                        },
                      ))
                : (memberRows.isEmpty
                    ? EmptyStateView(
                        icon: Icons.people_outline,
                        message: l10n.noMembersFound,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: memberRows.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final r = memberRows[i];
                          return Card(
                            child: ListTile(
                              title: Text(
                                '${r.member.memberNumber}. ${r.member.fullName}',
                                style: const TextStyle(
                                    fontWeight: FontWeight.w600),
                              ),
                              subtitle: Text(
                                '${l10n.statusPresent}: ${r.present}/${r.totalEvents} (${l10n.presentOnline}: ${r.online}, ${l10n.presentOffline}: ${r.offline}) • ${l10n.statusAbsent}: ${r.absent} • ${l10n.statusLeave}: ${r.leave}',
                              ),
                              trailing: StatusBadge(
                                label: '${r.percentage.toStringAsFixed(1)}%',
                                color: AppColors.primaryMaroon,
                              ),
                            ),
                          );
                        },
                      )),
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
    );
  }
}
