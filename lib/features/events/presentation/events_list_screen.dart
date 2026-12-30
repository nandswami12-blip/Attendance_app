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
import '../data/event_repository.dart';
import '../domain/event_model.dart';

class EventsListScreen extends ConsumerStatefulWidget {
  const EventsListScreen({super.key});

  @override
  ConsumerState<EventsListScreen> createState() => _EventsListScreenState();
}

class _EventsListScreenState extends ConsumerState<EventsListScreen> {
  EventStatus? _statusFilter;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  static const List<String> _eventThumbnails = [
    'assets/images/banner_1.jpg',
    'assets/images/banner_2.jpg',
    'assets/images/splash_screen.jpg',
  ];

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _onRefresh() async {
    ref.invalidate(eventsStreamProvider);
    await Future<void>.delayed(const Duration(milliseconds: 500));
  }

  Color _statusColor(EventStatus status) {
    switch (status) {
      case EventStatus.planned:
        return AppColors.secondarySaffron;
      case EventStatus.completed:
        return AppColors.successGreen;
      case EventStatus.cancelled:
        return AppColors.errorRed;
    }
  }

  String _statusLabel(AppLocalizations l10n, EventStatus status) {
    switch (status) {
      case EventStatus.planned:
        return l10n.statusPlanned;
      case EventStatus.completed:
        return l10n.statusCompleted;
      case EventStatus.cancelled:
        return l10n.statusCancelled;
    }
  }

  String _attendanceBadge(AppLocalizations l10n, EventAttendanceStatus st) {
    switch (st) {
      case EventAttendanceStatus.completed:
        return l10n.attendanceCompleted;
      case EventAttendanceStatus.inProgress:
        return l10n.attendanceInProgress;
      case EventAttendanceStatus.notStarted:
        return l10n.attendanceNotStarted;
    }
  }

  Widget _pillTab({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          decoration: BoxDecoration(
            color: selected ? AppColors.primaryMaroon : AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(22),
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
    final eventsAsync = ref.watch(eventsStreamProvider);
    final currentUser = ref.watch(currentAppUserProvider).valueOrNull;
    final activeVibhag = ref.watch(activeVibhagProvider);
    final canCreate = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canCreateEvent ?? false);

    final allList = (eventsAsync.valueOrNull ?? [])
        .where((e) => e.vibhag == activeVibhag)
        .toList();
    final plannedCount =
        allList.where((e) => e.status == EventStatus.planned).length;
    final completedCount =
        allList.where((e) => e.status == EventStatus.completed).length;
    final cancelledCount =
        allList.where((e) => e.status == EventStatus.cancelled).length;

    return Scaffold(
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: () => context.push('/events/add'),
              backgroundColor: AppColors.primaryMaroon,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.add),
              label: Text(l10n.createEvent),
            )
          : null,
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(
            title: l10n.events,
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: Align(
              alignment: Alignment.centerLeft,
              child: VibhagSwitcherPill(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: '${l10n.eventNameLabel}, ${l10n.eventVenueLabel}...',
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
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                _pillTab(
                  label: '${l10n.filterAll} (${allList.length})',
                  selected: _statusFilter == null,
                  onTap: () => setState(() => _statusFilter = null),
                ),
                _pillTab(
                  label: '${l10n.statusPlanned} ($plannedCount)',
                  selected: _statusFilter == EventStatus.planned,
                  onTap: () =>
                      setState(() => _statusFilter = EventStatus.planned),
                ),
                _pillTab(
                  label: '${l10n.statusCompleted} ($completedCount)',
                  selected: _statusFilter == EventStatus.completed,
                  onTap: () =>
                      setState(() => _statusFilter = EventStatus.completed),
                ),
                _pillTab(
                  label: '${l10n.statusCancelled} ($cancelledCount)',
                  selected: _statusFilter == EventStatus.cancelled,
                  onTap: () =>
                      setState(() => _statusFilter = EventStatus.cancelled),
                ),
              ],
            ),
          ),
          Expanded(
            child: eventsAsync.when(
              data: (allEvents) {
                final events = allEvents.where((e) {
                  if (e.vibhag != activeVibhag) return false;
                  if (_statusFilter != null && e.status != _statusFilter) {
                    return false;
                  }
                  if (_searchQuery.isNotEmpty) {
                    final q = _searchQuery.toLowerCase();
                    return e.name.toLowerCase().contains(q) ||
                        e.venue.toLowerCase().contains(q) ||
                        e.date.toLowerCase().contains(q);
                  }
                  return true;
                }).toList();

                if (events.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.event_busy_outlined,
                    message: l10n.noEventsFound,
                  );
                }
                return RefreshIndicator(
                  onRefresh: _onRefresh,
                  color: AppColors.primaryMaroon,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 92),
                    itemCount: events.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      final e = events[index];
                      final statusColor = _statusColor(e.status);
                      final thumb =
                          _eventThumbnails[index % _eventThumbnails.length];

                      return Animated3DEntrance(
                        index: index,
                        child: RoyalFiligreeCard(
                          glowColor: statusColor,
                          cornerLength: 14,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () =>
                                context.push('/events/${e.id}', extra: e),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(2),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(13),
                                      border: Border.all(
                                        color: AppColors.goldBright,
                                        width: 1.4,
                                      ),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(11),
                                      child: e.displayBannerUrl != null
                                          ? Image.network(
                                              e.displayBannerUrl!,
                                              width: 104,
                                              height: 86,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  Image.asset(
                                                thumb,
                                                width: 104,
                                                height: 86,
                                                fit: BoxFit.cover,
                                              ),
                                            )
                                          : Image.asset(
                                              thumb,
                                              width: 104,
                                              height: 86,
                                              fit: BoxFit.cover,
                                            ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        TranslatedText(
                                          e.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: RoyalFonts.display(
                                            fontSize: 17,
                                            fontWeight: FontWeight.bold,
                                            color: AppColors.isDark(context)
                                                ? AppColors.goldLight
                                                : AppColors.primaryMaroon,
                                          ),
                                        ),
                                      const SizedBox(height: 5),
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.calendar_today_outlined,
                                            size: 13,
                                            color: AppColors.isDark(context)
                                                ? AppColors.goldLight
                                                : AppColors.primaryMaroon,
                                          ),
                                          const SizedBox(width: 5),
                                          Expanded(
                                            child: Text(
                                              '${e.date} • ${e.time}',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 12,
                                                color:
                                                    AppColors.textMuted(context),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 3),
                                      TranslatedText(
                                        e.venue,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 12,
                                          color: AppColors.textMuted(context),
                                        ),
                                      ),
                                      const SizedBox(height: 6),
                                      Wrap(
                                        spacing: 6,
                                        runSpacing: 4,
                                        children: [
                                          StatusBadge(
                                            label: _statusLabel(l10n, e.status),
                                            color: statusColor,
                                          ),
                                          if (e.status != EventStatus.cancelled)
                                            StatusBadge(
                                              label:
                                                  '${l10n.attendance}: ${_attendanceBadge(l10n, e.attendanceStatus)}',
                                              color: e.attendanceStatus ==
                                                      EventAttendanceStatus
                                                          .completed
                                                  ? AppColors.royalEmerald
                                                  : AppColors.primaryMaroon,
                                            ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                                const Icon(
                                  Icons.chevron_right,
                                  color: AppColors.textSecondary,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                      );
                    },
                  ),
                );
              },
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => EmptyStateView(
                icon: Icons.error_outline,
                message: 'Error: $e',
                actionLabel:
                    l10n.localeName == 'gu' ? 'ફરી પ્રયાસ કરો' : 'Retry',
                onAction: () => ref.invalidate(eventsStreamProvider),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}
