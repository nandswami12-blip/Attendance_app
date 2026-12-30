import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/l10n/data_translator.dart';
import '../../../core/models/app_user.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/vibhag_switcher_pill.dart';
import '../../auth/presentation/auth_controller.dart';
import '../../members/data/member_repository.dart';
import '../../members/domain/member_model.dart';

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
  late final Stream<List<Map<String, dynamic>>> _coAdminsStream =
      resilientRealtimeStream(
    () => Supabase.instance.client
        .from('users')
        .stream(primaryKey: ['id']).eq('role', 'co_admin'),
    restFallback: () async {
      final res = await SupabaseConfig.runWithAuthRetry(
        () => Supabase.instance.client
            .from('users')
            .select()
            .eq('role', 'co_admin'),
      );
      return List<Map<String, dynamic>>.from(res as List);
    },
  );

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showPickMemberSheet(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final activeVibhag = ref.read(activeVibhagProvider);
    final members = (ref.read(membersStreamProvider).valueOrNull ?? [])
        .where((m) => m.isActive && m.vibhag == activeVibhag)
        .toList();
    String query = '';

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.backgroundWarm,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = members.where((m) {
              if (query.isEmpty) return true;
              final q = query.toLowerCase();
              return m.fullName.toLowerCase().contains(q) ||
                  m.mobileNumber.contains(q) ||
                  '${m.memberNumber}'.contains(q);
            }).toList();

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.72,
              maxChildSize: 0.9,
              builder: (_, scrollCtrl) => Column(
                children: [
                  const SizedBox(height: 10),
                  Container(
                    width: 44,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.goldBorder,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                    child: Text(
                      isGu
                          ? 'વિભાગ $activeVibhag ના સભ્યમાંથી સહ-એડમિન બનાવો'
                          : 'Promote Vibhag $activeVibhag Member to Co-Admin',
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryMaroon,
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: TextField(
                      onChanged: (v) => setSheetState(() => query = v.trim()),
                      decoration: InputDecoration(
                        hintText: isGu
                            ? 'નામ, નંબર અથવા મોબાઈલ શોધો...'
                            : 'Search name, number or mobile...',
                        prefixIcon: const Icon(Icons.search),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Text(
                              isGu ? 'કોઈ સભ્ય મળ્યા નથી.' : 'No members found.',
                            ),
                          )
                        : ListView.separated(
                            controller: scrollCtrl,
                            padding: const EdgeInsets.fromLTRB(16, 6, 16, 20),
                            itemCount: filtered.length,
                            separatorBuilder: (_, __) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) {
                              final m = filtered[i];
                              return RoyalFiligreeCard(
                                cornerLength: 10,
                                child: ListTile(
                                  leading: Container(
                                    padding: const EdgeInsets.all(1.8),
                                    decoration: const BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: LinearGradient(
                                        colors: AppColors.goldMetallicGradient,
                                      ),
                                    ),
                                    child: CircleAvatar(
                                      backgroundColor: AppColors.primaryMaroon,
                                      foregroundColor: AppColors.goldLight,
                                      child: m.displayPhotoUrl != null
                                          ? ClipOval(
                                              child: Image.network(
                                                m.displayPhotoUrl!,
                                                width: 40,
                                                height: 40,
                                                fit: BoxFit.cover,
                                                alignment: const Alignment(0, -0.78),
                                                errorBuilder: (_, __, ___) => Text('#${m.memberNumber}'),
                                              ),
                                            )
                                          : Text('#${m.memberNumber}'),
                                    ),
                                  ),
                                  title: TranslatedText(
                                    m.fullName,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: AppColors.primaryMaroon,
                                    ),
                                  ),
                                  subtitle: Text(m.mobileNumber),
                                  trailing: ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      minimumSize: const Size(86, 36),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                      ),
                                    ),
                                    onPressed: () async {
                                      Navigator.of(ctx).pop();
                                      try {
                                        await ref
                                            .read(memberRepositoryProvider)
                                            .promoteToCoAdmin(memberId: m.id);
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text(
                                              isGu
                                                  ? '${m.fullName} સહ-એડમિન બની ગયા!'
                                                  : '${m.fullName} promoted to Co-Admin!',
                                            ),
                                            backgroundColor:
                                                AppColors.successGreen,
                                          ),
                                        );
                                      } catch (e) {
                                        if (!context.mounted) return;
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                          SnackBar(
                                            content: Text('$e'),
                                            backgroundColor: AppColors.errorRed,
                                          ),
                                        );
                                      }
                                    },
                                    child: Text(
                                      isGu ? 'બનાવો' : 'Promote',
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  String _normalizeMobile(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.length > 10) return digits.substring(digits.length - 10);
    return digits;
  }

  Future<void> _showCoAdminCredentialsDialog(
    BuildContext context,
    AppLocalizations l10n, {
    required String title,
    required String name,
    required String mobile,
    required String email,
    required String password,
  }) async {
    final isGu = l10n.localeName == 'gu';
    final digits = _normalizeMobile(mobile);
    final loginDetailsMsg = isGu
        ? 'જય સ્વામિનારાયણ $name 🙏\n\n'
            'નંદ કિશોર મંડળ લોયાધામ એપ (Co-Admin) લોગિન વિગત:\n'
            '📱 મોબાઈલ: $digits\n'
            '📧 ઈમેઈલ: $email\n'
            '🔑 પાસવર્ડ: $password\n\n'
            'લોગિન કર્યા પછી સેટિંગ્સ → પાસવર્ડ બદલો માં જઈને નવો પાસવર્ડ સેટ કરી લેજો.'
        : 'Jay Swaminarayan $name 🙏\n\n'
            'Nand Kishor Mandal Loyadham (Co-Admin) Login:\n'
            '📱 Mobile: $digits\n'
            '📧 Email: $email\n'
            '🔑 Password: $password\n\n'
            'Please change your password in Settings → Change Password after logging in.';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SelectableText(loginDetailsMsg),
        actions: [
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: loginDetailsMsg));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(content: Text(isGu ? 'કોપી થઈ ગયું!' : 'Copied!')),
              );
            },
            icon: const Icon(Icons.copy),
            label: Text(isGu ? 'કોપી કરો' : 'Copy'),
          ),
          if (digits.length >= 10)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.successGreen,
                minimumSize: const Size(140, 42),
              ),
              onPressed: () async {
                Navigator.of(ctx).pop();
                final waDigits = digits.length == 10 ? '91$digits' : digits;
                final uri = Uri.parse(
                  'https://wa.me/$waDigits?text=${Uri.encodeComponent(loginDetailsMsg)}',
                );
                await launchUrl(uri, mode: LaunchMode.externalApplication);
              },
              icon: const Icon(Icons.chat),
              label: Text(isGu ? 'WhatsApp મોકલો' : 'WhatsApp'),
            ),
        ],
      ),
    );
  }

  Future<void> _showCreateCoAdminDialog(
    BuildContext context,
    AppLocalizations l10n,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final formKey = GlobalKey<FormState>();
    final nameCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final emailCtrl = TextEditingController();
    final passwordCtrl = TextEditingController();
    String selectedVibhag = ref.read(activeVibhagProvider);
    bool passwordManuallyEdited = false;
    bool obscurePass = false;
    bool submitting = false;
    String? errText;

    Map<String, String>? createdCredentials;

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
                        onChanged: (val) {
                          if (!passwordManuallyEdited) {
                            final digits = _normalizeMobile(val);
                            if (digits.length >= 6) {
                              passwordCtrl.text =
                                  digits.substring(digits.length - 6);
                            }
                          }
                        },
                        decoration:
                            InputDecoration(labelText: l10n.mobileNumber),
                        validator: (v) =>
                            (v == null || _normalizeMobile(v).length < 10)
                                ? l10n.invalidIdentifier
                                : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: InputDecoration(labelText: l10n.emailLabel),
                        validator: (v) =>
                            (v == null || !v.contains('@') || !v.contains('.'))
                                ? l10n.invalidEmail
                                : null,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: passwordCtrl,
                        obscureText: obscurePass,
                        onChanged: (_) => passwordManuallyEdited = true,
                        decoration: InputDecoration(
                          labelText: l10n.passwordLabel,
                          hintText: isGu
                              ? 'મોબાઈલના છેલ્લા 6 અંક આપમેળે સેટ થશે'
                              : 'Auto-filled from mobile last 6 digits',
                          suffixIcon: IconButton(
                            onPressed: () => setDialogState(
                              () => obscurePass = !obscurePass,
                            ),
                            icon: Icon(
                              obscurePass
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (v) => (v == null || v.trim().length < 6)
                            ? (isGu
                                ? 'ઓછામાં ઓછા 6 અક્ષરો લખો'
                                : 'Enter at least 6 characters')
                            : null,
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: selectedVibhag,
                        decoration: InputDecoration(
                          labelText: isGu ? 'વિભાગ' : 'Vibhag',
                        ),
                        items: [
                          DropdownMenuItem(
                            value: 'A',
                            child: Text(isGu ? 'વિભાગ A' : 'Vibhag A'),
                          ),
                          DropdownMenuItem(
                            value: 'B',
                            child: Text(isGu ? 'વિભાગ B' : 'Vibhag B'),
                          ),
                        ],
                        onChanged: (v) {
                          if (v != null) {
                            setDialogState(() => selectedVibhag = v);
                          }
                        },
                      ),
                      if (errText != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          errText!,
                          style: const TextStyle(
                            color: AppColors.errorRed,
                            fontSize: 12.5,
                          ),
                        ),
                      ],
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
                          setDialogState(() {
                            submitting = true;
                            errText = null;
                          });
                          try {
                            final cleanName = nameCtrl.text.trim();
                            final cleanMobile =
                                _normalizeMobile(mobileCtrl.text);
                            final cleanEmail =
                                emailCtrl.text.trim().toLowerCase();
                            final cleanPass = passwordCtrl.text.trim();
                            final res = await Supabase.instance.client.functions
                                .invoke(
                              'admin-users',
                              body: {
                                'action': 'createCoAdminUser',
                                'name': cleanName,
                                'mobileNumber': cleanMobile,
                                'email': cleanEmail,
                                'password': cleanPass,
                                'vibhag': selectedVibhag,
                              },
                            );
                            final data = res.data;
                            if (data is Map && data['error'] != null) {
                              throw Exception(data['error'].toString());
                            }
                            createdCredentials = {
                              'name': cleanName,
                              'mobile': cleanMobile,
                              'email': cleanEmail,
                              'password': cleanPass,
                            };
                            if (ctx.mounted) {
                              Navigator.of(ctx).pop();
                            }
                          } catch (e) {
                            setDialogState(() {
                              submitting = false;
                              errText = e.toString();
                            });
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

    if (createdCredentials != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.coAdminCreated),
          backgroundColor: AppColors.successGreen,
        ),
      );
      await _showCoAdminCredentialsDialog(
        context,
        l10n,
        title: isGu
            ? 'સહ-એડમિન એકાઉન્ટ તૈયાર છે ✓'
            : 'Co-Admin Account Created ✓',
        name: createdCredentials!['name']!,
        mobile: createdCredentials!['mobile']!,
        email: createdCredentials!['email']!,
        password: createdCredentials!['password']!,
      );
    }
  }

  Future<void> _showSetCoAdminPasswordDialog(
    BuildContext context,
    AppLocalizations l10n,
    String uid,
    String name,
    String mobile,
    String email,
  ) async {
    final isGu = l10n.localeName == 'gu';
    final digits = mobile.replaceAll(RegExp(r'[^0-9]'), '');
    final defaultPass =
        digits.length >= 6 ? digits.substring(digits.length - 6) : 'Mandal@123';
    final passCtrl = TextEditingController(text: defaultPass);
    final formKey = GlobalKey<FormState>();
    var isSaving = false;
    String? errText;

    final savedPass = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isGu
                ? 'સહ-એડમિન અસ્થાયી પાસવર્ડ'
                : 'Set Co-Admin Temp Password',
          ),
          content: Form(
            key: formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isGu
                      ? '$name માટે નવો અસ્થાયી પાસવર્ડ સેટ કરો:'
                      : 'Set a temporary password for $name:',
                  style: const TextStyle(fontSize: 13),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: passCtrl,
                  decoration: InputDecoration(
                    labelText: isGu
                        ? 'અસ્થાયી પાસવર્ડ (ઓછામાં ઓછા 6 અક્ષરો)'
                        : 'Temporary Password (min 6 chars)',
                    prefixIcon: const Icon(Icons.vpn_key_outlined),
                  ),
                  validator: (v) => (v == null || v.trim().length < 6)
                      ? (isGu
                          ? 'ઓછામાં ઓછા 6 અક્ષરો લખો'
                          : 'Enter at least 6 characters')
                      : null,
                ),
                if (errText != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    errText!,
                    style: const TextStyle(
                      color: AppColors.errorRed,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.of(ctx).pop(),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(minimumSize: const Size(110, 40)),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (!formKey.currentState!.validate()) return;
                      setDialogState(() {
                        isSaving = true;
                        errText = null;
                      });
                      try {
                        final newPass = passCtrl.text.trim();
                        final res = await Supabase.instance.client.functions
                            .invoke(
                          'admin-users',
                          body: {
                            'action': 'setUserTempPassword',
                            'userId': uid,
                            'newPassword': newPass,
                          },
                        );
                        final data = res.data;
                        if (data is Map && data['error'] != null) {
                          throw Exception(data['error'].toString());
                        }
                        if (ctx.mounted) Navigator.of(ctx).pop(newPass);
                      } catch (e) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            isSaving = false;
                            errText = e.toString();
                          });
                        }
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(l10n.save),
            ),
          ],
        ),
      ),
    );

    if (savedPass == null || !context.mounted) return;

    await _showCoAdminCredentialsDialog(
      context,
      l10n,
      title: isGu ? 'પાસવર્ડ સેટ થઈ ગયો ✓' : 'Temporary Password Set ✓',
      name: name,
      mobile: mobile,
      email: email,
      password: savedPass,
    );
  }

  Future<void> _showPermissionsSheet(
    BuildContext context,
    AppLocalizations l10n,
    String uid,
    String name,
    String mobile,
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
                                canViewMemberChats: true,
                                canReplyToMemberChats: true,
                                canSendChatBroadcast: true,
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
                    SwitchListTile(
                      title: Text(l10n.permViewMemberChats),
                      value: perms.canViewMemberChats,
                      onChanged: (v) => setSheetState(
                          () => perms = perms.copyWith(canViewMemberChats: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permReplyToMemberChats),
                      value: perms.canReplyToMemberChats,
                      onChanged: (v) => setSheetState(() =>
                          perms = perms.copyWith(canReplyToMemberChats: v)),
                    ),
                    SwitchListTile(
                      title: Text(l10n.permSendChatBroadcast),
                      value: perms.canSendChatBroadcast,
                      onChanged: (v) => setSheetState(() =>
                          perms = perms.copyWith(canSendChatBroadcast: v)),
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
                        Navigator.of(ctx).pop();
                        await _showSetCoAdminPasswordDialog(
                          context,
                          l10n,
                          uid,
                          name,
                          mobile,
                          email,
                        );
                      },
                      icon: const Icon(Icons.vpn_key_outlined),
                      label: Text(
                        l10n.localeName == 'gu'
                            ? 'નવો અસ્થાયી પાસવર્ડ આપો / WhatsApp મોકલો'
                            : 'Set Temp Password & Send on WhatsApp',
                      ),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final idToUse =
                            email.trim().isNotEmpty ? email.trim() : mobile;
                        if (idToUse.isEmpty) return;
                        try {
                          await ref
                              .read(authRepositoryProvider)
                              .sendPasswordResetForIdentifier(idToUse);
                          if (ctx.mounted) {
                            Navigator.of(ctx).pop();
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(l10n.resetEmailSent),
                                backgroundColor: AppColors.successGreen,
                              ),
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('$e'),
                                backgroundColor: AppColors.errorRed,
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.lock_reset),
                      label: Text(l10n.sendPasswordReset),
                    ),
                    const SizedBox(height: 8),
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.errorRed,
                        side: const BorderSide(color: AppColors.errorRed),
                      ),
                      onPressed: () async {
                        final isGu = l10n.localeName == 'gu';
                        final confirm = await showDialog<bool>(
                          context: ctx,
                          builder: (dCtx) => AlertDialog(
                            title: Text(
                              isGu
                                  ? 'સહ-એડમિન પદ રદ કરવું?'
                                  : 'Remove Co-Admin Role?',
                            ),
                            content: Text(
                              isGu
                                  ? 'શું તમે $name નું સહ-એડમિન પદ રદ કરવા માંગો છો? તેઓ સામાન્ય સભ્ય તરીકે ચાલુ રહેશે અને જૂનો ડેટા સુરક્ષિત રહેશે.'
                                  : 'Remove Co-Admin access for $name? They will return to normal Member role with all history preserved.',
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx, false),
                                child: Text(isGu ? 'રદ કરો' : 'Cancel'),
                              ),
                              TextButton(
                                onPressed: () => Navigator.pop(dCtx, true),
                                child: Text(
                                  isGu ? 'હા, રદ કરો' : 'Remove',
                                  style: const TextStyle(
                                    color: AppColors.errorRed,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        );
                        if (confirm != true) return;
                        try {
                          try {
                            await Supabase.instance.client.functions.invoke(
                              'admin-users',
                              body: {
                                'action': 'demoteCoAdminToMember',
                                'coAdminUid': uid,
                              },
                            );
                          } catch (_) {
                            await Supabase.instance.client
                                .from('users')
                                .update({
                                  'role': 'member',
                                  'permissions': <String, dynamic>{},
                                })
                                .eq('id', uid);
                          }
                          if (ctx.mounted) Navigator.of(ctx).pop();
                          if (mounted) {
                            setState(() {});
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(
                                  isGu
                                      ? '$name નું સહ-એડમિન પદ રદ કરીને સામાન્ય સભ્ય બનાવ્યા છે ✓'
                                      : '$name removed from Co-Admin role ✓',
                                ),
                                backgroundColor: AppColors.successGreen,
                              ),
                            );
                          }
                        } catch (e) {
                          if (ctx.mounted) {
                            ScaffoldMessenger.of(ctx).showSnackBar(
                              SnackBar(
                                content: Text('$e'),
                                backgroundColor: AppColors.errorRed,
                              ),
                            );
                          }
                        }
                      },
                      icon: const Icon(Icons.person_remove_outlined),
                      label: Text(
                        l10n.localeName == 'gu'
                            ? 'સહ-એડમિન પદ રદ કરો (સામાન્ય સભ્ય બનાવો)'
                            : 'Remove Co-Admin Role',
                      ),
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
        label: Text(
          l10n.localeName == 'gu' ? 'નવો સહ-એડમિન' : 'New Co-Admin',
        ),
      ),
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
          CurvedMaroonHeader(title: l10n.coAdminManagement),
          const Padding(
            padding: EdgeInsets.only(top: 10),
            child: Center(child: VibhagSwitcherPill()),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
            child: OutlinedButton.icon(
              onPressed: () => _showPickMemberSheet(context, l10n),
              icon: const Icon(Icons.group_add_outlined),
              label: Text(
                l10n.localeName == 'gu'
                    ? 'સભ્યમાંથી પસંદ કરો (WhatsApp જેમ)'
                    : 'Pick from Member List',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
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
              stream: _coAdminsStream,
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
                final activeVibhag = ref.watch(activeVibhagProvider);
                final allMembers = ref.watch(membersStreamProvider).valueOrNull ?? [];
                final allRows = (snapshot.data ?? []).where((r) {
                  final v = (r['vibhag'] as String? ?? 'A').toUpperCase();
                  return (v == 'B' ? 'B' : 'A') == activeVibhag;
                }).toList();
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
                      final memberId = data['member_id'] as String?;
                      final name = data['name'] as String? ?? '';
                      final email = data['email'] as String? ?? '';
                      final mobile = data['mobile_number'] as String? ?? '';
                      final status = data['status'] as String? ?? 'active';
                      final isActive = status == 'active';

                      Member? linkedMember;
                      for (final m in allMembers) {
                        if ((memberId != null && m.id == memberId) ||
                            (m.uid != null && m.uid == uid) ||
                            (mobile.isNotEmpty && m.mobileNumber == mobile)) {
                          linkedMember = m;
                          break;
                        }
                      }
                      final photoUrl = linkedMember?.displayChatPhotoUrl;

                      return Animated3DEntrance(
                        index: index,
                        child: RoyalFiligreeCard(
                          glowColor: isActive
                              ? AppColors.peacockTeal
                              : AppColors.textSecondary,
                          cornerLength: 12,
                          child: ListTile(
                            leading: Container(
                              padding: const EdgeInsets.all(2),
                              decoration: const BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: LinearGradient(
                                  colors: AppColors.goldMetallicGradient,
                                ),
                              ),
                              child: CircleAvatar(
                                radius: 22,
                                backgroundColor: isActive
                                    ? AppColors.primaryMaroon
                                    : AppColors.textSecondary,
                                foregroundColor: AppColors.goldLight,
                                child: photoUrl != null
                                    ? ClipOval(
                                        child: Image.network(
                                          photoUrl,
                                          width: 44,
                                          height: 44,
                                          fit: BoxFit.cover,
                                          alignment: const Alignment(0, -0.78),
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(
                                            Icons.person_rounded,
                                            color: AppColors.goldLight,
                                          ),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.person_rounded,
                                        color: AppColors.goldLight,
                                      ),
                              ),
                            ),
                            title: TranslatedText(
                              name,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppColors.isDark(context)
                                    ? AppColors.goldLight
                                    : AppColors.primaryMaroon,
                              ),
                            ),
                            subtitle: Text('$mobile • $email'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (linkedMember != null)
                                  Padding(
                                    padding: const EdgeInsets.only(right: 6),
                                    child: Tooltip(
                                      message: linkedMember.appInstalled
                                          ? (l10n.localeName == 'gu'
                                              ? 'ફોનમાં એપ ઇન્સ્ટોલ છે'
                                              : 'App Installed')
                                          : (l10n.localeName == 'gu'
                                              ? 'એપ ઇન્સ્ટોલ નથી'
                                              : 'App Not Installed'),
                                      child: Icon(
                                        linkedMember.appInstalled
                                            ? Icons.smartphone_rounded
                                            : Icons.mobile_off_outlined,
                                        size: 16,
                                        color: linkedMember.appInstalled
                                            ? AppColors.successGreen
                                            : AppColors.textSecondary
                                                .withValues(alpha: 0.55),
                                      ),
                                    ),
                                  ),
                                StatusBadge(
                                  label: isActive
                                      ? l10n.statusActive
                                      : l10n.statusInactive,
                                  color: isActive
                                      ? AppColors.successGreen
                                      : AppColors.errorRed,
                                ),
                              ],
                            ),
                            onTap: () => _showPermissionsSheet(
                              context,
                              l10n,
                              uid,
                              name,
                              mobile,
                              email,
                              isActive,
                            ),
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
      ),
    );
  }
}
