import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/app_user.dart';
import '../../../core/utils/app_error_formatter.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/language_toggle_pill.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../data/auth_repository.dart';
import 'auth_controller.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  static const String _kLastIdentifierKey = 'last_login_identifier';

  final _formKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _passwordController = TextEditingController();

  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadSavedIdentifier();
  }

  Future<void> _loadSavedIdentifier() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_kLastIdentifierKey);
    if (saved != null && saved.isNotEmpty && mounted) {
      _identifierController.text = saved;
    }
  }

  Future<void> _showMemberRegistrationDialog(AppLocalizations l10n) async {
    final isGu = l10n.localeName == 'gu';
    final nameCtrl = TextEditingController();
    final mobileCtrl = TextEditingController();
    final addressCtrl = TextEditingController();
    final dobCtrl = TextEditingController();
    String vibhag = 'A';
    bool submitting = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.person_add_alt_1_rounded,
                color: AppColors.primaryMaroon,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  isGu ? 'નવા સભ્ય રજિસ્ટ્રેશન' : 'New Member Registration',
                  style: const TextStyle(fontSize: 17),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  enabled: !submitting,
                  decoration: InputDecoration(
                    labelText: isGu ? 'પૂરું નામ *' : 'Full Name *',
                    prefixIcon: const Icon(Icons.person_outline),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: mobileCtrl,
                  enabled: !submitting,
                  keyboardType: TextInputType.phone,
                  decoration: InputDecoration(
                    labelText: isGu
                        ? 'મોબાઈલ નંબર (૧૦ અંક) *'
                        : 'Mobile Number (10 digits) *',
                    prefixIcon: const Icon(Icons.phone_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Text(
                      isGu ? 'વિભાગ:' : 'Vibhag:',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(width: 10),
                    ChoiceChip(
                      label: Text(isGu ? 'વિભાગ A' : 'Vibhag A'),
                      selected: vibhag == 'A',
                      onSelected: submitting
                          ? null
                          : (_) => setDlg(() => vibhag = 'A'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text(isGu ? 'વિભાગ B' : 'Vibhag B'),
                      selected: vibhag == 'B',
                      onSelected: submitting
                          ? null
                          : (_) => setDlg(() => vibhag = 'B'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: addressCtrl,
                  enabled: !submitting,
                  decoration: InputDecoration(
                    labelText: isGu ? 'સરનામું (વૈકલ્પિક)' : 'Address (Optional)',
                    prefixIcon: const Icon(Icons.location_on_outlined),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: dobCtrl,
                  enabled: !submitting,
                  decoration: InputDecoration(
                    labelText: isGu
                        ? 'જન્મ તારીખ (DD/MM/YYYY)'
                        : 'Date of Birth (DD/MM/YYYY)',
                    prefixIcon: const Icon(Icons.cake_outlined),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.of(ctx).pop(),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      if (!SupabaseConfig.isConfigured) return;
                      final name = nameCtrl.text.trim();
                      final mobile = mobileCtrl.text.trim();
                      if (name.length < 2 || mobile.length < 10) {
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(
                              isGu
                                  ? 'કૃપા કરીને પૂરું નામ અને ૧૦ અંકનો મોબાઈલ નંબર લખો.'
                                  : 'Please enter full name and valid 10-digit mobile.',
                            ),
                            backgroundColor: AppColors.errorRed,
                          ),
                        );
                        return;
                      }
                      setDlg(() => submitting = true);
                      try {
                        await Supabase.instance.client.rpc(
                          'submit_member_registration_request',
                          params: {
                            'p_full_name': name,
                            'p_mobile_number': mobile,
                            'p_vibhag': vibhag,
                            'p_address': addressCtrl.text.trim(),
                            'p_date_of_birth': dobCtrl.text.trim(),
                          },
                        );
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                isGu
                                    ? 'તમારી વિનંતી મુખ્ય એડમિનને મોકલાઈ ગઈ છે. મંજૂરી બાદ લોગિન કરી શકશો 🙏'
                                    : 'Registration request sent! You can login once Main Admin approves 🙏',
                              ),
                              backgroundColor: AppColors.royalEmerald,
                            ),
                          );
                        }
                      } catch (e) {
                        if (!ctx.mounted) return;
                        setDlg(() => submitting = false);
                        ScaffoldMessenger.of(ctx).showSnackBar(
                          SnackBar(
                            content: Text(
                              AppErrorFormatter.format(e, isGu: isGu),
                            ),
                            backgroundColor: AppColors.errorRed,
                          ),
                        );
                      }
                    },
              child: Text(isGu ? 'વિનંતી મોકલો' : 'Submit'),
            ),
          ],
        ),
      ),
    );
    nameCtrl.dispose();
    mobileCtrl.dispose();
    addressCtrl.dispose();
    dobCtrl.dispose();
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _submitLogin() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final l10n = AppLocalizations.of(context)!;

    try {
      final repo = ref.read(authRepositoryProvider);
      final appUser = await repo.signInWithIdentifier(
        identifier: _identifierController.text,
        password: _passwordController.text,
      );

      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
          _kLastIdentifierKey, _identifierController.text.trim());

      ref.read(currentAppUserProvider.notifier).setUser(appUser);
      if (!mounted) return;

      switch (appUser.role) {
        case UserRole.mainAdmin:
          context.go('/admin');
        case UserRole.coAdmin:
          context.go('/co-admin');
        case UserRole.member:
          context.go('/member');
      }
    } on AppAuthException catch (e) {
      if (e.code == 'main-admin-otp-required') {
        if (mounted) {
          setState(() => _isLoading = false);
          await _showMainAdminOtpDialog(email: e.message, l10n: l10n);
        }
        return;
      }
      setState(() {
        if (e.code == 'not-configured') {
          _errorMessage = l10n.firebaseNotConfigured;
        } else if (e.code == 'account-inactive') {
          _errorMessage = l10n.accountInactive;
        } else if (e.code == 'invalid-identifier') {
          _errorMessage = l10n.invalidIdentifier;
        } else if (e.code == 'wrong-password' ||
            e.code == 'user-not-found' ||
            e.code == 'email-not-confirmed') {
          _errorMessage = e.message;
        } else if (e.code == 'profile-missing') {
          _errorMessage =
              'User profile missing in public.users table. Run SQL migration 021 in Supabase SQL Editor.';
        } else {
          _errorMessage = '${l10n.loginFailed} (${e.message})';
        }
      });
    } catch (e) {
      setState(() {
        _errorMessage = '${l10n.loginFailed}: $e';
      });
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _showMainAdminOtpDialog({
    required String email,
    required AppLocalizations l10n,
  }) async {
    final isGu = l10n.localeName == 'gu';
    final otpCtrl = TextEditingController();
    String? dialogError;
    var verifying = false;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(
            isGu
                ? 'મુખ્ય એડમિન ઈમેઈલ ચકાસણી'
                : 'Main Admin Email Verification',
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isGu
                    ? 'મુખ્ય એડમિન પહેલેથી બીજા ડિવાઇસમાં લોગિન છે.\nઆ ડિવાઇસમાં લોગિન કરવા તમારા ઈમેઈલ ($email) પર મોકલેલો કોડ દાખલ કરો (જૂના ડિવાઇસમાંથી આપમેળે લોગઆઉટ થઈ જશે).'
                    : 'Main Admin is already signed in on another device.\nEnter the OTP code sent to $email to sign in here (the other device will be signed out).',
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: otpCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: isGu ? 'ઈમેઈલ OTP કોડ' : 'Email OTP Code',
                  prefixIcon: const Icon(Icons.mark_email_read_outlined),
                ),
              ),
              if (dialogError != null) ...[
                const SizedBox(height: 8),
                Text(
                  dialogError!,
                  style: const TextStyle(
                    color: AppColors.errorRed,
                    fontSize: 12,
                  ),
                ),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: verifying ? null : () => Navigator.of(ctx).pop(),
              child: Text(l10n.cancel),
            ),
            ElevatedButton(
              onPressed: verifying
                  ? null
                  : () async {
                      final code = otpCtrl.text.trim();
                      if (code.length < 6) {
                        setDialogState(() {
                          dialogError = isGu
                              ? 'કૃપા કરીને 6-અંકનો કોડ દાખલ કરો'
                              : 'Please enter the 6-digit code';
                        });
                        return;
                      }
                      setDialogState(() {
                        verifying = true;
                        dialogError = null;
                      });
                      try {
                        final repo = ref.read(authRepositoryProvider);
                        final appUser = await repo.verifyMainAdminDeviceOtp(
                          email: email,
                          otp: code,
                        );
                        final prefs = await SharedPreferences.getInstance();
                        await prefs.setString(
                          _kLastIdentifierKey,
                          _identifierController.text.trim(),
                        );
                        ref
                            .read(currentAppUserProvider.notifier)
                            .setUser(appUser);
                        if (!ctx.mounted) return;
                        Navigator.of(ctx).pop();
                        if (mounted) context.go('/admin');
                      } catch (_) {
                        if (ctx.mounted) {
                          setDialogState(() {
                            verifying = false;
                            dialogError = isGu
                                ? 'કોડ ખોટો છે અથવા સમય પૂરો થઈ ગયો છે.'
                                : 'Invalid or expired OTP code.';
                          });
                        }
                      }
                    },
              child: verifying
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(isGu ? 'ચકાસો અને લોગિન કરો' : 'Verify & Sign In'),
            ),
          ],
        ),
      ),
    );
    otpCtrl.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;

    return Scaffold(
      body: RoyalBackgroundCanvas(
        child: Column(
          children: [
            // Curved Maroon Hero Header with Logo
            CurvedMaroonHeader(
              title: l10n.appTitle,
              actions: const [LanguageTogglePill(lightOnDark: true)],
              bottomContent: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.accentGold.withValues(alpha: 0.35),
                          blurRadius: 16,
                          spreadRadius: 1,
                        ),
                      ],
                    ),
                    child: const MandalLogo(size: 112),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    l10n.jaySwaminarayan,
                    style: const TextStyle(
                      color: AppColors.accentGold,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 20, vertical: 18),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          l10n.loginSubtitle,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 16),
                        RoyalFiligreeCard(
                          padding: const EdgeInsets.all(20),
                          glowColor: AppColors.primaryMaroon,
                          child: Form(
                              key: _formKey,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  if (_errorMessage != null) ...[
                                    Container(
                                      padding: const EdgeInsets.all(12),
                                      decoration: BoxDecoration(
                                        color: AppColors.errorRed
                                            .withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: AppColors.errorRed
                                              .withValues(alpha: 0.35),
                                        ),
                                      ),
                                      child: Text(
                                        _errorMessage!,
                                        style: const TextStyle(
                                          color: AppColors.errorRed,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                  TextFormField(
                                    controller: _identifierController,
                                    keyboardType: TextInputType.emailAddress,
                                    textInputAction: TextInputAction.next,
                                    decoration: InputDecoration(
                                      labelText: l10n.identifierLabel,
                                      hintText: l10n.identifierHint,
                                      prefixIcon:
                                          const Icon(Icons.person_outline),
                                    ),
                                    validator: (val) {
                                      if (val == null || val.trim().isEmpty) {
                                        return l10n.fieldRequired;
                                      }
                                      final trimmed = val.trim();
                                      if (!trimmed.contains('@') &&
                                          trimmed
                                                  .replaceAll(
                                                      RegExp(r'[^0-9]'), '')
                                                  .length <
                                              10) {
                                        return l10n.invalidIdentifier;
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 16),
                                  TextFormField(
                                    controller: _passwordController,
                                    obscureText: _obscurePassword,
                                    textInputAction: TextInputAction.done,
                                    onFieldSubmitted: (_) => _submitLogin(),
                                    decoration: InputDecoration(
                                      labelText: l10n.passwordLabel,
                                      hintText: l10n.passwordHint,
                                      prefixIcon:
                                          const Icon(Icons.lock_outline),
                                      suffixIcon: IconButton(
                                        onPressed: () => setState(
                                          () => _obscurePassword =
                                              !_obscurePassword,
                                        ),
                                        icon: Icon(
                                          _obscurePassword
                                              ? Icons.visibility_outlined
                                              : Icons.visibility_off_outlined,
                                        ),
                                      ),
                                    ),
                                    validator: (val) {
                                      if (val == null || val.isEmpty) {
                                        return l10n.fieldRequired;
                                      }
                                      return null;
                                    },
                                  ),
                                  const SizedBox(height: 8),
                                  Align(
                                    alignment: Alignment.centerRight,
                                    child: TextButton(
                                      onPressed: _isLoading
                                          ? null
                                          : () =>
                                              context.push('/forgot-password'),
                                      child: Text(l10n.forgotPassword),
                                    ),
                                  ),
                                  const SizedBox(height: 10),
                                  ElevatedButton(
                                    onPressed:
                                        _isLoading ? null : _submitLogin,
                                    child: _isLoading
                                        ? const SizedBox(
                                            width: 22,
                                            height: 22,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2.5,
                                              color: Colors.white,
                                            ),
                                          )
                                        : Text(l10n.signIn),
                                  ),
                                  const SizedBox(height: 10),
                                  OutlinedButton.icon(
                                    onPressed: _isLoading
                                        ? null
                                        : () => _showMemberRegistrationDialog(
                                            l10n),
                                    icon: const Icon(
                                      Icons.person_add_alt_1_outlined,
                                      size: 18,
                                    ),
                                    label: Text(
                                      l10n.localeName == 'gu'
                                          ? 'નવા સભ્ય તરીકે જોડાઓ'
                                          : 'New Member? Register Here',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ),
                        const SizedBox(height: 16),
                        Text(
                          l10n.localeName == 'gu'
                              ? 'લોગિનમાં મદદ જોઈએ છે? મંડળના મુખ્ય એડમિનનો સંપર્ક કરો.'
                              : 'Need login help? Contact Mandal Main Admin.',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
