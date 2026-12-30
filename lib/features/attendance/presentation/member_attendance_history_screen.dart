import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../data/attendance_repository.dart';
import '../domain/attendance_model.dart';

enum _PeriodFilter { thisYear, thisMonth, all }

class MemberAttendanceHistoryView extends ConsumerStatefulWidget {
  final String memberId;

  const MemberAttendanceHistoryView({super.key, required this.memberId});

  @override
  ConsumerState<MemberAttendanceHistoryView> createState() =>
      _MemberAttendanceHistoryViewState();
}

class _MemberAttendanceHistoryViewState
    extends ConsumerState<MemberAttendanceHistoryView> {
  _PeriodFilter _period = _PeriodFilter.thisYear;

  String _statusText(AppLocalizations l10n, AttendanceRecord r) {
    if (r.status == AttendanceStatus.present) {
      if (r.attendanceType == AttendanceType.online) {
        return '${l10n.statusPresent} – ${l10n.presentOnline}';
      }
      if (r.attendanceType == AttendanceType.offline) {
        return '${l10n.statusPresent} – ${l10n.presentOffline}';
      }
      return l10n.statusPresent;
    }
    return r.status == AttendanceStatus.leave
        ? l10n.statusLeave
        : l10n.statusAbsent;
  }

  Color _statusColor(AttendanceRecord r) {
    switch (r.status) {
      case AttendanceStatus.present:
        return AppColors.successGreen;
      case AttendanceStatus.leave:
        return AppColors.warningOrange;
      case AttendanceStatus.absent:
        return AppColors.errorRed;
    }
  }

  IconData _statusIcon(AttendanceRecord r) {
    switch (r.status) {
      case AttendanceStatus.present:
        return Icons.check_circle;
      case AttendanceStatus.leave:
        return Icons.access_time_filled;
      case AttendanceStatus.absent:
        return Icons.cancel;
    }
  }

  Widget _periodPill(_PeriodFilter filter, String label) {
    final selected = _period == filter;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _period = filter),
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final historyAsync =
        ref.watch(memberAttendanceHistoryProvider(widget.memberId));

    return historyAsync.when(
      data: (allRecords) {
        if (allRecords.isEmpty) {
          return EmptyStateView(
            icon: Icons.fact_check_outlined,
            message: l10n.noAttendanceHistory,
          );
        }

        final now = DateTime.now();
        final records = allRecords.where((r) {
          if (_period == _PeriodFilter.all) return true;
          final dt = DateTime.tryParse(r.eventDate);
          if (dt == null) return true;
          if (_period == _PeriodFilter.thisYear) return dt.year == now.year;
          return dt.year == now.year && dt.month == now.month;
        }).toList();

        final presentCount = records
            .where((r) => r.status == AttendanceStatus.present)
            .length;
        final onlineCount = records
            .where((r) =>
                r.status == AttendanceStatus.present &&
                r.attendanceType == AttendanceType.online)
            .length;
        final offlineCount = records
            .where((r) =>
                r.status == AttendanceStatus.present &&
                r.attendanceType == AttendanceType.offline)
            .length;
        final absentCount = records
            .where((r) => r.status == AttendanceStatus.absent)
            .length;
        final leaveCount = records
            .where((r) => r.status == AttendanceStatus.leave)
            .length;
        final pct = records.isEmpty ? 0.0 : (presentCount / records.length) * 100;

        final periodSubtitle = _period == _PeriodFilter.thisYear
            ? l10n.thisYear
            : (_period == _PeriodFilter.thisMonth
                ? l10n.thisMonth
                : l10n.filterAll);

        return ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _periodPill(_PeriodFilter.thisYear, l10n.thisYear),
                  _periodPill(_PeriodFilter.thisMonth, l10n.thisMonth),
                  _periodPill(_PeriodFilter.all, l10n.filterAll),
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Circular Ring Gauge + Summary Table Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: Column(
                  children: [
                    GoldOrnamentDivider(label: l10n.yourAttendance),
                    const SizedBox(height: 16),
                    AttendanceRingGauge(
                      percentage: pct,
                      subtitle: periodSubtitle,
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 14,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.backgroundWarm,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: AppColors.goldBorder.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Column(
                        children: [
                          _SummaryRow(l10n.events, '${records.length}'),
                          const SizedBox(height: 6),
                          _SummaryRow(l10n.statusPresent, '$presentCount'),
                          const SizedBox(height: 6),
                          _SummaryRow(l10n.statusAbsent, '$absentCount'),
                          const SizedBox(height: 6),
                          _SummaryRow(l10n.statusLeave, '$leaveCount'),
                          if (onlineCount > 0 || offlineCount > 0) ...[
                            const Divider(height: 14),
                            Text(
                              '${l10n.presentOnline}: $onlineCount  •  ${l10n.presentOffline}: $offlineCount',
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Maroon "Attendance History" Header Banner + White List Card
            Container(
              decoration: BoxDecoration(
                color: AppColors.surfaceWhite,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.goldBorder.withValues(alpha: 0.8),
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
                      l10n.myAttendance,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  ...records.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final r = entry.value;
                    final color = _statusColor(r);
                    return Column(
                      children: [
                        if (idx > 0) const Divider(height: 1),
                        ListTile(
                          leading: Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: AppColors.accentGold.withValues(alpha: 0.15),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(
                              Icons.event_note,
                              size: 18,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                          title: Text(
                            r.eventName,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '${r.eventDate} • ${_statusText(l10n, r)}',
                            style: const TextStyle(fontSize: 12.5),
                          ),
                          trailing: Icon(_statusIcon(r), color: color),
                        ),
                      ],
                    );
                  }),
                ],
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
    );
  }
}

class _SummaryRow extends StatelessWidget {
  final String label;
  final String value;
  const _SummaryRow(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          flex: 3,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AppColors.textPrimary,
            ),
          ),
        ),
        const Text(
          ':',
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppColors.textSecondary,
          ),
        ),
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

class MemberAttendanceHistoryScreen extends StatelessWidget {
  final String memberId;
  final String memberName;

  const MemberAttendanceHistoryScreen({
    super.key,
    required this.memberId,
    required this.memberName,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
            CurvedMaroonHeader(title: '$memberName • ${l10n.attendance}'),
            Expanded(child: MemberAttendanceHistoryView(memberId: memberId)),
          ],
        ),
      ),
    );
  }
}
