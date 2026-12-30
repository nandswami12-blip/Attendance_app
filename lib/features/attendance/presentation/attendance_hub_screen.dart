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
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';
import '../../reports/data/report_service.dart';
import '../domain/attendance_model.dart';

class AttendanceHubScreen extends ConsumerStatefulWidget {
  const AttendanceHubScreen({super.key});

  @override
  ConsumerState<AttendanceHubScreen> createState() =>
      _AttendanceHubScreenState();
}

class _AttendanceHubScreenState extends ConsumerState<AttendanceHubScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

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

  Widget _buildEventLeading(
    MandalEvent e, {
    required bool isCompleted,
    required Color accent,
  }) {
    final banner = e.displayBannerUrl;
    if (banner != null) {
      return Container(
        padding: const EdgeInsets.all(1.8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: AppColors.goldBright, width: 1.2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: Image.network(
            banner,
            width: 44,
            height: 44,
            fit: BoxFit.cover,
            errorBuilder: (_, __, ___) => CircleAvatar(
              backgroundColor: accent.withValues(alpha: 0.14),
              foregroundColor: accent,
              child: Icon(
                isCompleted
                    ? Icons.check_circle_outline
                    : Icons.fact_check_outlined,
              ),
            ),
          ),
        ),
      );
    }
    return CircleAvatar(
      backgroundColor: accent.withValues(alpha: 0.14),
      foregroundColor: accent,
      child: Icon(
        isCompleted ? Icons.check_circle_outline : Icons.fact_check_outlined,
      ),
    );
  }

  Widget _buildStatsLine(
    List<AttendanceRecord> recs,
    AppLocalizations l10n,
    bool isGu, {
    bool isLoading = false,
  }) {
    if (recs.isEmpty && isLoading) {
      return Text(
        isGu ? 'હાજરી લોડ થઈ રહી છે...' : 'Loading attendance...',
        style: const TextStyle(
          fontSize: 11.5,
          color: AppColors.textSecondary,
        ),
      );
    }
    if (recs.isEmpty) {
      return Text(
        isGu ? 'હાજરી હજી નોંધાયેલ નથી' : 'No attendance recorded yet',
        style: const TextStyle(
          fontSize: 11.5,
          color: AppColors.textSecondary,
        ),
      );
    }
    final present =
        recs.where((r) => r.status == AttendanceStatus.present).length;
    final absent =
        recs.where((r) => r.status == AttendanceStatus.absent).length;
    final leave = recs.where((r) => r.status == AttendanceStatus.leave).length;
    final pct = ((present / recs.length) * 100).toStringAsFixed(0);
    return Text(
      '✓ $present ${l10n.statusPresent} • ✕ $absent ${l10n.statusAbsent}'
      '${leave > 0 ? ' • $leave ${l10n.statusLeave}' : ''} • $pct%',
      style: TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: present > 0 ? AppColors.successGreen : AppColors.primaryMaroon,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';
    final activeVibhag = ref.watch(activeVibhagProvider);
    final eventsAsync = ref.watch(eventsStreamProvider);
    final attendanceAsync =
        ref.watch(scopedAttendanceProvider(const AttendanceQueryScope()));
    final records = attendanceAsync.valueOrNull ?? const <AttendanceRecord>[];

    final recordsByEvent = <String, List<AttendanceRecord>>{};
    for (final r in records) {
      recordsByEvent.putIfAbsent(r.eventId, () => []).add(r);
    }

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
            CurvedMaroonHeader(
              title: l10n.attendance,
              actions: [
                IconButton(
                  icon:
                      const Icon(Icons.analytics_outlined, color: Colors.white),
                  tooltip: l10n.attendanceDashboard,
                  onPressed: () => context.push('/attendance-dashboard'),
                ),
              ],
            ),
            // Pinned Vibhag switcher + Search so switching works even when 0 events
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
              child: Column(
                children: [
                  const Center(child: VibhagSwitcherPill()),
                  const SizedBox(height: 8),
                  TextField(
                    controller: _searchCtrl,
                    onChanged: (v) => setState(() => _searchQuery = v.trim()),
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: isGu
                          ? 'કાર્યક્રમ અથવા સ્થળ શોધો...'
                          : 'Search event or venue...',
                      prefixIcon: const Icon(Icons.search, size: 20),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              icon: const Icon(Icons.clear, size: 18),
                              onPressed: () {
                                _searchCtrl.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: eventsAsync.when(
                data: (allEvents) {
                  final q = _searchQuery.toLowerCase();
                  final activeEvents = allEvents.where((e) {
                    if (e.status == EventStatus.cancelled ||
                        e.vibhag != activeVibhag) {
                      return false;
                    }
                    if (q.isEmpty) return true;
                    return e.name.toLowerCase().contains(q) ||
                        e.venue.toLowerCase().contains(q) ||
                        e.date.contains(q);
                  }).toList();

                  if (activeEvents.isEmpty) {
                    return ListView(
                      padding: const EdgeInsets.all(24),
                      children: [
                        EmptyStateView(
                          icon: Icons.fact_check_outlined,
                          message: l10n.noEventsFound,
                          actionLabel: l10n.createEvent,
                          onAction: () => context.push('/events/add'),
                        ),
                      ],
                    );
                  }

                  final pending = activeEvents
                      .where((e) =>
                          e.attendanceStatus != EventAttendanceStatus.completed)
                      .toList();
                  final completed = activeEvents
                      .where((e) =>
                          e.attendanceStatus == EventAttendanceStatus.completed)
                      .toList();

                  return RefreshIndicator(
                    onRefresh: () async {
                      ref.invalidate(eventsStreamProvider);
                      ref.invalidate(scopedAttendanceProvider);
                      await Future<void>.delayed(
                        const Duration(milliseconds: 500),
                      );
                    },
                    color: AppColors.primaryMaroon,
                    child: ListView(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                      children: [
                        if (attendanceAsync.hasError)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: RoyalFiligreeCard(
                              glowColor: AppColors.errorRed,
                              cornerLength: 10,
                              child: ListTile(
                                dense: true,
                                leading: const Icon(
                                  Icons.warning_amber_rounded,
                                  color: AppColors.errorRed,
                                ),
                                title: Text(
                                  isGu
                                      ? 'હાજરી આંકડા લોડ કરવામાં સમસ્યા આવી'
                                      : 'Could not load attendance stats',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                trailing: TextButton(
                                  onPressed: () =>
                                      ref.invalidate(scopedAttendanceProvider),
                                  child: Text(
                                    isGu ? 'ફરી પ્રયાસ કરો' : 'Retry',
                                  ),
                                ),
                              ),
                            ),
                          ),
                        if (pending.isNotEmpty) ...[
                          GoldOrnamentDivider(
                            label: '${l10n.takeAttendance} (${pending.length})',
                          ),
                          const SizedBox(height: 10),
                          ...pending.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final e = entry.value;
                            final evRecs = recordsByEvent[e.id] ?? const [];
                            final accent = e.attendanceStatus ==
                                    EventAttendanceStatus.inProgress
                                ? AppColors.warningOrange
                                : AppColors.secondarySaffron;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Animated3DEntrance(
                                index: idx,
                                child: RoyalFiligreeCard(
                                  glowColor: accent,
                                  cornerLength: 12,
                                  child: ListTile(
                                    leading: _buildEventLeading(
                                      e,
                                      isCompleted: false,
                                      accent: accent,
                                    ),
                                    title: TranslatedText(
                                      e.name,
                                      style: RoyalFonts.display(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primaryMaroon,
                                      ),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          '${e.date} • ${e.time}',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        const SizedBox(height: 2),
                                        _buildStatsLine(
                                          evRecs,
                                          l10n,
                                          isGu,
                                          isLoading: attendanceAsync.isLoading,
                                        ),
                                      ],
                                    ),
                                    trailing: StatusBadge(
                                      label: e.attendanceStatus ==
                                              EventAttendanceStatus.inProgress
                                          ? l10n.attendanceInProgress
                                          : l10n.attendanceNotStarted,
                                      color: accent,
                                    ),
                                    onTap: () => context.push(
                                      '/events/${e.id}/attendance',
                                      extra: e,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                          const SizedBox(height: 12),
                        ],
                        if (completed.isNotEmpty) ...[
                          GoldOrnamentDivider(
                            label:
                                '${l10n.attendanceCompleted} (${completed.length})',
                          ),
                          const SizedBox(height: 10),
                          ...completed.asMap().entries.map((entry) {
                            final idx = entry.key;
                            final e = entry.value;
                            final evRecs = recordsByEvent[e.id] ?? const [];
                            final absentCount = evRecs
                                .where(
                                    (r) => r.status == AttendanceStatus.absent)
                                .length;
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Animated3DEntrance(
                                index: idx,
                                child: RoyalFiligreeCard(
                                  glowColor: AppColors.royalEmerald,
                                  cornerLength: 12,
                                  child: ListTile(
                                    leading: _buildEventLeading(
                                      e,
                                      isCompleted: true,
                                      accent: AppColors.successGreen,
                                    ),
                                    title: TranslatedText(
                                      e.name,
                                      style: RoyalFonts.display(
                                        fontSize: 15.5,
                                        fontWeight: FontWeight.w700,
                                        color: AppColors.primaryMaroon,
                                      ),
                                    ),
                                    subtitle: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        TranslatedText(
                                          e.venue,
                                          prefix: '${e.date} • ',
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                        const SizedBox(height: 2),
                                        _buildStatsLine(
                                          evRecs,
                                          l10n,
                                          isGu,
                                          isLoading: attendanceAsync.isLoading,
                                        ),
                                      ],
                                    ),
                                    trailing: InkWell(
                                      borderRadius: BorderRadius.circular(14),
                                      onTap: () => context.push(
                                        '/events/${e.id}/absent',
                                        extra: e,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        decoration: BoxDecoration(
                                          color: AppColors.errorRed
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(14),
                                          border: Border.all(
                                            color: AppColors.errorRed
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                        child: Text(
                                          isGu
                                              ? 'ગેરહાજર${absentCount > 0 ? ' ($absentCount)' : ''}'
                                              : 'Absent${absentCount > 0 ? ' ($absentCount)' : ''}',
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.errorRed,
                                          ),
                                        ),
                                      ),
                                    ),
                                    onTap: () => context.push(
                                      '/events/${e.id}/attendance',
                                      extra: e,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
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
