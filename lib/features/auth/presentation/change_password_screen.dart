import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:nand_kishor_mandal_loyadham/core/l10n/app_localizations.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/widgets/app_ui.dart';
import '../../../core/widgets/mandal_logo.dart';
import '../data/auth_repository.dart';
import 'auth_controller.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() =>
      _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _newPassCtrl = TextEditingController();
  final _confirmPassCtrl = TextEditingController();
  bool _obscure1 = true;
  bool _obscure2 = true;
  bool _isSaving = false;
  String? _errorText;

  @override
  void dispose() {
    _newPassCtrl.dispose();
    _confirmPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _updatePassword() async {
    if (!_formKey.currentState!.validate()) return;
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';

    final newPass = _newPassCtrl.text.trim();
    final confirmPass = _confirmPassCtrl.text.trim();
    if (newPass != confirmPass) {
      setState(() => _errorText = l10n.passwordsDoNotMatch);
      return;
    }

    setState(() {
      _isSaving = true;
      _errorText = null;
    });

    try {
      final repo = ref.read(authRepositoryProvider);
      await repo.changeOwnPassword(newPass);

      if (!mounted) return;
      final isLoggedInAppUser =
          ref.read(currentAppUserProvider).valueOrNull != null;

      if (!isLoggedInAppUser) {
        // Arrived via Forgot Password recovery deep-link: sign out recovery
        // session cleanly so user logs in fresh with their new password.
        await repo.signOut();
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              isGu
                  ? 'પાસવર્ડ બદલાઈ ગયો! હવે નવા પાસવર્ડથી લોગિન કરો.'
                  : 'Password updated! Please sign in with your new password.',
            ),
            backgroundColor: AppColors.successGreen,
          ),
        );
        context.go('/login');
        return;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(l10n.passwordChangedSuccess),
          backgroundColor: AppColors.successGreen,
        ),
      );
      if (Navigator.of(context).canPop()) {
        context.pop();
      } else {
        context.go('/');
      }
    } on AppAuthException catch (e) {
      if (mounted) {
        setState(() => _errorText = e.message);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _errorText = e.toString());
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isGu = l10n.localeName == 'gu';

    return Scaffold(
      body: Container(
        decoration: AppColors.isDark(context)
            ? const BoxDecoration(color: AppColors.darkCanvas)
            : const BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.backgroundWarm, Color(0xFFF3E7D2)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
              ),
        child: Column(
          children: [
            CurvedMaroonHeader(
              title: l10n.changePassword,
              bottomContent: const MandalLogo(size: 76),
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
                        child: Form(
                          key: _formKey,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                isGu
                                    ? 'ઓછામાં ઓછા 6 અક્ષરોનો મજબૂત નવો પાસવર્ડ સેટ કરો.'
                                    : 'Set a strong new password (at least 6 characters).',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 14),
                              if (_errorText != null) ...[
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: AppColors.errorRed
                                        .withValues(alpha: 0.08),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    _errorText!,
                                    style: const TextStyle(
                                        color: AppColors.errorRed),
                                  ),
                                ),
                                const SizedBox(height: 14),
                              ],
                              TextFormField(
                                controller: _newPassCtrl,
                                obscureText: _obscure1,
                                decoration: InputDecoration(
                                  labelText: l10n.newPasswordLabel,
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  suffixIcon: IconButton(
                                    onPressed: () =>
                                        setState(() => _obscure1 = !_obscure1),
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
                                            : 'Enter at least 6 characters')
                                        : null,
                              ),
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _confirmPassCtrl,
                                obscureText: _obscure2,
                                decoration: InputDecoration(
                                  labelText: l10n.confirmPasswordLabel,
                                  prefixIcon:
                                      const Icon(Icons.lock_reset_outlined),
                                  suffixIcon: IconButton(
                                    onPressed: () =>
                                        setState(() => _obscure2 = !_obscure2),
                                    icon: Icon(
                                      _obscure2
                                          ? Icons.visibility_outlined
                                          : Icons.visibility_off_outlined,
                                    ),
                                  ),
                                ),
                                validator: (v) =>
                                    (v == null || v.trim().length < 6)
                                        ? (isGu
                                            ? 'ઓછામાં ઓછા 6 અક્ષરો લખો'
                                            : 'Enter at least 6 characters')
                                        : null,
                              ),
                              const SizedBox(height: 20),
                              ElevatedButton(
                                onPressed: _isSaving ? null : _updatePassword,
                                child: _isSaving
                                    ? const SizedBox(
                                        width: 22,
                                        height: 22,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2.5,
                                          color: Colors.white,
                                        ),
                                      )
                                    : Text(l10n.save),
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
