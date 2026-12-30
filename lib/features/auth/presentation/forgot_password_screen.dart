import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../data/auth_repository.dart';
import 'auth_controller.dart';

class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _otpFormKey = GlobalKey<FormState>();
  final _identifierController = TextEditingController();
  final _otpController = TextEditingController();
  final _newPassController = TextEditingController();
  final _confirmPassController = TextEditingController();

  bool _isLoading = false;
  bool _isRequestingAdmin = false;
  bool _emailSent = false;
  bool _adminRequestSent = false;
  bool _missingEmail = false;
  bool _obscure1 = true;
  bool _obscure2 = true;
  String? _resolvedEmail;
  String? _maskedEmail;
  String? _errorMessage;
  String _adminName = 'Main Admin';
  String _adminMobile = '9586817221';

  @override
  void initState() {
    super.initState();
    _loadAdminContact();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final user = ref.read(currentAppUserProvider).valueOrNull;
      if (user != null && _identifierController.text.isEmpty) {
        final email = user.email.trim();
        if (email.isNotEmpty &&
            !email.toLowerCase().endsWith('@loyadham.app')) {
          _identifierController.text = email;
        }
      }
    });
  }

  Future<void> _loadAdminContact() async {
    final info =
        await ref.read(authRepositoryProvider).fetchMainAdminContact();
    if (!mounted) return;
    final fetched = (info['mobile_number'] ?? '').trim();
    setState(() {
      _adminName = info['name'] ?? 'Main Admin';
      _adminMobile =
          (fetched.isNotEmpty && fetched != '9999999999')
              ? fetched
              : '9586817221';
    });
  }

  Future<void> _callAdmin() async {
    final phone = _adminMobile.trim();
    if (phone.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: phone);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  Future<void> _whatsappAdmin() async {
    final digits = _adminMobile.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return;
    final full = digits.length == 10 ? '91$digits' : digits;
    final id = _identifierController.text.trim();
    final msg = Uri.encodeComponent(
      'જય સ્વામિનારાયણ 🙏\nકૃપા કરીને મારા એકાઉન્ટ ($id) માં મારો Gmail એડ કરી આપશો જેથી હું પાસવર્ડ રિસેટ કરી શકું.',
    );
    final uri = Uri.parse('https://wa.me/$full?text=$msg');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  @override
  void dispose() {
    _identifierController.dispose();
    _otpController.dispose();
    _newPassController.dispose();
    _confirmPassController.dispose();
    super.dispose();
  }

  Future<void> _sendResetLink() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
      _adminRequestSent = false;
      _missingEmail = false;
    });

    try {
      final result = await ref
          .read(authRepositoryProvider)
          .sendPasswordResetForIdentifier(_identifierController.text);
      if (mounted) {
        setState(() {
          _resolvedEmail = result.resolvedEmail;
          _maskedEmail = result.maskedEmail;
          _emailSent = true;
        });
      }
    } on AppAuthException catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = e.message;
          _missingEmail = e.code == 'no-real-email';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  Future<void> _requestAdminReset() async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';

    setState(() {
      _isRequestingAdmin = true;
      _errorMessage = null;
      _adminRequestSent = false;
    });

    try {
      final res = await ref
          .read(authRepositoryProvider)
          .requestAdminPasswordReset(_identifierController.text);
      if (!mounted) return;
      final found = res['found'] == true;
      if (found) {
        setState(() => _adminRequestSent = true);
      } else {
        setState(() {
          _errorMessage = isGu
              ? 'આ ઈમેઈલ સાથે કોઈ સક્રિય એકાઉન્ટ મળ્યું નથી.'
              : 'No active account found for this email.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isRequestingAdmin = false);
      }
    }
  }

  Future<void> _verifyOtpAndReset() async {
    if (!_otpFormKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context)!;

    final newPass = _newPassController.text.trim();
    final confirmPass = _confirmPassController.text.trim();
    if (newPass != confirmPass) {
      setState(() => _errorMessage = l10n.passwordsDoNotMatch);
      return;
    }

    final email = _resolvedEmail ?? _identifierController.text.trim();
    if (!email.contains('@')) {
      setState(() => _errorMessage = l10n.invalidEmail);
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      await ref
          .read(authRepositoryProvider)
          .verifyRecoveryOtpAndResetPassword(
            email: email,
            token: _otpController.text,
            newPassword: newPass,
          );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.passwordChangedSuccess),
          backgroundColor: AppColors.successGreen,
        ),
      );
      if (Navigator.of(context).canPop()) {
        context.pop();
      } else {
        context.go('/login');
      }
    } on AppAuthException catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorMessage = e.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _isLoading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppColors.backgroundWarm, Color(0xFFF3E7D2)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Column(
          children: [
            CurvedMaroonHeader(
              title: l10n.resetPasswordTitle,
              bottomContent: const MandalLogo(size: 84),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 440),
                    child: Card(
                      elevation: 3,
                      shadowColor:
                          AppColors.primaryDarkMaroon.withValues(alpha: 0.14),
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: _emailSent
                            ? Form(
                                key: _otpFormKey,
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    const Icon(
                                      Icons.mark_email_read_outlined,
                                      size: 50,
                                      color: AppColors.successGreen,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      l10n.resetEmailSent,
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      isGu
                                          ? 'તમારા ઈમેઈલ (${_maskedEmail ?? _resolvedEmail ?? ''}) પર આવેલી લિંક પર ક્લિક કરો અથવા નીચે 6-અંકનો કોડ (OTP) નાખીને નવો પાસવર્ડ સેટ કરો:'
                                          : 'Click the link sent to ${_maskedEmail ?? _resolvedEmail ?? ''} OR enter the 6-digit code from your email below:',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    if (_errorMessage != null) ...[
                                      const SizedBox(height: 12),
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: AppColors.errorRed
                                              .withValues(alpha: 0.08),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          _errorMessage!,
                                          style: const TextStyle(
                                            color: AppColors.errorRed,
                                            fontSize: 12.5,
                                          ),
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 16),
                                    TextFormField(
                                      controller: _otpController,
                                      keyboardType: TextInputType.number,
                                      decoration: InputDecoration(
                                        labelText: isGu
                                            ? 'ઈમેઈલ કોડ (OTP)'
                                            : 'Email Code (OTP)',
                                        prefixIcon:
                                            const Icon(Icons.pin_outlined),
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().length < 6)
                                              ? l10n.fieldRequired
                                              : null,
                                    ),
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      controller: _newPassController,
                                      obscureText: _obscure1,
                                      decoration: InputDecoration(
                                        labelText: l10n.newPasswordLabel,
                                        prefixIcon:
                                            const Icon(Icons.lock_outline),
                                        suffixIcon: IconButton(
                                          onPressed: () => setState(
                                              () => _obscure1 = !_obscure1),
                                          icon: Icon(
                                            _obscure1
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                          ),
                                        ),
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().length < 6)
                                              ? (isGu
                                                  ? 'ઓછામાં ઓછા 6 અક્ષરો લખો'
                                                  : 'Minimum 6 characters')
                                              : null,
                                    ),
                                    const SizedBox(height: 12),
                                    TextFormField(
                                      controller: _confirmPassController,
                                      obscureText: _obscure2,
                                      decoration: InputDecoration(
                                        labelText: l10n.confirmPasswordLabel,
                                        prefixIcon: const Icon(
                                            Icons.lock_reset_outlined),
                                        suffixIcon: IconButton(
                                          onPressed: () => setState(
                                              () => _obscure2 = !_obscure2),
                                          icon: Icon(
                                            _obscure2
                                                ? Icons.visibility_outlined
                                                : Icons.visibility_off_outlined,
                                          ),
                                        ),
                                      ),
                                      validator: (v) =>
                                          (v == null || v.trim().length < 6)
                                              ? l10n.fieldRequired
                                              : null,
                                    ),
                                    const SizedBox(height: 16),
                                    ElevatedButton(
                                      onPressed: _isLoading
                                          ? null
                                          : _verifyOtpAndReset,
                                      child: _isLoading
                                          ? const SizedBox(
                                              width: 22,
                                              height: 22,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2.5,
                                                color: Colors.white,
                                              ),
                                            )
                                          : Text(isGu
                                              ? 'નવો પાસવર્ડ સેટ કરો'
                                              : 'Reset Password'),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      isGu
                                          ? 'નોંધ: ઈમેઈલ ન દેખાય તો Spam / Promotions ફોલ્ડર તપાસો.'
                                          : 'Note: Check Spam / Promotions if you do not see the email.',
                                      textAlign: TextAlign.center,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    TextButton.icon(
                                      onPressed: _isLoading
                                          ? null
                                          : () async {
                                              final email = _resolvedEmail;
                                              if (email == null) return;
                                              setState(() {
                                                _isLoading = true;
                                                _errorMessage = null;
                                              });
                                              try {
                                                await ref
                                                    .read(authRepositoryProvider)
                                                    .sendPasswordResetForIdentifier(
                                                        email);
                                                if (mounted) {
                                                  ScaffoldMessenger.of(context)
                                                      .showSnackBar(
                                                    SnackBar(
                                                      content: Text(
                                                        isGu
                                                            ? 'OTP ફરી મોકલી દેવાયો છે.'
                                                            : 'Reset OTP resent.',
                                                      ),
                                                      backgroundColor:
                                                          AppColors.successGreen,
                                                    ),
                                                  );
                                                }
                                              } catch (e) {
                                                if (mounted) {
                                                  setState(() =>
                                                      _errorMessage = '$e');
                                                }
                                              } finally {
                                                if (mounted) {
                                                  setState(
                                                      () => _isLoading = false);
                                                }
                                              }
                                            },
                                      icon: const Icon(Icons.refresh_rounded,
                                          size: 18),
                                      label: Text(
                                        isGu
                                            ? 'ફરી OTP મોકલો'
                                            : 'Resend OTP',
                                      ),
                                    ),
                                    TextButton(
                                      onPressed: () => setState(() {
                                        _emailSent = false;
                                        _errorMessage = null;
                                      }),
                                      child: Text(isGu
                                          ? 'ઈમેઈલ બદલો'
                                          : 'Change Email'),
                                    ),
                                    TextButton(
                                      onPressed: () => context.pop(),
                                      child: Text(l10n.backToLogin),
                                    ),
                                  ],
                                ),
                              )
                            : Form(
                                key: _formKey,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      isGu
                                          ? 'મુખ્ય એડમિન, સહ-એડમિન અથવા સભ્ય — પાસવર્ડ રિસેટ કરવા તમારો રજિસ્ટર્ડ ઈમેઈલ (Gmail) લખો:'
                                          : 'Main Admin, Co-Admin, or Member — enter your registered Email (Gmail) to reset your password:',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        color: AppColors.textSecondary,
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    if (_adminRequestSent) ...[
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: AppColors.successGreen
                                              .withValues(alpha: 0.10),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          border: Border.all(
                                            color: AppColors.successGreen
                                                .withValues(alpha: 0.45),
                                          ),
                                        ),
                                        child: Text(
                                          isGu
                                              ? '✓ તમારી પાસવર્ડ રિસેટ વિનંતી મુખ્ય એડમિન (Main Admin) ને મોકલાઈ ગઈ છે. તે નવો અસ્થાયી પાસવર્ડ સેટ કરીને WhatsApp પર મોકલશે.'
                                              : '✓ Password reset request sent to Main Admin. They will set a new temporary password and share it on WhatsApp.',
                                          style: const TextStyle(
                                            color: AppColors.successGreen,
                                            fontSize: 12.8,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    if (_errorMessage != null) ...[
                                      Container(
                                        padding: const EdgeInsets.all(10),
                                        decoration: BoxDecoration(
                                          color: AppColors.errorRed
                                              .withValues(alpha: 0.08),
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Text(
                                          _errorMessage!,
                                          style: const TextStyle(
                                            color: AppColors.errorRed,
                                            fontSize: 13,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                    TextFormField(
                                      controller: _identifierController,
                                      keyboardType: TextInputType.emailAddress,
                                      decoration: InputDecoration(
                                        labelText: isGu
                                            ? 'રજિસ્ટર્ડ ઈમેઈલ'
                                            : 'Registered Email',
                                        hintText: isGu
                                            ? 'દા.ત. example@gmail.com'
                                            : 'e.g. example@gmail.com',
                                        prefixIcon:
                                            const Icon(Icons.email_outlined),
                                      ),
                                      validator: (val) {
                                        final v = val?.trim() ?? '';
                                        if (v.isEmpty) {
                                          return l10n.fieldRequired;
                                        }
                                        if (!v.contains('@') || !v.contains('.')) {
                                          return l10n.invalidEmail;
                                        }
                                        return null;
                                      },
                                    ),
                                    const SizedBox(height: 18),
                                    ElevatedButton.icon(
                                      onPressed: (_isLoading ||
                                              _isRequestingAdmin)
                                          ? null
                                          : _sendResetLink,
                                      icon: _isLoading
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: Colors.white,
                                              ),
                                            )
                                          : const Icon(Icons.email_outlined),
                                      label: Text(
                                        isGu
                                            ? 'ઈમેઈલ લિંક / OTP મોકલો'
                                            : 'Send Email Reset Link / OTP',
                                      ),
                                    ),
                                    const SizedBox(height: 10),
                                    OutlinedButton.icon(
                                      onPressed: (_isLoading ||
                                              _isRequestingAdmin)
                                          ? null
                                          : _requestAdminReset,
                                      icon: _isRequestingAdmin
                                          ? const SizedBox(
                                              width: 18,
                                              height: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                              ),
                                            )
                                          : const Icon(
                                              Icons.support_agent_outlined),
                                      label: Text(
                                        isGu
                                            ? 'ઈમેઈલ નથી? Main Admin ને વિનંતી મોકલો'
                                            : 'No Email Access? Request Main Admin',
                                      ),
                                    ),
                                    if (_adminMobile.isNotEmpty || _missingEmail) ...[
                                      const SizedBox(height: 12),
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: AppColors.accentGold
                                              .withValues(alpha: 0.14),
                                          borderRadius:
                                              BorderRadius.circular(12),
                                          border: Border.all(
                                            color: AppColors.goldBorder,
                                          ),
                                        ),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              isGu
                                                  ? 'ઈમેઈલ એડ કરાવવા માટે મુખ્ય એડમિનનો સંપર્ક કરો:'
                                                  : 'Contact Main Admin to add your Gmail:',
                                              style: const TextStyle(
                                                fontSize: 12.5,
                                                fontWeight: FontWeight.bold,
                                                color: AppColors.primaryMaroon,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              '$_adminName${_adminMobile.isNotEmpty ? ' • $_adminMobile' : ''}',
                                              style: const TextStyle(
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                                color: AppColors.textPrimary,
                                              ),
                                            ),
                                            if (_adminMobile.isNotEmpty) ...[
                                              const SizedBox(height: 8),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: OutlinedButton.icon(
                                                      onPressed: _callAdmin,
                                                      icon: const Icon(
                                                        Icons.call_outlined,
                                                        size: 16,
                                                      ),
                                                      label: Text(
                                                        isGu
                                                            ? 'કોલ કરો'
                                                            : 'Call Admin',
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  Expanded(
                                                    child: ElevatedButton.icon(
                                                      onPressed: _whatsappAdmin,
                                                      style: ElevatedButton
                                                          .styleFrom(
                                                        backgroundColor:
                                                            AppColors
                                                                .successGreen,
                                                      ),
                                                      icon: const Icon(
                                                        Icons.chat_outlined,
                                                        size: 16,
                                                      ),
                                                      label: const Text(
                                                        'WhatsApp',
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 8),
                                    TextButton(
                                      onPressed: () => context.pop(),
                                      child: Text(l10n.backToLogin),
                                    ),
                                  ],
                                ),
                              ),
                      ),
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
