import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../data/google_drive_backup_service.dart';

class BackupRestoreScreen extends ConsumerStatefulWidget {
  const BackupRestoreScreen({super.key});

  @override
  ConsumerState<BackupRestoreScreen> createState() =>
      _BackupRestoreScreenState();
}

class _BackupRestoreScreenState extends ConsumerState<BackupRestoreScreen> {
  String? _connectedEmail;
  List<DriveBackupFile> _backups = [];
  bool _isBusy = false;

  @override
  void initState() {
    super.initState();
    _initDrive();
  }

  Future<void> _initDrive() async {
    try {
      final service = ref.read(googleDriveBackupServiceProvider);
      final acc = await service.signInSilently();
      if (acc != null && mounted) {
        setState(() => _connectedEmail = acc.email);
        await _refreshBackups();
      }
    } catch (_) {
      // Ignore silent sign-in failure on web/unconfigured OAuth
    }
  }

  Future<void> _signInDrive(AppLocalizations l10n) async {
    setState(() => _isBusy = true);
    try {
      final acc = await ref.read(googleDriveBackupServiceProvider).signIn();
      if (acc != null && mounted) {
        setState(() => _connectedEmail = acc.email);
        await _refreshBackups();
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${l10n.backupFailed} ($e)')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _signOutDrive() async {
    await ref.read(googleDriveBackupServiceProvider).signOut();
    if (mounted) {
      setState(() {
        _connectedEmail = null;
        _backups = [];
      });
    }
  }

  Future<void> _refreshBackups() async {
    final list =
        await ref.read(googleDriveBackupServiceProvider).listBackups();
    if (mounted) setState(() => _backups = list);
  }

  Future<void> _createBackup(AppLocalizations l10n) async {
    setState(() => _isBusy = true);
    try {
      await ref.read(googleDriveBackupServiceProvider).createManualBackup();
      await _refreshBackups();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.backupSuccess)),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.backupFailed)),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _shareLocalBackup(AppLocalizations l10n) async {
    setState(() => _isBusy = true);
    try {
      await ref.read(googleDriveBackupServiceProvider).shareLocalJsonBackup();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.backupSuccess)),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${l10n.backupFailed}: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _confirmRestore(
    DriveBackupFile file,
    AppLocalizations l10n,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.restoreWarningTitle),
        content: Text(l10n.restoreWarningMessage),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.errorRed,
              minimumSize: const Size(110, 42),
            ),
            child: Text(l10n.confirm),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _isBusy = true);
    try {
      await ref.read(googleDriveBackupServiceProvider).restoreBackup(file);
      await _refreshBackups();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(l10n.restoreSuccess)),
        );
      }
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      body: Column(
        children: [
          CurvedMaroonHeader(title: l10n.backupRestore),
          if (_isBusy)
            const LinearProgressIndicator(
              color: AppColors.accentGold,
              minHeight: 3,
            ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                if (_connectedEmail != null) await _refreshBackups();
                setState(() {});
              },
              color: AppColors.primaryMaroon,
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  if (SupabaseConfig.isConfigured)
                    StreamBuilder<List<Map<String, dynamic>>>(
                      stream: resilientRealtimeStream(
                        () => Supabase.instance.client
                            .from('backup_logs')
                            .stream(primaryKey: ['id'])
                            .order('timestamp', ascending: false)
                            .limit(10),
                        restFallback: () async {
                          final rows = await SupabaseConfig.runWithAuthRetry(
                            () => Supabase.instance.client
                                .from('backup_logs')
                                .select()
                                .order('timestamp', ascending: false)
                                .limit(10),
                          );
                          return List<Map<String, dynamic>>.from(rows as List);
                        },
                      ),
                      builder: (context, snapshot) {
                        final rows = snapshot.data ?? [];
                        final lastBackup = rows.firstOrNull;
                        final counts = lastBackup?['record_counts']
                            as Map<String, dynamic>?;
                        final tsRaw = lastBackup?['timestamp']?.toString();
                        final ts =
                            tsRaw != null ? DateTime.tryParse(tsRaw) : null;
                        final dateStr = ts != null
                            ? DateFormat('dd MMM yyyy • hh:mm a')
                                .format(ts.toLocal())
                            : (l10n.localeName == 'gu' ? 'ક્યારેય નહીં' : 'Never');

                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // Last Backup Status Card
                            Card(
                              child: Padding(
                                padding: const EdgeInsets.all(14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    GoldOrnamentDivider(
                                      label: l10n.localeName == 'gu'
                                          ? 'છેલ્લા બેકઅપની સ્થિતિ'
                                          : 'Last Backup Status',
                                    ),
                                    const SizedBox(height: 10),
                                    Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: [
                                        Text(
                                          dateStr,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.bold,
                                            fontSize: 15,
                                          ),
                                        ),
                                        StatusBadge(
                                          label: lastBackup?['status']
                                                  ?.toString() ??
                                              (l10n.localeName == 'gu'
                                                  ? 'બાકી'
                                                  : 'Pending'),
                                          color: lastBackup != null
                                              ? AppColors.successGreen
                                              : AppColors.textSecondary,
                                        ),
                                      ],
                                    ),
                                    if (counts != null) ...[
                                      const SizedBox(height: 6),
                                      Text(
                                        '${l10n.members}: ${counts['members'] ?? 0} • ${l10n.events}: ${counts['events'] ?? 0} • ${l10n.attendance}: ${counts['attendance'] ?? 0}',
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                        );
                      },
                    ),

                  Card(
                    color: AppColors.cardBg(context),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        l10n.backupScopeNote,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: AppColors.textMuted(context),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),

                  // Local JSON Backup Fallback Button
                  OutlinedButton.icon(
                    onPressed: _isBusy ? null : () => _shareLocalBackup(l10n),
                    icon: const Icon(Icons.download_outlined),
                    label: Text(
                      l10n.localeName == 'gu'
                          ? 'લોકલ JSON બેકઅપ શેર / સેવ કરો'
                          : 'Share / Save Local JSON Backup',
                    ),
                  ),
                  const SizedBox(height: 14),

                  // Google Drive Account Card
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.add_to_drive,
                          color: AppColors.forestGreen),
                      title: Text(l10n.googleDriveAccount),
                      subtitle: Text(_connectedEmail ?? l10n.connectGoogleDrive),
                      trailing: _connectedEmail == null
                          ? ElevatedButton(
                              onPressed:
                                  _isBusy ? null : () => _signInDrive(l10n),
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(90, 40),
                              ),
                              child: Text(l10n.signIn),
                            )
                          : TextButton(
                              onPressed: _isBusy ? null : _signOutDrive,
                              child: Text(l10n.disconnectGoogleDrive),
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),

                  if (_connectedEmail != null) ...[
                    ElevatedButton.icon(
                      onPressed: _isBusy ? null : () => _createBackup(l10n),
                      icon: const Icon(Icons.backup_outlined),
                      label: Text(l10n.createBackupNow),
                    ),
                    const SizedBox(height: 20),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          l10n.availableBackups,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh),
                          onPressed: _isBusy ? null : _refreshBackups,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_backups.isEmpty)
                      EmptyStateView(
                        icon: Icons.cloud_off_outlined,
                        message: l10n.noBackupsFound,
                      )
                    else
                      ..._backups.map((b) {
                        final timeStr = b.createdTime != null
                            ? DateFormat('dd MMM yyyy • hh:mm a')
                                .format(b.createdTime!.toLocal())
                            : '';
                        return Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Card(
                            child: ListTile(
                              title: Text(b.name,
                                  style: const TextStyle(fontSize: 13)),
                              subtitle: Text(timeStr),
                              trailing: TextButton(
                                onPressed: _isBusy
                                    ? null
                                    : () => _confirmRestore(b, l10n),
                                child: Text(l10n.restoreBackup),
                              ),
                            ),
                          ),
                        );
                      }),
                  ],

                  if (SupabaseConfig.isConfigured)
                    StreamBuilder<List<Map<String, dynamic>>>(
                      stream: resilientRealtimeStream(
                        () => Supabase.instance.client
                            .from('backup_logs')
                            .stream(primaryKey: ['id'])
                            .order('timestamp', ascending: false)
                            .limit(10),
                        restFallback: () async {
                          final rows = await SupabaseConfig.runWithAuthRetry(
                            () => Supabase.instance.client
                                .from('backup_logs')
                                .select()
                                .order('timestamp', ascending: false)
                                .limit(10),
                          );
                          return List<Map<String, dynamic>>.from(rows as List);
                        },
                      ),
                      builder: (context, snapshot) {
                        final rows = snapshot.data ?? [];
                        if (rows.isEmpty) return const SizedBox.shrink();
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Divider(height: 28),
                            ...rows.map((data) {
                              final tsRaw = data['timestamp']?.toString();
                              final ts = tsRaw != null
                                  ? DateTime.tryParse(tsRaw)
                                  : null;
                              final dateStr = ts != null
                                  ? DateFormat('dd MMM yyyy • hh:mm a')
                                      .format(ts.toLocal())
                                  : '';
                              return ListTile(
                                dense: true,
                                leading: Icon(
                                  data['type'] == 'restore'
                                      ? Icons.restore
                                      : Icons.cloud_done_outlined,
                                  color: AppColors.primaryMaroon,
                                ),
                                title:
                                    Text('${data['type']} • ${data['status']}'),
                                subtitle: Text(
                                    '$dateStr • ${data['file_name'] ?? ''}'),
                              );
                            }),
                          ],
                        );
                      },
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
