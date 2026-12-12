import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/app_user.dart';
import '../../../core/widgets/app_ui.dart';
import '../../auth/presentation/auth_controller.dart';

class CoAdminManagementScreen extends ConsumerStatefulWidget {
  const CoAdminManagementScreen({super.key});

  @override
  ConsumerState<CoAdminManagementScreen> createState() =>
      _CoAdminManagementScreenState();
}

class _CoAdminManagementScreenState
    extends ConsumerState<CoAdminManagementScreen> {
  final _searchCtrl = TextEditingController();
  String _searchQuery = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showCreateCoAdminDialog(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setDialogState) {
            return AlertDialog(
              title: Text(l10n.addCoAdmin),
              content: SingleChildScrollView(
                child: Form(
                  key: formKey,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      TextFormField(
                        controller: nameCtrl,
                        decoration: InputDecoration(labelText: l10n.fullName),
                        validator: (v) => (v == null || v.trim().isEmpty)
                            ? l10n.fieldRequired
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: mobileCtrl,
                        keyboardType: TextInputType.phone,
                        decoration:
                            InputDecoration(labelText: l10n.mobileNumber),
                        validator: (v) => (v == null || v.trim().length < 10)
                            ? l10n.invalidIdentifier
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(labelText: l10n.emailLabel),
                        validator: (v) => (v == null || !v.contains('@'))
                            ? l10n.invalidEmail
                            : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: passwordCtrl,
                        obscureText: true,
                        decoration:
                            InputDecoration(labelText: l10n.passwordLabel),
                        validator: (v) => (v == null || v.length < 6)
                            ? l10n.fieldRequired
                            : null,
                      ),
                    ],
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed:
                      submitting ? null : () => Navigator.of(ctx).pop(),
                  child: Text(l10n.cancel),
                ),
                ElevatedButton(
                  onPressed: submitting
                      ? null
                      : () async {
                          if (!formKey.currentState!.validate()) return;
                          setDialogState(() => submitting = true);
                          try {
                            await Supabase.instance.client.functions.invoke(
                              'admin-users',
                              body: {
                                'action': 'createCoAdminUser',
                                'name': nameCtrl.text.trim(),
                                'mobileNumber': mobileCtrl.text.trim(),
                                'email': emailCtrl.text.trim(),
                                'password': passwordCtrl.text,
                              },
                            );
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(l10n.coAdminCreated)),
                              );
                            }
                          } catch (e) {
                            setDialogState(() => submitting = false);
                            if (ctx.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(e.toString())),
                              );
                            }
                          }
                        },
                  style: ElevatedButton.styleFrom(
                    minimumSize: const Size(120, 44),
                  ),
                  child: submitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : Text(l10n.createCoAdmin),
                ),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _showPermissionsSheet(
    BuildContext context,
    AppLocalizations l10n,
    String uid,
    String name,
    String email,
    bool isActive,
  ) async {
    final permRow = await Supabase.instance.client
        .from('roles_permissions')
        .select()
        .eq('user_id', uid)
        .maybeSingle();
    var perms = CoAdminPermissions.fromMap(permRow);
    var activeStatus = isActive;
    if (!context.mounted) return;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      '$name — ${l10n.permissions}',
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      l10n.pastAttendanceAdminOnly,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.warningOrange,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 10),
                    // 1-Tap Permission Presets
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => setSheetState(() {
                              perms = const CoAdminPermissions(
                                canAddMember: false,
                                canEditMember: false,
                                canToggleMemberStatus: false,
                                canCreateEvent: false,
                                canEditEvent: false,
                                canCancelEvent: false,
                                canTakeAttendance: true,
                                canViewReports: false,
                                canPrepareReminders: false,
                              );
                            }),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 38),
                            ),
                            child: const Text('Attendance Only',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => setSheetState(() {
                              perms = const CoAdminPermissions(
                                canAddMember: true,
                                canEditMember: true,
                                canToggleMemberStatus: true,
                                canCreateEvent: true,
                                canEditEvent: true,
                                canCancelEvent: true,
                                canTakeAttendance: true,
                                canViewReports: true,
                                canPrepareReminders: true,
                              );
                            }),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size(0, 38),
                            ),
                            child: const Text('Full Co-Admin',
                                style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                    const Divider(),
                    SwitchListTile(
                      title: Text(l10n.permAddMember),
                      value: perms.canAddMember,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canAddMember: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permEditMember),
                      value: perms.canEditMember,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canEditMember: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permToggleMemberStatus),
                      value: perms.canToggleMemberStatus,
                      onChanged: (v) => setSheetState(() =>
                          perms = perms.copyWith(canToggleMemberStatus: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permCreateEvent),
                      value: perms.canCreateEvent,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canCreateEvent: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permEditEvent),
                      value: perms.canEditEvent,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canEditEvent: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permCancelEvent),
                      value: perms.canCancelEvent,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canCancelEvent: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permTakeAttendance),
                      value: perms.canTakeAttendance,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canTakeAttendance: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permViewReports),
                      value: perms.canViewReports,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canViewReports: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permPrepareReminders),
                      value: perms.canPrepareReminders,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canPrepareReminders: v)),
                    ),
                    const Divider(),
                    SwitchListTile(
                      title: Text(
                        activeStatus
                            ? l10n.statusActive
                            : l10n.statusInactive,
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          color: activeStatus
                              ? AppColors.successGreen
                              : AppColors.errorRed,
                        ),
                      ),
                      value: activeStatus,
                      onChanged: (val) async {
                        await Supabase.instance.client.functions.invoke(
                          'admin-users',
                          body: {
                            'action': 'toggleCoAdminStatus',
                            'coAdminUid': uid,
                            'status': val ? 'active' : 'inactive',
                          },
                        );
                        setSheetState(() => activeStatus = val);
                      },
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: () async {
                        await Supabase.instance.client.functions.invoke(
                          'admin-users',
                          body: {
                            'action': 'updateCoAdminPermissions',
                            'coAdminUid': uid,
                            'permissions': perms.toMap(),
                          },
                        );
                        if (ctx.mounted) {
                          Navigator.of(ctx).pop();
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text(l10n.permissionsUpdated)),
                          );
                        }
                      },
                      child: Text(l10n.save),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        if (email.isNotEmpty) {
                          await ref
                              .read(authRepositoryProvider)
                              .sendPasswordResetEmail(email);
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(content: Text(l10n.resetEmailSent)),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.lock_reset),
                      label: Text(l10n.sendPasswordReset),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    if (!SupabaseConfig.isConfigured) {
      return Scaffold(
        body: Column(
          children: [
            CurvedMaroonHeader(title: l10n.coAdminManagement),
            Expanded(
              child: Center(child: Text(l10n.firebaseNotConfigured)),
            ),
          ],
        ),
      );
    }

    return Scaffold(
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _showCreateCoAdminDialog(context, l10n),
        backgroundColor: AppColors.primaryMaroon,
        foregroundColor: Colors.white,
        icon: const Icon(Icons.person_add),
        label: Text(l10n.addCoAdmin),
      ),
      body: Column(
        children: [
          CurvedMaroonHeader(title: l10n.coAdminManagement),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 6),
            child: TextField(
              controller: _searchCtrl,
              onChanged: (v) => setState(() => _searchQuery = v.trim()),
              decoration: InputDecoration(
                hintText: '${l10n.fullName}, ${l10n.mobileNumber}...',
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
          Expanded(
            child: StreamBuilder<List<Map<String, dynamic>>>(
              stream: Supabase.instance.client
                  .from('users')
                  .stream(primaryKey: ['id']).eq('role', 'co_admin'),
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
                final rows = q.isEmpty
                    ? allRows
                    : allRows.where((r) {
                        final name = (r['name'] as String? ?? '').toLowerCase();
                        final mob = (r['mobile_number'] as String? ?? '');
                        return name.contains(q) || mob.contains(q);
                      }).toList();

                if (rows.isEmpty) {
                  return EmptyStateView(
                    icon: Icons.admin_panel_settings_outlined,
                    message: l10n.noCoAdminsFound,
                    actionLabel: l10n.addCoAdmin,
                    onAction: () => _showCreateCoAdminDialog(context, l10n),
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
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 92),
                    itemCount: rows.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final data = rows[index];
                      final uid = data['id'] as String? ?? '';
                      final name = data['name'] as String? ?? '';
                      final email = data['email'] as String? ?? '';
                      final mobile = data['mobile_number'] as String? ?? '';
                      final status = data['status'] as String? ?? 'active';
                      final isActive = status == 'active';

                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: isActive
                                ? AppColors.primaryMaroon
                                : AppColors.textSecondary,
                            foregroundColor: Colors.white,
                            child:
                                const Icon(Icons.admin_panel_settings_outlined),
                          ),
                          title: Text(
                            name,
                            style: const TextStyle(fontWeight: FontWeight.w600),
                          ),
                          subtitle: Text('$mobile • $email'),
                          trailing: StatusBadge(
                            label: isActive
                                ? l10n.statusActive
                                : l10n.statusInactive,
                            color: isActive
                                ? AppColors.successGreen
                                : AppColors.errorRed,
                          ),
                          onTap: () => _showPermissionsSheet(
                            context,
                            l10n,
                            uid,
                            name,
                            email,
                            isActive,
                          ),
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
