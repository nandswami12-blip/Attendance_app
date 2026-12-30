import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/vibhag_switcher_pill.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../chat/data/chat_providers.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';
import '../data/report_service.dart';
import 'widgets/attendance_insights_widgets.dart';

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
  bool _showAllTop = false;
  bool _showAllLow = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.invalidate(scopedAttendanceProvider);
      }
    });
  }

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

  (DateTime?, DateTime?) _dateRangeForPeriod() {
    final now = DateTime.now();
    if (_period == _DashPeriod.thisYear) {
      return (DateTime(now.year, 1, 1), DateTime(now.year, 12, 31));
    }
    if (_period == _DashPeriod.thisMonth) {
      return (DateTime(now.year, now.month, 1), DateTime(now.year, now.month + 1, 0));
    }
    return (null, null);
  }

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

  Widget _statBox(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 6),
        decoration: BoxDecoration(
          color: AppColors.backgroundWarm,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: 0.45)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: RoyalFonts.display(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: color,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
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
        radius: 17,
        backgroundColor: AppColors.primaryMaroon,
        child: photo != null
            ? ClipOval(
                child: Image.network(
                  photo,
                  width: 34,
                  height: 34,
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

  Future<void> _onRefresh() async {
    ref.invalidate(eventsStreamProvider);
    ref.invalidate(scopedAttendanceProvider);
    ref.invalidate(membersStreamProvider);
    await ref
        .read(scopedAttendanceProvider(const AttendanceQueryScope()).future)
        .then<void>((_) {}, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final activeVibhag = ref.watch(activeVibhagProvider);
    final (startDate, endDate) = _dateRangeForPeriod();
    const scope = AttendanceQueryScope();
    final eventsAsync = ref.watch(eventsStreamProvider);
    final attendanceAsync = ref.watch(scopedAttendanceProvider(scope));
    final members = (ref.watch(membersStreamProvider).valueOrNull ?? [])
        .where((m) => m.vibhag == activeVibhag)
        .toList();

    final periodLabel = _period == _DashPeriod.thisYear
        ? l10n.thisYear
        : (_period == _DashPeriod.thisMonth ? l10n.thisMonth : l10n.filterAll);

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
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
          // Pinned Vibhag + Period bar so it never clips or scrolls under header
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: Column(
              children: [
                const Center(child: VibhagSwitcherPill()),
                const SizedBox(height: 10),
                Center(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        _periodPill(_DashPeriod.thisYear, l10n.thisYear),
                        _periodPill(_DashPeriod.thisMonth, l10n.thisMonth),
                        _periodPill(_DashPeriod.all, l10n.filterAll),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: eventsAsync.when(
              data: (allEvents) {
                final events = allEvents
                    .where((e) => e.vibhag == activeVibhag)
                    .toList();
                if (attendanceAsync.hasError && !attendanceAsync.hasValue) {
                  return EmptyStateView(
                    icon: Icons.error_outline,
                    message: 'Error: ${attendanceAsync.error}',
                    actionLabel: isGu ? 'ફરી પ્રયાસ કરો' : 'Retry',
                    onAction: () =>
                        ref.invalidate(scopedAttendanceProvider(scope)),
                  );
                }
                if (!attendanceAsync.hasValue) {
                  return const Center(child: CircularProgressIndicator());
                }
                final eventIds = events.map((e) => e.id).toSet();
                final records = attendanceAsync.requireValue
                    .where((r) => eventIds.contains(r.eventId))
                    .toList();
                final rows = ReportService.buildEventReport(
                  events: events,
                  records: records,
                  startDate: startDate,
                  endDate: endDate,
                );
                final heldRows = rows
                    .where((r) =>
                        r.event.status != EventStatus.cancelled || r.total > 0)
                    .toList();

                final memberRows = ReportService.buildMemberReport(
                  members: members.where((m) => m.isActive).toList(),
                  records: records,
                  startDate: startDate,
                  endDate: endDate,
                )..sort((a, b) => b.percentage.compareTo(a.percentage));
                final allTopMembers = memberRows
                    .where((m) => m.totalEvents > 0 && m.percentage >= 75)
                    .toList();
                final topMembers = _showAllTop
                    ? allTopMembers
                    : allTopMembers.take(5).toList();
                final allLowMembers = memberRows
                    .where((m) => m.totalEvents > 0 && m.percentage < 60)
                    .toList()
                  ..sort((a, b) => a.percentage.compareTo(b.percentage));
                final lowMembers = _showAllLow
                    ? allLowMembers
                    : allLowMembers.take(5).toList();

                final regularTierCount = memberRows
                    .where((m) => m.totalEvents > 0 && m.percentage >= 75)
                    .length;
                final mediumTierCount = memberRows
                    .where((m) =>
                        m.totalEvents > 0 &&
                        m.percentage >= 40 &&
                        m.percentage < 75)
                    .length;
                final lowTierCount = memberRows
                    .where((m) => m.totalEvents > 0 && m.percentage < 40)
                    .length;

                final recordedHeldRows =
                    heldRows.where((r) => r.total > 0).toList();
                final trendRows = recordedHeldRows.take(6).toList().reversed.toList();

                final totalMarks = heldRows.fold<int>(0, (s, r) => s + r.total);
                final totalPresent =
                    heldRows.fold<int>(0, (s, r) => s + r.present);
                final totalOnline =
                    heldRows.fold<int>(0, (s, r) => s + r.online);
                final totalOffline =
                    heldRows.fold<int>(0, (s, r) => s + r.offline);
                final totalAbsent =
                    heldRows.fold<int>(0, (s, r) => s + r.absent);
                final totalLeave = heldRows.fold<int>(0, (s, r) => s + r.leave);
                final overallPct =
                    totalMarks == 0 ? 0.0 : (totalPresent / totalMarks) * 100;
                final activeMemberCount =
                    members.where((m) => m.isActive).length;
                final avgPresentPerSabha = recordedHeldRows.isEmpty
                    ? 0
                    : (totalPresent / recordedHeldRows.length).round();

                return RefreshIndicator(
                  onRefresh: _onRefresh,
                  color: AppColors.primaryMaroon,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                    children: [

                      if (rows.isEmpty)
                        EmptyStateView(
                          icon: Icons.analytics_outlined,
                          message: l10n.noEventsFound,
                        )
                      else ...[
                        // Overall Attendance Ring Card + 4 Colorful Stat Cards
                        RoyalFiligreeCard(
                          glowColor: AppColors.accentGold,
                          padding: const EdgeInsets.all(16),
                          child: Column(
                            children: [
                              GoldOrnamentDivider(label: l10n.attendance),
                              const SizedBox(height: 14),
                              AttendanceRingGauge(
                                percentage: overallPct,
                                subtitle: periodLabel,
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  _statBox(
                                    l10n.events,
                                    '${heldRows.length}',
                                    AppColors.primaryMaroon,
                                  ),
                                  const SizedBox(width: 6),
                                  _statBox(
                                    l10n.statusPresent,
                                    '$totalPresent',
                                    AppColors.successGreen,
                                  ),
                                  const SizedBox(width: 6),
                                  _statBox(
                                    l10n.statusAbsent,
                                    '$totalAbsent',
                                    AppColors.errorRed,
                                  ),
                                  const SizedBox(width: 6),
                                  _statBox(
                                    l10n.statusLeave,
                                    '$totalLeave',
                                    AppColors.warningOrange,
                                  ),
                                ],
                              ),
                              const SizedBox(height: 10),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 8,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.backgroundWarm,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: AppColors.goldBorder
                                        .withValues(alpha: 0.6),
                                  ),
                                ),
                                child: Text(
                                  isGu
                                      ? '👥 સક્રિય સભ્યો: $activeMemberCount  •  📊 સરેરાશ હાજર / સભા: $avgPresentPerSabha'
                                      : '👥 Active Members: $activeMemberCount  •  📊 Avg Present / Sabha: $avgPresentPerSabha',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.primaryMaroon,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                alignment: WrapAlignment.center,
                                spacing: 10,
                                runSpacing: 6,
                                children: [
                                  StatusBadge(
                                    label: isGu
                                        ? '75%+ નિયમિત: $regularTierCount'
                                        : '75%+ Regular: $regularTierCount',
                                    color: AppColors.successGreen,
                                  ),
                                  StatusBadge(
                                    label: isGu
                                        ? '40-74% મધ્યમ: $mediumTierCount'
                                        : '40-74% Mid: $mediumTierCount',
                                    color: AppColors.warningOrange,
                                  ),
                                  StatusBadge(
                                    label: isGu
                                        ? '<40% ઓછી: $lowTierCount'
                                        : '<40% Low: $lowTierCount',
                                    color: AppColors.errorRed,
                                  ),
                                ],
                              ),
                              if (totalOnline > 0 || totalOffline > 0) ...[
                                const SizedBox(height: 6),
                                Text(
                                  '${l10n.presentOnline}: $totalOnline  •  ${l10n.presentOffline}: $totalOffline',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Mini Attendance Trend Bar Chart (last 6 recorded events)
                        if (trendRows.isNotEmpty) ...[
                          RoyalFiligreeCard(
                            glowColor: AppColors.secondarySaffron,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              children: [
                                GoldOrnamentDivider(
                                  label: isGu
                                      ? 'હાજરી ટ્રેન્ડ (છેલ્લા ${trendRows.length} કાર્યક્રમો)'
                                      : 'Attendance Trend (Last ${trendRows.length})',
                                ),
                                const SizedBox(height: 12),
                                SizedBox(
                                  height: 152,
                                  child: Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceEvenly,
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: trendRows.map((tr) {
                                      final pct = tr.percentage.clamp(0, 100);
                                      final barColor = pct >= 75
                                          ? AppColors.successGreen
                                          : pct >= 40
                                              ? AppColors.warningOrange
                                              : AppColors.errorRed;
                                      final dateLabel = tr.event.date.length >= 10
                                          ? '${tr.event.date.substring(8, 10)}/${tr.event.date.substring(5, 7)}'
                                          : tr.event.date;
                                      return Expanded(
                                        child: InkWell(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          onTap: () => context.push(
                                            '/events/${tr.event.id}',
                                            extra: tr.event,
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                                horizontal: 4),
                                            child: Column(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.end,
                                              children: [
                                                Text(
                                                  '${pct.toStringAsFixed(0)}%',
                                                  style: TextStyle(
                                                    fontSize: 11.5,
                                                    fontWeight: FontWeight.bold,
                                                    color: barColor,
                                                  ),
                                                ),
                                                Text(
                                                  '${tr.present}/${tr.total}',
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                                ),
                                                const SizedBox(height: 4),
                                                Container(
                                                  height: (pct / 100) * 66 + 8,
                                                  width: trendRows.length <= 3
                                                      ? 38
                                                      : 24,
                                                  decoration: BoxDecoration(
                                                    gradient: LinearGradient(
                                                      colors: [
                                                        barColor,
                                                        barColor.withValues(
                                                            alpha: 0.65),
                                                      ],
                                                      begin:
                                                          Alignment.topCenter,
                                                      end: Alignment
                                                          .bottomCenter,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                            8),
                                                    border: Border.all(
                                                      color: AppColors.goldLight,
                                                      width: 0.8,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(height: 5),
                                                TranslatedText(
                                                  tr.event.name,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  textAlign: TextAlign.center,
                                                  style: TextStyle(
                                                    fontSize: 10.5,
                                                    fontWeight: FontWeight.w600,
                                                    color: AppColors.textMain(
                                                        context),
                                                  ),
                                                ),
                                                Text(
                                                  dateLabel,
                                                  maxLines: 1,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                  style: const TextStyle(
                                                    fontSize: 10,
                                                    color:
                                                        AppColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Top Attending Members Card (expandable)
                        ConsecutiveAbsentFollowUpCard(
                          events: events,
                          records: attendanceAsync.requireValue,
                          activeMembers: members,
                          onChatTap: _openMemberChat,
                        ),
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              onPressed: () => showTopLeaderboardSheet(
                                context,
                                vibhag: activeVibhag,
                                isGu: isGu,
                              ),
                              icon: const Icon(Icons.emoji_events_outlined),
                              label: Text(
                                isGu
                                    ? '🏆 વાર્ષિક શ્રેષ્ઠ નિયમિત સભ્યો (Top 10)'
                                    : '🏆 Annual Top 10 Regular Members',
                              ),
                            ),
                          ),
                        ),
                        if (topMembers.isNotEmpty) ...[
                          RoyalFiligreeCard(
                            glowColor: AppColors.royalEmerald,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                GoldOrnamentDivider(
                                  label: isGu
                                      ? 'ટોચના નિયમિત સભ્યો (${allTopMembers.length})'
                                      : 'Top Regular Members (${allTopMembers.length})',
                                ),
                                const SizedBox(height: 8),
                                ...topMembers.map(
                                  (mr) => ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: _memberAvatar(mr.member),
                                    title: TranslatedText(
                                      mr.member.fullName,
                                      isPersonName: true,
                                      prefix: '#${mr.member.memberNumber} • ',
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
                                    onTap: () => context.push(
                                      '/members/${mr.member.id}',
                                      extra: mr.member,
                                    ),
                                  ),
                                ),
                                if (allTopMembers.length > 5)
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      onPressed: () => setState(
                                        () => _showAllTop = !_showAllTop,
                                      ),
                                      child: Text(
                                        _showAllTop
                                            ? (isGu ? 'ઓછા જુઓ' : 'Show Less')
                                            : (isGu
                                                ? 'બધા ${allTopMembers.length} જુઓ'
                                                : 'View All (${allTopMembers.length})'),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Needs Attention (Low Attendance Members, expandable)
                        if (lowMembers.isNotEmpty) ...[
                          RoyalFiligreeCard(
                            glowColor: AppColors.errorRed,
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                GoldOrnamentDivider(
                                  label: isGu
                                      ? 'ધ્યાન આપવા જેવા (<60% • ${allLowMembers.length})'
                                      : 'Needs Attention (<60% • ${allLowMembers.length})',
                                ),
                                const SizedBox(height: 8),
                                ...lowMembers.map(
                                  (mr) => ListTile(
                                    dense: true,
                                    contentPadding: EdgeInsets.zero,
                                    leading: _memberAvatar(mr.member),
                                    title: TranslatedText(
                                      mr.member.fullName,
                                      isPersonName: true,
                                      prefix: '#${mr.member.memberNumber} • ',
                                      style: const TextStyle(
                                          fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text(
                                      '${mr.present}/${mr.totalEvents} (${mr.percentage.toStringAsFixed(0)}%)',
                                      style: const TextStyle(
                                        color: AppColors.errorRed,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    onTap: () => context.push(
                                      '/members/${mr.member.id}',
                                      extra: mr.member,
                                    ),
                                    trailing: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        IconButton(
                                          icon: const Icon(
                                            Icons.call_outlined,
                                            size: 19,
                                            color: AppColors.royalEmerald,
                                          ),
                                          onPressed: () => ref
                                              .read(memberRepositoryProvider)
                                              .openDialer(
                                                  mr.member.mobileNumber),
                                        ),
                                        IconButton(
                                          icon: const Icon(
                                            Icons.chat_outlined,
                                            size: 19,
                                            color: AppColors.primaryMaroon,
                                          ),
                                          onPressed: () =>
                                              _openMemberChat(mr.member),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (allLowMembers.length > 5)
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      onPressed: () => setState(
                                        () => _showAllLow = !_showAllLow,
                                      ),
                                      child: Text(
                                        _showAllLow
                                            ? (isGu ? 'ઓછા જુઓ' : 'Show Less')
                                            : (isGu
                                                ? 'બધા ${allLowMembers.length} જુઓ'
                                                : 'View All (${allLowMembers.length})'),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        // Maroon Header + Event Attendance List
                        RoyalFiligreeCard(
                          padding: EdgeInsets.zero,
                          glowColor: AppColors.primaryMaroon,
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
                                child: Embossed3DText(
                                  l10n.eventWiseReport,
                                  fontSize: 15.5,
                                  isGold: true,
                                ),
                              ),
                              ...rows.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final r = entry.value;
                                return Column(
                                  children: [
                                    if (idx > 0) const Divider(height: 1),
                                    ListTile(
                                      title: TranslatedText(
                                        r.event.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      subtitle: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            r.event.status ==
                                                        EventStatus.cancelled &&
                                                    r.total == 0
                                                ? '${r.event.date} • ${isGu ? 'રદ થયેલ' : 'Cancelled'}'
                                                : r.total == 0
                                                    ? '${r.event.date} • ${isGu ? 'હાજરી હજી નોંધાયેલ નથી' : 'Attendance not recorded yet'}'
                                                    : '${r.event.date} • ${l10n.statusPresent}: ${r.present}/${r.total} • ${l10n.statusAbsent}: ${r.absent} • ${l10n.statusLeave}: ${r.leave}',
                                            style: const TextStyle(fontSize: 12),
                                          ),
                                          if (r.total > 0) ...[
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
                                                      ? AppColors.successGreen
                                                      : r.percentage >= 40
                                                          ? AppColors
                                                              .warningOrange
                                                          : AppColors.errorRed,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      trailing: r.event.status ==
                                                  EventStatus.cancelled &&
                                              r.total == 0
                                          ? StatusBadge(
                                              label:
                                                  isGu ? 'રદ' : 'Cancelled',
                                              color: AppColors.errorRed,
                                            )
                                          : r.total == 0
                                              ? StatusBadge(
                                                  label:
                                                      isGu ? 'બાકી' : 'Pending',
                                                  color:
                                                      AppColors.warningOrange,
                                                )
                                              : StatusBadge(
                                                  label:
                                                      '${r.percentage.toStringAsFixed(0)}%',
                                                  color: r.percentage >= 75
                                                      ? AppColors.successGreen
                                                      : r.percentage >= 40
                                                          ? AppColors
                                                              .warningOrange
                                                          : AppColors.errorRed,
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
                        const SizedBox(height: 14),
                        ElevatedButton.icon(
                          onPressed: () => context.push('/reports'),
                          icon: const Icon(Icons.picture_as_pdf_outlined),
                          label: Text(
                            isGu
                                ? 'પૂર્ણ રિપોર્ટ / PDF • Excel • CSV જુઓ'
                                : 'Open Full Reports (PDF • Excel • CSV)',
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
