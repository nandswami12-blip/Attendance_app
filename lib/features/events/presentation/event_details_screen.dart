import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:share_plus/share_plus.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../attendance/data/attendance_repository.dart';
import '../../attendance/domain/attendance_model.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../communication/domain/communication_models.dart';
import '../data/event_repository.dart';
import '../domain/event_model.dart';

class EventDetailsScreen extends ConsumerWidget {
  final MandalEvent event;

  const EventDetailsScreen({super.key, required this.event});

  Future<void> _confirmCancel(
    BuildContext context,
    WidgetRef ref,
    AppLocalizations l10n,
    MandalEvent liveEvent,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.cancelEvent),
        content: Text(l10n.confirmCancelEvent),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorRed,
              minimumSize: const Size(100, 42),
            ),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await ref.read(eventRepositoryProvider).updateEvent(
            eventId: liveEvent.id,
            name: liveEvent.name,
            date: liveEvent.date,
            time: liveEvent.time,
            venue: liveEvent.venue,
            description: liveEvent.description,
            status: EventStatus.cancelled,
          );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final currentUser = ref.watch(currentAppUserProvider).valueOrNull;
    final events = ref.watch(eventsStreamProvider).valueOrNull ?? [];
    final liveEvent = events.firstWhere(
      (e) => e.id == event.id,
      orElse: () => event,
    );
    final attendanceAsync =
        ref.watch(eventAttendanceStreamProvider(liveEvent.id));

    final canEdit = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canEditEvent ?? false);
    final canCancel = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canCancelEvent ?? false);
    final canTakeAttendance = currentUser?.isMainAdmin == true ||
        (currentUser?.permissions?.canTakeAttendance ?? false);

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(
            title: liveEvent.name,
            actions: [
              IconButton(
                icon: const Icon(Icons.share_outlined, color: Colors.white),
                onPressed: () {
                  final text =
                      'NAND KISHOR MANDAL LOYADHAM\nEvent: ${liveEvent.name}\nDate: ${liveEvent.date} • ${liveEvent.time}\nVenue: ${liveEvent.venue}'
                      '${liveEvent.description.isNotEmpty ? '\n\n${liveEvent.description}' : ''}';
                  Share.share(text, subject: liveEvent.name);
                },
              ),
              if (canEdit && liveEvent.status != EventStatus.cancelled)
                IconButton(
                  icon: const Icon(Icons.edit_outlined, color: Colors.white),
                  onPressed: () => context.push(
                    '/events/${liveEvent.id}/edit',
                    extra: liveEvent,
                  ),
                ),
            ],
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
          // Hero Event Header Card
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [AppColors.primaryMaroon, AppColors.primaryDarkMaroon],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  liveEvent.name,
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    const Icon(Icons.calendar_today,
                        size: 15, color: AppColors.accentGold),
                    const SizedBox(width: 8),
                    Text(
                      '${liveEvent.date} • ${liveEvent.time}',
                      style: const TextStyle(color: Colors.white),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined,
                        size: 16, color: AppColors.accentGold),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        liveEvent.venue,
                        style: const TextStyle(color: Colors.white),
                      ),
                    ),
                  ],
                ),
                if (liveEvent.description.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    liveEvent.description,
                    style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.85),
                      fontSize: 13,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          attendanceAsync.when(
            data: (records) {
              final online = records
                  .where((r) =>
                      r.status == AttendanceStatus.present &&
                      r.attendanceType == AttendanceType.online)
                  .length;
              final offline = records
                  .where((r) =>
                      r.status == AttendanceStatus.present &&
                      r.attendanceType == AttendanceType.offline)
                  .length;
              final absent = records
                  .where((r) => r.status == AttendanceStatus.absent)
                  .length;
              final leave = records
                  .where((r) => r.status == AttendanceStatus.leave)
                  .length;
              final total = records.length;
              final pct = total == 0 ? 0.0 : ((online + offline) / total) * 100;

              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            l10n.attendanceSummaryTitle,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          Text(
                            '${pct.toStringAsFixed(1)}%',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryMaroon,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: total == 0 ? 0 : (online + offline) / total,
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          StatusBadge(
                            label: '${l10n.presentOnline}: $online',
                            color: AppColors.successGreen,
                          ),
                          StatusBadge(
                            label: '${l10n.presentOffline}: $offline',
                            color: AppColors.forestGreen,
                          ),
                          StatusBadge(
                            label: '${l10n.statusAbsent}: $absent',
                            color: AppColors.errorRed,
                          ),
                          StatusBadge(
                            label: '${l10n.statusLeave}: $leave',
                            color: AppColors.warningOrange,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
            loading: () => const LinearProgressIndicator(),
            error: (_, __) => const SizedBox.shrink(),
          ),
          const SizedBox(height: 16),

          if (canTakeAttendance && liveEvent.status != EventStatus.cancelled)
            ElevatedButton.icon(
              onPressed: () => context.push(
                '/events/${liveEvent.id}/attendance',
                extra: liveEvent,
              ),
              icon: const Icon(Icons.fact_check_outlined),
              label: Text(l10n.takeAttendance),
            ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => context.push(
              '/events/${liveEvent.id}/reminders',
              extra: {
                'event': liveEvent,
                'template': ReminderTemplateType.reminder,
              },
            ),
            icon: const Icon(Icons.notifications_active_outlined),
            label: Text(l10n.sendReminder),
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => context.push(
              '/events/${liveEvent.id}/absent',
              extra: liveEvent,
            ),
            icon: const Icon(Icons.phone_missed_outlined),
            label: Text(l10n.absentMembers),
          ),
          if (canCancel && liveEvent.status == EventStatus.planned) ...[
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => _confirmCancel(context, ref, l10n, liveEvent),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.errorRed,
                side: const BorderSide(color: AppColors.errorRed),
              ),
              icon: const Icon(Icons.cancel_outlined),
              label: Text(l10n.cancelEvent),
            ),
          ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
