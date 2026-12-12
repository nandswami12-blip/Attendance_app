import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../events/data/event_repository.dart';
import '../../members/data/member_repository.dart';
import '../data/report_service.dart';

enum _DashPeriod { thisYear, thisMonth, all }

class AttendanceDashboardScreen extends ConsumerStatefulWidget {
  const AttendanceDashboardScreen({super.key});

  @override
  ConsumerState<AttendanceDashboardScreen> createState() =>
      _AttendanceDashboardScreenState();
}

class _AttendanceDashboardScreenState
    extends ConsumerState<AttendanceDashboardScreen> {
  _DashPeriod _period = _DashPeriod.thisYear;

  Widget _periodPill(_DashPeriod p, String label) {
    final selected = _period == p;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _period = p),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryMaroon : AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? AppColors.primaryMaroon : AppColors.goldBorder,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.textPrimary,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _onRefresh() async {
    ref.invalidate(eventsStreamProvider);
    ref.invalidate(allAttendanceStreamProvider);
    ref.invalidate(membersStreamProvider);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final eventsAsync = ref.watch(eventsStreamProvider);
    final attendanceAsync = ref.watch(allAttendanceStreamProvider);
    final members = ref.watch(membersStreamProvider).valueOrNull ?? [];

    final now = DateTime.now();
    DateTime? startDate;
    DateTime? endDate;
    if (_period == _DashPeriod.thisYear) {
      startDate = DateTime(now.year, 1, 1);
      endDate = DateTime(now.year, 12, 31);
    } else if (_period == _DashPeriod.thisMonth) {
      startDate = DateTime(now.year, now.month, 1);
      endDate = DateTime(now.year, now.month + 1, 0);
    }

    final periodLabel = _period == _DashPeriod.thisYear
        ? l10n.thisYear
        : (_period == _DashPeriod.thisMonth ? l10n.thisMonth : l10n.filterAll);

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.attendanceDashboard,
            actions: [
              IconButton(
                icon: const Icon(Icons.bar_chart_rounded, color: Colors.white),
                tooltip: l10n.reports,
                onPressed: () => context.push('/reports'),
              ),
            ],
          ),
          Expanded(
            child: eventsAsync.when(
              data: (events) {
                final records = attendanceAsync.valueOrNull ?? [];
                final rows = ReportService.buildEventReport(
                  events: events,
                  records: records,
                  startDate: startDate,
                  endDate: endDate,
                );

                final memberRows = ReportService.buildMemberReport(
                  members: members.where((m) => m.isActive).toList(),
                  records: records,
                  startDate: startDate,
                  endDate: endDate,
                )..sort((a, b) => b.percentage.compareTo(a.percentage));
                final topMembers = memberRows
                    .where((m) => m.totalEvents > 0)
                    .take(3)
                    .toList();

                final totalMarks = rows.fold<int>(0, (s, r) => s + r.total);
                final totalPresent = rows.fold<int>(0, (s, r) => s + r.present);
                final totalOnline = rows.fold<int>(0, (s, r) => s + r.online);
                final totalOffline = rows.fold<int>(0, (s, r) => s + r.offline);
                final totalAbsent = rows.fold<int>(0, (s, r) => s + r.absent);
                final overallPct =
                    totalMarks == 0 ? 0.0 : (totalPresent / totalMarks) * 100;

                return RefreshIndicator(
                  onRefresh: _onRefresh,
                  color: AppColors.primaryMaroon,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: [
                            _periodPill(_DashPeriod.thisYear, l10n.thisYear),
                            _periodPill(_DashPeriod.thisMonth, l10n.thisMonth),
                            _periodPill(_DashPeriod.all, l10n.filterAll),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),

                      if (rows.isEmpty)
                        EmptyStateView(
                          icon: Icons.analytics_outlined,
                          message: l10n.noEventsFound,
                        )
                      else ...[
                        // Overall Attendance Ring Card
                        Card(
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              children: [
                                GoldOrnamentDivider(label: l10n.attendance),
                                const SizedBox(height: 16),
                                AttendanceRingGauge(
                                  percentage: overallPct,
                                  subtitle: periodLabel,
                                ),
                                const SizedBox(height: 16),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.backgroundWarm,
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: AppColors.goldBorder
                                          .withValues(alpha: 0.7),
                                    ),
                                  ),
                                  child: Column(
                                    children: [
                                      _DashRow(l10n.events, '${rows.length}'),
                                      const SizedBox(height: 4),
                                      _DashRow(
                                          l10n.attendedCount, '$totalPresent'),
                                      const SizedBox(height: 4),
                                      _DashRow(l10n.missedCount, '$totalAbsent'),
                                      const Divider(height: 14),
                                      Text(
                                        '${l10n.presentOnline}: $totalOnline  •  ${l10n.presentOffline}: $totalOffline',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Top Attending Members Card
                        if (topMembers.isNotEmpty) ...[
                          Card(
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const GoldOrnamentDivider(
                                      label: 'Top Attending Members'),
                                  const SizedBox(height: 10),
                                  ...topMembers.map(
                                    (mr) => ListTile(
                                      dense: true,
                                      contentPadding: EdgeInsets.zero,
                                      leading: CircleAvatar(
                                        radius: 16,
                                        backgroundColor:
                                            AppColors.primaryMaroon,
                                        child: Text(
                                          '${mr.member.memberNumber}',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                      title: Text(
                                        mr.member.fullName,
                                        style: const TextStyle(
                                            fontWeight: FontWeight.w600),
                                      ),
                                      subtitle: Text(
                                        '${mr.present}/${mr.totalEvents} ${l10n.events}',
                                      ),
                                      trailing: StatusBadge(
                                        label:
                                            '${mr.percentage.toStringAsFixed(0)}%',
                                        color: AppColors.successGreen,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],

                        // Maroon Header + Event Attendance List
                        Container(
                          decoration: BoxDecoration(
                            color: AppColors.surfaceWhite,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color:
                                  AppColors.goldBorder.withValues(alpha: 0.8),
                            ),
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: Column(
                            children: [
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                decoration: const BoxDecoration(
                                  color: AppColors.primaryMaroon,
                                  border: Border(
                                    bottom: BorderSide(
                                      color: AppColors.accentGold,
                                      width: 1.2,
                                    ),
                                  ),
                                ),
                                child: Text(
                                  l10n.eventWiseReport,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                              ...rows.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final r = entry.value;
                                return Column(
                                  children: [
                                    if (idx > 0) const Divider(height: 1),
                                    ListTile(
                                      title: Text(
                                        r.event.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Text(
                                        '${r.event.date} • ${l10n.presentOnline}: ${r.online} • ${l10n.presentOffline}: ${r.offline} • ${l10n.statusAbsent}: ${r.absent}',
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                      trailing: StatusBadge(
                                        label:
                                            '${r.percentage.toStringAsFixed(0)}%',
                                        color: AppColors.successGreen,
                                      ),
                                      onTap: () => context.push(
                                        '/events/${r.event.id}',
                                        extra: r.event,
                                      ),
                                    ),
                                  ],
                                );
                              }),
                            ],
                          ),
                        ),
                      ],
                    ],
                  ),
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

class _DashRow extends StatelessWidget {
  final String label;
  final String value;
  const _DashRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Text(label, style: const TextStyle(fontSize: 14)),
        ),
        const Text(':', style: TextStyle(fontWeight: FontWeight.bold)),
        Expanded(
          flex: 2,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryMaroon,
            ),
          ),
        ),
      ],
    );
  }
}
