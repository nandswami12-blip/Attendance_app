import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../events/data/event_repository.dart';
import '../../events/domain/event_model.dart';

class AttendanceHubScreen extends ConsumerWidget {
  const AttendanceHubScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final eventsAsync = ref.watch(eventsStreamProvider);

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: l10n.attendance,
            actions: [
              IconButton(
                icon: const Icon(Icons.analytics_outlined, color: Colors.white),
                tooltip: l10n.attendanceDashboard,
                onPressed: () => context.push('/attendance-dashboard'),
              ),
            ],
          ),
          Expanded(
            child: eventsAsync.when(
              data: (allEvents) {
                final activeEvents = allEvents
                    .where((e) => e.status != EventStatus.cancelled)
                    .toList();
                if (activeEvents.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.fact_check_outlined,
                    message: l10n.noEventsFound,
                    actionLabel: l10n.createEvent,
                    onAction: () => context.push('/events/add'),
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
                    await Future<void>.delayed(
                        const Duration(milliseconds: 500));
                  },
                  color: AppColors.primaryMaroon,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      if (pending.isNotEmpty) ...[
                        GoldOrnamentDivider(label: l10n.takeAttendance),
                        const SizedBox(height: 10),
                        ...pending.map(
                          (e) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      AppColors.primaryMaroon.withValues(
                                    alpha: 0.12,
                                  ),
                                  foregroundColor: AppColors.primaryMaroon,
                                  child: const Icon(Icons.fact_check_outlined),
                                ),
                                title: Text(
                                  e.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.bold),
                                ),
                                subtitle: Text('${e.date} • ${e.time}'),
                                trailing: StatusBadge(
                                  label: e.attendanceStatus ==
                                          EventAttendanceStatus.inProgress
                                      ? l10n.attendanceInProgress
                                      : l10n.attendanceNotStarted,
                                  color: e.attendanceStatus ==
                                          EventAttendanceStatus.inProgress
                                      ? AppColors.warningOrange
                                      : AppColors.secondarySaffron,
                                ),
                                onTap: () => context.push(
                                  '/events/${e.id}/attendance',
                                  extra: e,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                      ],
                      if (completed.isNotEmpty) ...[
                        GoldOrnamentDivider(label: l10n.attendanceCompleted),
                        const SizedBox(height: 10),
                        ...completed.map(
                          (e) => Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: Card(
                              child: ListTile(
                                leading: CircleAvatar(
                                  backgroundColor:
                                      AppColors.successGreen.withValues(
                                    alpha: 0.12,
                                  ),
                                  foregroundColor: AppColors.successGreen,
                                  child: const Icon(Icons.check_circle_outline),
                                ),
                                title: Text(
                                  e.name,
                                  style: const TextStyle(
                                      fontWeight: FontWeight.w600),
                                ),
                                subtitle: Text('${e.date} • ${e.venue}'),
                                trailing: IconButton(
                                  icon: const Icon(
                                    Icons.phone_missed_outlined,
                                    color: AppColors.errorRed,
                                  ),
                                  tooltip: l10n.absentMembers,
                                  onPressed: () => context.push(
                                    '/events/${e.id}/absent',
                                    extra: e,
                                  ),
                                ),
                                onTap: () => context.push(
                                  '/events/${e.id}/attendance',
                                  extra: e,
                                ),
                              ),
                            ),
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
