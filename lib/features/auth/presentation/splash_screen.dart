import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/app_user.dart';
import 'auth_controller.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen> {
  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!mounted) return;

    if (!SupabaseConfig.isConfigured) {
      context.go('/login');
      return;
    }

    try {
      final repo = ref.read(authRepositoryProvider);
      final supabaseUser = repo.currentSupabaseUser;
      if (supabaseUser == null) {
        if (mounted) context.go('/login');
        return;
      }

      // Enforce 1-week (7 days) session limit
      final expired = await repo.isSessionExpired();
      if (expired) {
        await repo.signOut();
        ref.read(currentAppUserProvider.notifier).clear();
        if (mounted) context.go('/login');
        return;
      }

      final appUser = await repo
          .fetchAppUser(supabaseUser.id)
          .timeout(const Duration(seconds: 6), onTimeout: () => null);
      if (!mounted) return;

      if (appUser == null || !appUser.isActive) {
        context.go('/login');
      } else {
        ref.read(currentAppUserProvider.notifier).setUser(appUser);
        switch (appUser.role) {
          case UserRole.mainAdmin:
            context.go('/admin');
          case UserRole.coAdmin:
            context.go('/co-admin');
          case UserRole.member:
            context.go('/member');
        }
      }
    } catch (_) {
      if (mounted) context.go('/login');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.backgroundWarm,
      body: Stack(
        fit: StackFit.expand,
        children: [
          Image.asset(
            'assets/images/splash_screen.jpg',
            fit: BoxFit.cover,
            alignment: Alignment.center,
          ),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 36,
            child: Center(
              child: SizedBox(
                width: 30,
                height: 30,
                child: CircularProgressIndicator(
                  strokeWidth: 3,
                  color: AppColors.primaryMaroon,
                  backgroundColor: AppColors.borderSoft,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
