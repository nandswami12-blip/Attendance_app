import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';

enum _LogCategory { all, members, events, attendance, security, backup }

class ActivityLogScreen extends ConsumerStatefulWidget {
  const ActivityLogScreen({super.key});

  @override
  ConsumerState<ActivityLogScreen> createState() => _ActivityLogScreenState();
}

class _ActivityLogScreenState extends ConsumerState<ActivityLogScreen> {
  _LogCategory _category = _LogCategory.all;
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Color _actionColor(String action) {
    if (action.contains('fail') ||
        action.contains('cancel') ||
        action.contains('deactivat')) {
      return AppColors.errorRed;
    }
    if (action.contains('edit') || action.contains('update')) {
      return AppColors.warningOrange;
    }
    if (action.contains('backup') || action.contains('restore')) {
      return AppColors.accentGold;
    }
    return AppColors.successGreen;
  }

  IconData _actionIcon(String action) {
    if (action.contains('member')) return Icons.person_outline;
    if (action.contains('event')) return Icons.event_outlined;
    if (action.contains('attendance')) return Icons.fact_check_outlined;
    if (action.contains('backup') || action.contains('restore')) {
      return Icons.backup_outlined;
    }
    if (action.contains('login') || action.contains('password')) {
      return Icons.security_outlined;
    }
    return Icons.history_edu;
  }

  bool _matchesCategory(String action, String target) {
    switch (_category) {
      case _LogCategory.all:
        return true;
      case _LogCategory.members:
        return target == 'members' || action.contains('member');
      case _LogCategory.events:
        return target == 'events' || action.contains('event');
      case _LogCategory.attendance:
        return target == 'attendance' || action.contains('attendance');
      case _LogCategory.security:
        return target == 'security' ||
            action.contains('login') ||
            action.contains('password') ||
            action.contains('co_admin');
      case _LogCategory.backup:
        return action.contains('backup') || action.contains('restore');
    }
  }

  Widget _catPill(_LogCategory cat, String label) {
    final selected = _category == cat;
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        onTap: () => setState(() => _category = cat),
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.primaryMaroon
                : AppColors.cardBg(context),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected
                  ? AppColors.goldBright
                  : AppColors.cardBorder(context),
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: selected ? Colors.white : AppColors.textMain(context),
            ),
          ),
        ),
      ),
    );
  }

  void _showAuditDetails(Map<String, dynamic> data, String dateStr) {
    final action = data['action'] as String? ?? '';
    final role = data['actor_role'] as String? ?? '';
    final actorUid = data['actor_uid'] as String? ?? '';
    final target = data['target_collection'] as String? ?? '';
    final targetId = data['target_id'] as String? ?? '';
    final reason = data['reason'] as String?;
    final oldVal = data['old_value'];
    final newVal = data['new_value'];

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(action),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Time: $dateStr'),
              Text('Role: $role'),
              Text('Actor UID: $actorUid'),
              Text('Target: $target ($targetId)'),
              if (reason != null && reason.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  'Reason: $reason',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppColors.warningOrange,
                  ),
                ),
              ],
              if (oldVal != null) ...[
                const SizedBox(height: 8),
                const Text('Old Value:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                Text(const JsonEncoder.withIndent('  ').convert(oldVal),
                    style: const TextStyle(fontSize: 11.5)),
              ],
              if (newVal != null) ...[
                const SizedBox(height: 8),
                const Text('New Value:',
                    style: TextStyle(fontWeight: FontWeight.bold)),
                Text(const JsonEncoder.withIndent('  ').convert(newVal),
                    style: const TextStyle(fontSize: 11.5)),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';

    if (!SupabaseConfig.isConfigured) {
      return Scaffold(
        body: Column(
          children: [
            CurvedMaroonHeader(title: l10n.activityLog),
            Expanded(child: Center(child: Text(l10n.firebaseNotConfigured))),
          ],
        ),
      );
    }

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(title: l10n.activityLog),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: isGu
                    ? 'કાર્ય, ભૂમિકા કે કારણ દ્વારા શોધો...'
                    : 'Search action, role, or reason...',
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
                _catPill(_LogCategory.all, l10n.filterAll),
                _catPill(_LogCategory.members, l10n.members),
                _catPill(_LogCategory.events, l10n.events),
                _catPill(_LogCategory.attendance, l10n.attendance),
                _catPill(_LogCategory.security, isGu ? 'સુરક્ષા' : 'Security'),
                _catPill(_LogCategory.backup, isGu ? 'બેકઅપ' : 'Backup'),
              ],
            ),
          ),
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: resilientRealtimeStream(
                () => Supabase.instance.client
                    .from('activity_logs')
                    .stream(primaryKey: ['id'])
                    .order('timestamp', ascending: false)
                    .limit(150),
                restFallback: () async {
                  final rows = await SupabaseConfig.runWithAuthRetry(
                    () => Supabase.instance.client
                        .from('activity_logs')
                        .select()
                        .order('timestamp', ascending: false)
                        .limit(150),
                  );
                  return List<Map<String, dynamic>>.from(rows as List);
                },
              ),
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return EmptyStateView(
                    icon: Icons.error_outline,
                    message: 'Error: ${snapshot.error}',
                  );
                }
                final allRows = snapshot.data ?? [];
                final q = _searchQuery.toLowerCase();
                final rows = allRows.where((data) {
                  final action = (data['action'] as String? ?? '').toLowerCase();
                  final role =
                      (data['actor_role'] as String? ?? '').toLowerCase();
                  final target =
                      (data['target_collection'] as String? ?? '').toLowerCase();
                  final reason =
                      (data['reason'] as String? ?? '').toLowerCase();
                  if (!_matchesCategory(action, target)) return false;
                  if (q.isNotEmpty &&
                      !action.contains(q) &&
                      !role.contains(q) &&
                      !reason.contains(q)) {
                    return false;
                  }
                  return true;
                }).toList();

                if (rows.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.history_edu_outlined,
                    message: l10n.noActivityLogs,
                  );
                }

                return RefreshIndicator(
                  onRefresh: () async {
                    setState(() {});
                    await Future<void>.delayed(
                        const Duration(milliseconds: 400));
                  },
                  color: AppColors.primaryMaroon,
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (context, index) {
                      final data = rows[index];
                      final action = data['action'] as String? ?? '';
                      final role = data['actor_role'] as String? ?? '';
                      final target = data['target_collection'] as String? ?? '';
                      final reason = data['reason'] as String?;
                      final tsRaw = data['timestamp']?.toString();
                      final ts =
                          tsRaw != null ? DateTime.tryParse(tsRaw) : null;
                      final dateStr = ts != null
                          ? DateFormat('dd MMM yyyy • hh:mm a').format(ts.toLocal())
                          : '';
                      final color = _actionColor(action);

                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: color.withValues(alpha: 0.14),
                            foregroundColor: color,
                            child: Icon(_actionIcon(action), size: 20),
                          ),
                          title: Text(
                            action,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text(
                            '$role • $target • $dateStr${(reason != null && reason.isNotEmpty) ? '\nReason: $reason' : ''}',
                          ),
                          isThreeLine: reason != null && reason.isNotEmpty,
                          trailing: const Icon(Icons.chevron_right, size: 18),
                          onTap: () => _showAuditDetails(data, dateStr),
                        ),
                      );
                    },
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
