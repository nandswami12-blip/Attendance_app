import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/config/supabase_config.dart';
import '../../../../core/constants/app_colors.dart';
import '../../../../core/l10n/data_translator.dart';
import '../../../../core/utils/app_error_formatter.dart';
import '../../../../core/widgets/app_ui.dart';
import '../../../attendance/domain/attendance_model.dart';
import '../../../events/domain/event_model.dart';
import '../../../members/domain/member_model.dart';

/// Shows the Annual Top-10 Regular Members Leaderboard (accessible to both
/// Admins/Co-Admins and Members via `get_vibhag_top_attendance_leaderboard`).
Future<void> showTopLeaderboardSheet(
  BuildContext context, {
  String? vibhag,
  required bool isGu,
}) async {
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.backgroundWarm,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) => _LeaderboardSheetContent(vibhag: vibhag, isGu: isGu),
  );
}

class _LeaderboardSheetContent extends StatefulWidget {
  final String? vibhag;
  final bool isGu;

  const _LeaderboardSheetContent({required this.vibhag, required this.isGu});

  @override
  State<_LeaderboardSheetContent> createState() =>
      _LeaderboardSheetContentState();
}

class _LeaderboardSheetContentState extends State<_LeaderboardSheetContent> {
  late Future<List<Map<String, dynamic>>> _future = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await SupabaseConfig.runWithAuthRetry(
      () => Supabase.instance.client.rpc(
        'get_vibhag_top_attendance_leaderboard',
        params: {
          'p_vibhag': widget.vibhag,
          'p_limit': 10,
        },
      ),
    );
    return (rows as List<dynamic>? ?? const [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
  }

  String _medal(int rank) {
    if (rank == 1) return '🥇';
    if (rank == 2) return '🥈';
    if (rank == 3) return '🥉';
    return '#$rank';
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      initialChildSize: 0.76,
      minChildSize: 0.45,
      maxChildSize: 0.92,
      expand: false,
      builder: (ctx, scrollCtrl) => Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 44,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.goldBorder,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              children: [
                Text(
                  widget.isGu
                      ? '🏆 વાર્ષિક શ્રેષ્ઠ નિયમિત સભ્યો (Top 10)'
                      : '🏆 Annual Top 10 Regular Members',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryMaroon,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  widget.isGu
                      ? 'ટૉપ-5 સભ્યો સભામાં સન્માન માટે ખાસ હાઇલાઇટ કરેલા છે'
                      : 'Top 5 members are specially highlighted for Sabha recognition',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _future,
              builder: (ctx, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snap.hasError) {
                  return EmptyStateView(
                    icon: Icons.error_outline,
                    message: AppErrorFormatter.format(
                      snap.error!,
                      isGu: widget.isGu,
                    ),
                    actionLabel: widget.isGu ? 'ફરી પ્રયાસ કરો' : 'Retry',
                    onAction: () => setState(() => _future = _load()),
                  );
                }
                final items = snap.data ?? const [];
                if (items.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.emoji_events_outlined,
                    message: widget.isGu
                        ? 'આ વર્ષની હાજરી હજુ નોંધાઈ નથી'
                        : 'No attendance recorded this year yet',
                  );
                }
                return ListView.separated(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (ctx, i) {
                    final r = items[i];
                    final rank = i + 1;
                    final isTop5 = rank <= 5;
                    final name = r['full_name']?.toString() ?? '';
                    final numVal = r['member_number'] ?? '';
                    final present = r['present_count'] ?? 0;
                    final total = r['total_events'] ?? 0;
                    final pct = (r['percentage'] as num?)?.toDouble() ?? 0;
                    final photo =
                        Member.normalizePhotoUrl(r['photo_url']?.toString());

                    return Card(
                      color: isTop5
                          ? const Color(0xFFFFF5DD)
                          : AppColors.surfaceWhite,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                        side: BorderSide(
                          color: isTop5
                              ? AppColors.goldBright
                              : AppColors.goldBorder,
                          width: isTop5 ? 1.5 : 1,
                        ),
                      ),
                      child: ListTile(
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            SizedBox(
                              width: 30,
                              child: Text(
                                _medal(rank),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: rank <= 3 ? 20 : 14,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryMaroon,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            CircleAvatar(
                              radius: 19,
                              backgroundColor: AppColors.primaryMaroon,
                              child: photo != null
                                  ? ClipOval(
                                      child: Image.network(
                                        photo,
                                        width: 38,
                                        height: 38,
                                        fit: BoxFit.cover,
                                        alignment: const Alignment(0, -0.75),
                                        errorBuilder: (_, __, ___) => Text(
                                          '$numVal',
                                          style: const TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ),
                                    )
                                  : Text(
                                      '$numVal',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ],
                        ),
                        title: TranslatedText(
                          name,
                          isPersonName: true,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        subtitle: Text(
                          widget.isGu
                              ? '#$numVal • હાજર: $present / $total સભા'
                              : '#$numVal • Present: $present / $total events',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isTop5
                                ? AppColors.successGreen
                                : AppColors.primaryMaroon,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            '${pct.toStringAsFixed(0)}%',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 12.5,
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// Identifies active members who were absent in their last 3+ consecutive
/// recorded events so Admin/Co-Admin can follow up immediately.
class ConsecutiveAbsentFollowUpCard extends StatelessWidget {
  final List<MandalEvent> events;
  final List<AttendanceRecord> records;
  final List<Member> activeMembers;
  final void Function(Member member) onChatTap;

  const ConsecutiveAbsentFollowUpCard({
    super.key,
    required this.events,
    required this.records,
    required this.activeMembers,
    required this.onChatTap,
  });

  @override
  Widget build(BuildContext context) {
    final isGu = Localizations.localeOf(context).languageCode == 'gu';

    // Sort held events newest-first
    final heldEvents = events
        .where((e) => e.status != EventStatus.cancelled)
        .toList()
      ..sort((a, b) => b.date.compareTo(a.date));

    // Map eventId -> {memberId -> status}
    final byEvent = <String, Map<String, AttendanceStatus>>{};
    for (final r in records) {
      byEvent.putIfAbsent(r.eventId, () => {})[r.memberId] = r.status;
    }

    final recordedEvents =
        heldEvents.where((e) => byEvent.containsKey(e.id)).toList();
    if (recordedEvents.length < 3) return const SizedBox.shrink();

    final flagged = <({Member member, int streak})>[];
    for (final m in activeMembers) {
      if (!m.isActive) continue;
      var streak = 0;
      for (final ev in recordedEvents) {
        final st = byEvent[ev.id]?[m.id];
        if (st == null) continue;
        if (st == AttendanceStatus.absent) {
          streak++;
        } else {
          break;
        }
      }
      if (streak >= 3) {
        flagged.add((member: m, streak: streak));
      }
    }

    if (flagged.isEmpty) return const SizedBox.shrink();
    flagged.sort((a, b) => b.streak.compareTo(a.streak));

    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: RoyalFiligreeCard(
        glowColor: AppColors.errorRed,
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.errorRed,
                  size: 22,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    isGu
                        ? 'ફોલો-અપ જરૂરી: સતત 3+ સભામાં ગેરહાજર (${flagged.length})'
                        : 'Follow-Up Needed: 3+ Consecutive Absences (${flagged.length})',
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13.5,
                      color: AppColors.errorRed,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ...flagged.take(10).map((item) {
              final m = item.member;
              return ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(
                  radius: 17,
                  backgroundColor: AppColors.errorRed.withValues(alpha: 0.14),
                  child: Text(
                    '${item.streak}x',
                    style: const TextStyle(
                      color: AppColors.errorRed,
                      fontWeight: FontWeight.bold,
                      fontSize: 11.5,
                    ),
                  ),
                ),
                title: TranslatedText(
                  m.fullName,
                  isPersonName: true,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  isGu
                      ? 'સતત ${item.streak} સભા ગેરહાજર • ${m.mobileNumber}'
                      : '${item.streak} consecutive absences • ${m.mobileNumber}',
                  style: const TextStyle(fontSize: 11.5),
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.chat_bubble_outline,
                        color: AppColors.primaryMaroon,
                        size: 19,
                      ),
                      onPressed: () => onChatTap(m),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.call,
                        color: AppColors.successGreen,
                        size: 19,
                      ),
                      onPressed: () => launchUrl(
                        Uri.parse('tel:${m.mobileNumber}'),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ],
        ),
      ),
    );
  }
}
