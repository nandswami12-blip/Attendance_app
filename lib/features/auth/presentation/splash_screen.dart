import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../core/config/supabase_config.dart';
import '../../../core/constants/app_colors.dart';
import '../../../core/models/app_user.dart';
import '../../../core/widgets/app_ui.dart';
import 'auth_controller.dart';

class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _introCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  )..forward();

  late final AnimationController _ambientCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4000),
  )..repeat();

  late final Animation<double> _logoScale =
      Tween<double>(begin: 0.45, end: 1.0).animate(
    CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.0, 0.36, curve: Curves.easeOutBack),
    ),
  );

  late final Animation<double> _logoOpacity =
      Tween<double>(begin: 0.0, end: 1.0).animate(
    CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.0, 0.2, curve: Curves.easeOut),
    ),
  );

  late final Animation<double> _jayFade =
      Tween<double>(begin: 0.0, end: 1.0).animate(
    CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.18, 0.42, curve: Curves.easeOut),
    ),
  );

  late final Animation<double> _titleFade =
      Tween<double>(begin: 0.0, end: 1.0).animate(
    CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.32, 0.56, curve: Curves.easeOutCubic),
    ),
  );

  late final Animation<Offset> _titleSlide = Tween<Offset>(
    begin: const Offset(0, 0.25),
    end: Offset.zero,
  ).animate(
    CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.32, 0.56, curve: Curves.easeOutCubic),
    ),
  );

  late final Animation<double> _bannerRevealFade =
      Tween<double>(begin: 0.0, end: 1.0).animate(
    CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.58, 0.86, curve: Curves.easeInOutCubic),
    ),
  );

  late final Animation<double> _bannerRevealScale =
      Tween<double>(begin: 1.06, end: 1.0).animate(
    CurvedAnimation(
      parent: _introCtrl,
      curve: const Interval(0.58, 0.92, curve: Curves.easeOutCubic),
    ),
  );

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _introCtrl.dispose();
    _ambientCtrl.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    await Future<void>.delayed(const Duration(milliseconds: 3100));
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

      // Refresh expired access token and sync Realtime auth BEFORE loading data
      final client = Supabase.instance.client;
      final session = client.auth.currentSession;
      if (session != null) {
        final expiresAt = session.expiresAt;
        final nowSec = DateTime.now().millisecondsSinceEpoch ~/ 1000;
        if (expiresAt == null || expiresAt - nowSec < 120) {
          final refreshed = await client.auth.refreshSession();
          final token = refreshed.session?.accessToken;
          if (token != null && token.isNotEmpty) {
            client.realtime.setAuth(token);
          }
        } else {
          client.realtime.setAuth(session.accessToken);
        }
      }

      final appUser = await repo
          .fetchAppUser(supabaseUser.id)
          .timeout(const Duration(seconds: 6), onTimeout: () => null);
      if (!mounted) return;

      if (appUser == null || !appUser.isActive) {
        context.go('/login');
      } else {
        final validDevice = await repo.isCurrentMainAdminDeviceValid();
        if (!mounted) return;
        if (appUser.isMainAdmin && !validDevice) {
          await repo.signOut();
          ref.read(currentAppUserProvider.notifier).clear();
          if (mounted) context.go('/login');
          return;
        }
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
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.1),
            radius: 1.05,
            colors: [
              Color(0xFF7D1313),
              Color(0xFF4A0707),
              Color(0xFF220202),
            ],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Subtle rising golden sparkles & radial light aura
            AnimatedBuilder(
              animation: _ambientCtrl,
              builder: (context, _) {
                return CustomPaint(
                  painter: _GoldenSparklePainter(progress: _ambientCtrl.value),
                );
              },
            ),

            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24),
                child: Column(
                  children: [
                    const Spacer(flex: 2),

                    // Stage 2: "જય સ્વામિનારાયણ" emerging in 3D gold
                    FadeTransition(
                      opacity: _jayFade,
                      child: const Embossed3DText(
                        'જય સ્વામિનારાયણ',
                        fontSize: 20,
                        isGold: true,
                      ),
                    ),
                    const SizedBox(height: 28),

                    // Stage 1 & 2: 3D Gold-framed Mandal Logo with rotating golden halo
                    FadeTransition(
                      opacity: _logoOpacity,
                      child: ScaleTransition(
                        scale: _logoScale,
                        child: SizedBox(
                          width: 196,
                          height: 196,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              // Rotating brushed-gold aura ring
                              AnimatedBuilder(
                                animation: _ambientCtrl,
                                builder: (context, _) {
                                  return Transform.rotate(
                                    angle: _ambientCtrl.value * 2 * math.pi,
                                    child: Container(
                                      width: 192,
                                      height: 192,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: SweepGradient(
                                          colors: [
                                            AppColors.goldLight
                                                .withValues(alpha: 0.0),
                                            AppColors.goldLight
                                                .withValues(alpha: 0.85),
                                            AppColors.goldBright
                                                .withValues(alpha: 0.25),
                                            AppColors.goldLight
                                                .withValues(alpha: 0.0),
                                          ],
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                              // 3D Gold bezel around Mandal logo
                              Container(
                                width: 174,
                                height: 174,
                                padding: const EdgeInsets.all(5),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: const LinearGradient(
                                    colors: AppColors.goldMetallicGradient,
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.accentGold
                                          .withValues(alpha: 0.5),
                                      blurRadius: 28,
                                      spreadRadius: 4,
                                    ),
                                    BoxShadow(
                                      color:
                                          Colors.black.withValues(alpha: 0.5),
                                      offset: const Offset(0, 8),
                                      blurRadius: 14,
                                    ),
                                  ],
                                ),
                                child: ClipOval(
                                  child: Image.asset(
                                    'assets/images/mandal_logo.jpg',
                                    fit: BoxFit.cover,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 30),

                    // Stage 3: 3D Embossed Mandal Title + Golden Ornament
                    FadeTransition(
                      opacity: _titleFade,
                      child: SlideTransition(
                        position: _titleSlide,
                        child: Column(
                          children: [
                            const Embossed3DText(
                              'નંદ કિશોર મંડળ\nલોયાધામ',
                              fontSize: 27,
                              isGold: true,
                            ),
                            const SizedBox(height: 14),
                            SizedBox(
                              width: 190,
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Container(
                                      height: 1.6,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            Colors.transparent,
                                            AppColors.goldLight
                                                .withValues(alpha: 0.85),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                  const Padding(
                                    padding:
                                        EdgeInsets.symmetric(horizontal: 10),
                                    child: Icon(
                                      Icons.diamond,
                                      size: 13,
                                      color: AppColors.goldLight,
                                    ),
                                  ),
                                  Expanded(
                                    child: Container(
                                      height: 1.6,
                                      decoration: BoxDecoration(
                                        gradient: LinearGradient(
                                          colors: [
                                            AppColors.goldLight
                                                .withValues(alpha: 0.85),
                                            Colors.transparent,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const Spacer(flex: 2),
                    const SizedBox(height: 64),
                  ],
                ),
              ),
            ),

            // Stage 4 (End of Animation): Original Splash Banner reveal with Golden Shimmer
            Positioned.fill(
              child: FadeTransition(
                opacity: _bannerRevealFade,
                child: ScaleTransition(
                  scale: _bannerRevealScale,
                  child: GoldenShimmerSweep(
                    opacity: 0.22,
                    child: LayoutBuilder(
                      builder: (context, constraints) {
                        final isWide =
                            constraints.maxWidth > constraints.maxHeight * 0.72;
                        if (!isWide) {
                          return SizedBox.expand(
                            child: Image.asset(
                              'assets/images/splash_screen.jpg',
                              fit: BoxFit.cover,
                              alignment: Alignment.center,
                            ),
                          );
                        }
                        return Container(
                          width: double.infinity,
                          height: double.infinity,
                          decoration: const BoxDecoration(
                            gradient: RadialGradient(
                              center: Alignment.center,
                              radius: 1.0,
                              colors: [
                                Color(0xFF7D1313),
                                Color(0xFF4A0707),
                                Color(0xFF220202),
                              ],
                            ),
                          ),
                          child: Center(
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.symmetric(
                                  vertical: BorderSide(
                                    color: AppColors.goldBright
                                        .withValues(alpha: 0.55),
                                    width: 1.5,
                                  ),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.5),
                                    blurRadius: 24,
                                  ),
                                ],
                              ),
                              child: Image.asset(
                                'assets/images/splash_screen.jpg',
                                height: constraints.maxHeight,
                                fit: BoxFit.contain,
                                alignment: Alignment.center,
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),

            // Animated Golden Progress Bar at bottom (always visible)
            Positioned(
              left: 0,
              right: 0,
              bottom: 30,
              child: Center(
                child: AnimatedBuilder(
                  animation: _introCtrl,
                  builder: (context, _) {
                    return Column(
                      children: [
                        Container(
                          width: 210,
                          height: 7,
                          padding: const EdgeInsets.all(1.5),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: Colors.black.withValues(alpha: 0.32),
                            border: Border.all(
                              color:
                                  AppColors.goldBright.withValues(alpha: 0.6),
                            ),
                          ),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: FractionallySizedBox(
                              widthFactor: _introCtrl.value.clamp(0.08, 1.0),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(8),
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFFFFF3C4),
                                      Color(0xFFE5B95C),
                                      Color(0xFFFFE58F),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: AppColors.goldBright
                                          .withValues(alpha: 0.7),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Loading...',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: AppColors.goldLight.withValues(alpha: 0.8),
                            letterSpacing: 0.8,
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GoldenSparklePainter extends CustomPainter {
  final double progress;

  _GoldenSparklePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()..style = PaintingStyle.fill;
    for (var i = 0; i < 24; i++) {
      final seed = i * 1.37;
      final xFrac = (math.sin(seed * 7.3) * 0.5 + 0.5);
      final baseY = (math.cos(seed * 3.1) * 0.5 + 0.5);
      final yFrac = (baseY - progress + (i * 0.09)) % 1.0;
      final radius = 1.2 + (i % 3) * 0.9;
      final alpha = (math.sin((progress * 2 * math.pi) + seed) * 0.35 + 0.45)
          .clamp(0.1, 0.85);
      paint.color = AppColors.goldLight.withValues(alpha: alpha);
      canvas.drawCircle(
        Offset(xFrac * size.width, yFrac * size.height),
        radius,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _GoldenSparklePainter oldDelegate) =>
      oldDelegate.progress != progress;
}
