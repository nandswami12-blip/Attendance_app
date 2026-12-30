import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/notifications/data/notification_service.dart';
import '../constants/app_colors.dart';
import '../theme/app_theme.dart';
import '../utils/app_error_formatter.dart';

/// Adaptive breakpoints for phones, foldables, and tablets (portrait & landscape).
class AppResponsive {
  AppResponsive._();

  static int dashboardColumns(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 1000) return 6;
    if (w >= 760) return 5;
    if (w >= 540) return 4;
    return 3;
  }

  static double dashboardAspectRatio(BuildContext context) {
    final w = MediaQuery.sizeOf(context).width;
    if (w >= 900) return 1.12;
    if (w >= 540) return 1.06;
    if (w < 360) return 0.94;
    return 1.04;
  }
}

/// Reusable silk-ivory palace backdrop with faint golden mandala & Divya Tej
/// sunburst aura so inner pages never look flat or plain.
class RoyalBackgroundCanvas extends StatelessWidget {
  final Widget child;
  final bool showMandala;

  const RoyalBackgroundCanvas({
    super.key,
    required this.child,
    this.showMandala = true,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    return Container(
      color: AppColors.canvasBg(context),
      child: showMandala && !dark
          ? Stack(
              children: [
                Positioned.fill(
                  child: IgnorePointer(
                    child: CustomPaint(painter: _RoyalMandalaBackdropPainter()),
                  ),
                ),
                child,
              ],
            )
          : child,
    );
  }
}

class _RoyalMandalaBackdropPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * 0.5, size.height * 0.28);
    final maxR = size.width * 0.65;

    // Warm vibrant Divya Tej + Kesar + Rose royal silk ambiance
    final auraPaint = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.divyaTejHalo.withValues(alpha: 0.2),
          AppColors.lotusPink.withValues(alpha: 0.06),
          AppColors.goldBright.withValues(alpha: 0.08),
          Colors.transparent,
        ],
        stops: const [0.0, 0.42, 0.72, 1.0],
      ).createShader(Rect.fromCircle(center: center, radius: maxR));
    canvas.drawCircle(center, maxR, auraPaint);

    // Subtle concentric heritage mandala rings
    final linePaint = Paint()
      ..color = AppColors.accentGold.withValues(alpha: 0.14)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    for (final factor in [0.28, 0.46, 0.68, 0.92]) {
      canvas.drawCircle(center, maxR * factor, linePaint);
    }

    const rays = 24;
    for (var i = 0; i < rays; i++) {
      final angle = (2 * math.pi * i) / rays;
      final p1 = Offset(
        center.dx + math.cos(angle) * (maxR * 0.16),
        center.dy + math.sin(angle) * (maxR * 0.16),
      );
      final p2 = Offset(
        center.dx + math.cos(angle) * (maxR * 0.92),
        center.dy + math.sin(angle) * (maxR * 0.92),
      );
      canvas.drawLine(p1, p2, linePaint);
    }

    // Visible lotus petal arcs around inner mandala
    final petalPaint = Paint()
      ..color = AppColors.primaryMaroon.withValues(alpha: 0.075)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    const petals = 16;
    final pr = maxR * 0.46;
    for (var i = 0; i < petals; i++) {
      final a = (2 * math.pi * i) / petals;
      final tip = Offset(
        center.dx + math.cos(a) * pr,
        center.dy + math.sin(a) * pr,
      );
      canvas.drawCircle(tip, maxR * 0.11, petalPaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Visible Ornate Kundan-Gold & Ruby corner filigree scrollwork painter.
class _FiligreeCornersPainter extends CustomPainter {
  final Color color;
  final double cornerLength;

  const _FiligreeCornersPainter({
    this.color = AppColors.goldDeep,
    this.cornerLength = 22,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final outerPaint = Paint()
      ..color = color.withValues(alpha: 0.88)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round;

    final innerPaint = Paint()
      ..color = AppColors.primaryMaroon.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round;

    final jewelPaint = Paint()
      ..color = AppColors.primaryMaroon.withValues(alpha: 0.72)
      ..style = PaintingStyle.fill;

    const m = 6.5;
    final len = cornerLength;

    void drawCorner(double x, double y, double sx, double sy) {
      final path = Path()
        ..moveTo(x, y + sy * len)
        ..quadraticBezierTo(x, y, x + sx * len, y);
      canvas.drawPath(path, outerPaint);

      final inner = Path()
        ..moveTo(x + sx * 3.5, y + sy * (len * 0.65))
        ..quadraticBezierTo(
          x + sx * 5,
          y + sy * 5,
          x + sx * (len * 0.65),
          y + sy * 3.5,
        );
      canvas.drawPath(inner, innerPaint);
      canvas.drawCircle(Offset(x + sx * 5.2, y + sy * 5.2), 2.3, jewelPaint);
    }

    drawCorner(m, m, 1, 1);
    drawCorner(size.width - m, m, -1, 1);
    drawCorner(m, size.height - m, 1, -1);
    drawCorner(size.width - m, size.height - m, -1, -1);
  }

  @override
  bool shouldRepaint(covariant _FiligreeCornersPainter oldDelegate) =>
      oldDelegate.color != color || oldDelegate.cornerLength != cornerLength;
}

/// Sculpted 3D Pearl-Ivory Card with Kundan-Gold corner filigree & soft jewel aura.
class RoyalFiligreeCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry? padding;
  final EdgeInsetsGeometry? margin;
  final Color? glowColor;
  final Color borderColor;
  final double borderRadius;
  final double cornerLength;

  const RoyalFiligreeCard({
    super.key,
    required this.child,
    this.padding,
    this.margin,
    this.glowColor,
    this.borderColor = AppColors.goldBright,
    this.borderRadius = 18,
    this.cornerLength = 18,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    return Container(
      margin: margin,
      decoration: BoxDecoration(
        gradient: dark
            ? null
            : const LinearGradient(
                colors: [Color(0xFFFFFFFF), Color(0xFFFFF6E3)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        color: dark ? AppColors.cardBg(context) : null,
        borderRadius: BorderRadius.circular(borderRadius),
        border: Border.all(
          color: dark ? AppColors.cardBorder(context) : AppColors.goldBorder,
          width: 1.3,
        ),
        boxShadow: [
          BoxShadow(
            color: (dark ? Colors.black : AppColors.goldDeep)
                .withValues(alpha: dark ? 0.28 : 0.16),
            offset: const Offset(0, 6),
            blurRadius: 16,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(borderRadius - 1),
        child: padding != null ? Padding(padding: padding!, child: child) : child,
      ),
    );
  }
}

/// Animated glowing temple Diya flame with Kesar-Gold radial halo.
class RoyalGlowingDiya extends StatefulWidget {
  final double size;

  const RoyalGlowingDiya({super.key, this.size = 34});

  @override
  State<RoyalGlowingDiya> createState() => _RoyalGlowingDiyaState();
}

class _RoyalGlowingDiyaState extends State<RoyalGlowingDiya>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _ctrl,
        builder: (context, _) {
          return CustomPaint(
            size: Size(widget.size, widget.size),
            painter: _DiyaPainter(pulse: _ctrl.value),
          );
        },
      ),
    );
  }
}

class _DiyaPainter extends CustomPainter {
  final double pulse;
  const _DiyaPainter({required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height * 0.42;

    // Glowing Kesar halo
    final haloR = size.width * (0.44 + pulse * 0.08);
    final halo = Paint()
      ..shader = RadialGradient(
        colors: [
          const Color(0xFFFFF3B0).withValues(alpha: 0.85),
          AppColors.kesarGlow.withValues(alpha: 0.45),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: Offset(cx, cy), radius: haloR));
    canvas.drawCircle(Offset(cx, cy), haloR, halo);

    // Outer flame
    final flicker = (pulse - 0.5) * size.width * 0.05;
    final flame = Path()
      ..moveTo(cx, size.height * 0.14)
      ..quadraticBezierTo(
        cx + size.width * 0.16 + flicker,
        size.height * 0.36,
        cx,
        size.height * 0.55,
      )
      ..quadraticBezierTo(
        cx - size.width * 0.16 + flicker,
        size.height * 0.36,
        cx,
        size.height * 0.14,
      );
    canvas.drawPath(
      flame,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFFDE7), Color(0xFFFFCA28), Color(0xFFFF6D00)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height * 0.56)),
    );

    // Golden diya bowl
    final bowl = Path()
      ..moveTo(size.width * 0.18, size.height * 0.58)
      ..lineTo(size.width * 0.82, size.height * 0.58)
      ..quadraticBezierTo(
        cx,
        size.height * 0.88,
        size.width * 0.18,
        size.height * 0.58,
      );
    canvas.drawPath(
      bowl,
      Paint()
        ..shader = const LinearGradient(
          colors: [Color(0xFFFFE082), Color(0xFFC8963E), Color(0xFF7B4A12)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ).createShader(
          Rect.fromLTWH(0, size.height * 0.56, size.width, size.height * 0.32),
        ),
    );
  }

  @override
  bool shouldRepaint(covariant _DiyaPainter oldDelegate) =>
      oldDelegate.pulse != pulse;
}

/// Reusable diagonal metallic gold shimmer sweep effect for unique royal motion.
class GoldenShimmerSweep extends StatefulWidget {
  final Widget child;
  final Duration duration;
  final double opacity;

  const GoldenShimmerSweep({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 3400),
    this.opacity = 0.28,
  });

  @override
  State<GoldenShimmerSweep> createState() => _GoldenShimmerSweepState();
}

class _GoldenShimmerSweepState extends State<GoldenShimmerSweep>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: widget.duration,
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        Positioned.fill(
          child: IgnorePointer(
            child: AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                final pos = (_ctrl.value * 2.6) - 0.8;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment(pos - 0.35, -0.5),
                      end: Alignment(pos + 0.35, 0.5),
                      colors: [
                        Colors.transparent,
                        const Color(0xFFFFF6CC)
                            .withValues(alpha: widget.opacity),
                        Colors.transparent,
                      ],
                      stops: const [0.0, 0.5, 1.0],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

/// Crisp, razor-sharp 3D Embossed Title / Member Name in Royal Gujarati Serif
/// with layered metallic extrusion & optional live liquid-gold shimmer.
class Embossed3DText extends StatefulWidget {
  final String text;
  final double fontSize;
  final FontWeight fontWeight;
  final TextAlign textAlign;
  final int maxLines;
  final bool isGold;
  final Color? baseColor;
  final bool animateShimmer;

  const Embossed3DText(
    this.text, {
    super.key,
    this.fontSize = 18,
    this.fontWeight = FontWeight.bold,
    this.textAlign = TextAlign.center,
    this.maxLines = 2,
    this.isGold = true,
    this.baseColor,
    this.animateShimmer = true,
  });

  @override
  State<Embossed3DText> createState() => _Embossed3DTextState();
}

class _Embossed3DTextState extends State<Embossed3DText>
    with SingleTickerProviderStateMixin {
  AnimationController? _shimmerCtrl;

  @override
  void initState() {
    super.initState();
    if (widget.isGold && widget.animateShimmer) {
      _shimmerCtrl = AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 3200),
      )..repeat();
    }
  }

  @override
  void dispose() {
    _shimmerCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final baseStyle = RoyalFonts.display(
      fontSize: widget.fontSize,
      fontWeight: widget.fontWeight,
      letterSpacing: 0.4,
      height: 1.22,
    );

    if (!widget.isGold) {
      final fg = widget.baseColor ?? AppColors.primaryMaroon;
      return Stack(
        alignment: widget.textAlign == TextAlign.left
            ? Alignment.centerLeft
            : Alignment.center,
        children: [
          Transform.translate(
            offset: const Offset(0, 1.4),
            child: Text(
              widget.text,
              textAlign: widget.textAlign,
              maxLines: widget.maxLines,
              overflow: TextOverflow.ellipsis,
              style: baseStyle.copyWith(
                color: AppColors.goldLight.withValues(alpha: 0.95),
              ),
            ),
          ),
          Transform.translate(
            offset: const Offset(0, -0.4),
            child: Text(
              widget.text,
              textAlign: widget.textAlign,
              maxLines: widget.maxLines,
              overflow: TextOverflow.ellipsis,
              style: baseStyle.copyWith(color: fg),
            ),
          ),
        ],
      );
    }

    Widget buildGoldFace(double sweep) {
      return ShaderMask(
        blendMode: BlendMode.srcIn,
        shaderCallback: (bounds) => LinearGradient(
          colors: const [
            Color(0xFFFFFFFF),
            Color(0xFFFFEA8A),
            Color(0xFFFFFFFF),
            Color(0xFFFFCB47),
            Color(0xFFFFF6C7),
          ],
          stops: [
            0.0,
            (sweep - 0.16).clamp(0.05, 0.88),
            sweep.clamp(0.1, 0.9),
            (sweep + 0.16).clamp(0.12, 0.95),
            1.0,
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ).createShader(bounds),
        child: Text(
          widget.text,
          textAlign: widget.textAlign,
          maxLines: widget.maxLines,
          overflow: TextOverflow.ellipsis,
          style: baseStyle.copyWith(color: Colors.white),
        ),
      );
    }

    return Stack(
      alignment: widget.textAlign == TextAlign.left
          ? Alignment.centerLeft
          : Alignment.center,
      children: [
        Transform.translate(
          offset: const Offset(0, 2.2),
          child: Text(
            widget.text,
            textAlign: widget.textAlign,
            maxLines: widget.maxLines,
            overflow: TextOverflow.ellipsis,
            style: baseStyle.copyWith(color: const Color(0xDD240202)),
          ),
        ),
        if (_shimmerCtrl != null)
          AnimatedBuilder(
            animation: _shimmerCtrl!,
            builder: (context, _) => buildGoldFace(_shimmerCtrl!.value),
          )
        else
          buildGoldFace(0.5),
      ],
    );
  }
}

/// 3D Gold-rimmed circular medallion icon button for headers & app bars.
class GoldMedallionIconButton extends StatefulWidget {
  final IconData icon;
  final VoidCallback onPressed;
  final String? tooltip;
  final int badgeCount;

  const GoldMedallionIconButton({
    super.key,
    required this.icon,
    required this.onPressed,
    this.tooltip,
    this.badgeCount = 0,
  });

  @override
  State<GoldMedallionIconButton> createState() =>
      _GoldMedallionIconButtonState();
}

class _GoldMedallionIconButtonState extends State<GoldMedallionIconButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final button = GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        transform: Matrix4.translationValues(0, _pressed ? 1.5 : 0.0, 0),
        width: 41,
        height: 41,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: const LinearGradient(
            colors: AppColors.maroonRoyalGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: Border.all(color: AppColors.goldLight, width: 1.6),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: _pressed ? 0.2 : 0.35),
              offset: const Offset(0, 3),
              blurRadius: 6,
            ),
            BoxShadow(
              color: AppColors.divyaTejHalo.withValues(alpha: 0.32),
              blurRadius: 8,
            ),
          ],
        ),
        child: Center(
          child: Badge(
            isLabelVisible: widget.badgeCount > 0,
            label: Text('${widget.badgeCount}'),
            child: Icon(widget.icon, color: AppColors.goldLight, size: 20),
          ),
        ),
      ),
    );

    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: button);
    }
    return button;
  }
}

/// Reusable 3D Extruded Embossed button with physical bottom lip & colorful rim glow.
class Embossed3DButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onPressed;
  final List<Color> gradientColors;
  final Color borderColor;
  final double borderRadius;
  final EdgeInsetsGeometry padding;

  const Embossed3DButton({
    super.key,
    required this.child,
    required this.onPressed,
    this.gradientColors = AppColors.maroonRoyalGradient,
    this.borderColor = AppColors.goldBright,
    this.borderRadius = 24,
    this.padding = const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
  });

  @override
  State<Embossed3DButton> createState() => _Embossed3DButtonState();
}

class _Embossed3DButtonState extends State<Embossed3DButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final disabled = widget.onPressed == null;
    return GestureDetector(
      onTapDown: disabled ? null : (_) => setState(() => _pressed = true),
      onTapUp: disabled ? null : (_) => setState(() => _pressed = false),
      onTapCancel: disabled ? null : () => setState(() => _pressed = false),
      onTap: widget.onPressed,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 90),
        transform: Matrix4.translationValues(0, _pressed ? 3.0 : 0.0, 0),
        padding: widget.padding,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: disabled
                ? [Colors.grey.shade400, Colors.grey.shade500]
                : widget.gradientColors,
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
          borderRadius: BorderRadius.circular(widget.borderRadius),
          border: Border.all(
            color: disabled ? Colors.grey.shade300 : widget.borderColor,
            width: 1.6,
          ),
          boxShadow: _pressed || disabled
              ? [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.16),
                    offset: const Offset(0, 2),
                    blurRadius: 4,
                  ),
                ]
              : [
                  BoxShadow(
                    color: AppColors.primaryDarkMaroon.withValues(alpha: 0.36),
                    offset: const Offset(0, 5),
                    blurRadius: 12,
                  ),
                  BoxShadow(
                    color: AppColors.divyaTejHalo.withValues(alpha: 0.25),
                    blurRadius: 10,
                  ),
                ],
        ),
        child: Center(child: widget.child),
      ),
    );
  }
}

class NotificationBellButton extends ConsumerWidget {
  const NotificationBellButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items =
        ref.watch(appNotificationsStreamProvider).valueOrNull ?? [];
    return FutureBuilder<int>(
      future: countUnreadNotifications(items),
      builder: (context, snap) {
        final unread = snap.data ?? 0;
        return GoldMedallionIconButton(
          icon: Icons.notifications_none_rounded,
          badgeCount: unread,
          onPressed: () => context.push('/notifications'),
        );
      },
    );
  }
}

/// 3D Gold-Framed Mandal Header Banner with live Golden Shimmer & 3D Aura Motion.
class HomeBannerSlider extends StatefulWidget {
  const HomeBannerSlider({super.key});

  @override
  State<HomeBannerSlider> createState() => _HomeBannerSliderState();
}

class _HomeBannerSliderState extends State<HomeBannerSlider>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glowCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _glowCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _glowCtrl,
      builder: (context, child) {
        final glow = 0.26 + (_glowCtrl.value * 0.28);
        return Container(
          margin: const EdgeInsets.fromLTRB(12, 12, 12, 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: const LinearGradient(
              colors: AppColors.goldMetallicGradient,
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.goldDeep.withValues(alpha: 0.65),
                offset: const Offset(0, 5),
                blurRadius: 0,
              ),
              BoxShadow(
                color: AppColors.kesarGlow.withValues(alpha: glow),
                offset: const Offset(0, 8),
                blurRadius: 20,
              ),
              BoxShadow(
                color: Colors.white.withValues(alpha: 0.9),
                offset: const Offset(-2, -2),
                blurRadius: 4,
              ),
            ],
          ),
          padding: const EdgeInsets.all(3.5),
          child: child,
        );
      },
      child: ClipRRect(
        borderRadius: BorderRadius.circular(17),
        child: GoldenShimmerSweep(
          opacity: 0.24,
          child: AspectRatio(
            aspectRatio: 724 / 302,
            child: Image.asset(
              'assets/images/mandal_header_banner.jpg',
              fit: BoxFit.cover,
              alignment: Alignment.center,
            ),
          ),
        ),
      ),
    );
  }
}

/// Royal Temple Jharokha Curved Header with glowing Divya Tej sunbeams,
/// carved golden temple arch filigree, and shimmering gold title.
class CurvedMaroonHeader extends StatefulWidget {
  final String title;
  final String? subtitle;
  final Widget? leading;
  final List<Widget>? actions;
  final Widget? bottomContent;

  const CurvedMaroonHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.leading,
    this.actions,
    this.bottomContent,
  });

  @override
  State<CurvedMaroonHeader> createState() => _CurvedMaroonHeaderState();
}

class _CurvedMaroonHeaderState extends State<CurvedMaroonHeader>
    with SingleTickerProviderStateMixin {
  late final AnimationController _tejCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _tejCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Container(
        decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: AppColors.maroonRoyalGradient,
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: const BorderRadius.vertical(bottom: Radius.circular(26)),
        border: const Border(
          bottom: BorderSide(color: AppColors.goldBright, width: 2.5),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDarkMaroon.withValues(alpha: 0.42),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
          BoxShadow(
            color: AppColors.divyaTejHalo.withValues(alpha: 0.22),
            blurRadius: 14,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  if (widget.leading != null)
                    widget.leading!
                  else if (Navigator.of(context).canPop())
                    GoldMedallionIconButton(
                      icon: Icons.arrow_back_rounded,
                      onPressed: () => Navigator.of(context).pop(),
                    )
                  else
                    const SizedBox(width: 8),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Embossed3DText(
                            widget.title,
                            fontSize: 22,
                            isGold: true,
                          ),
                        ),
                        if (widget.subtitle != null &&
                            widget.subtitle!.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(
                            widget.subtitle!,
                            textAlign: TextAlign.center,
                            style: RoyalFonts.body(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 12.5,
                              fontWeight: FontWeight.w500,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (widget.actions != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: widget.actions!,
                    )
                  else
                    const SizedBox(width: 40),
                ],
              ),
              if (widget.bottomContent != null) ...[
                const SizedBox(height: 12),
                widget.bottomContent!,
              ],
            ],
          ),
        ),
      ),
    ),
    );
  }
}

class _DivyaTejHeaderPainter extends CustomPainter {
  final double pulse;
  const _DivyaTejHeaderPainter({required this.pulse});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height * 0.45);
    final maxR = math.max(size.width, size.height) * 0.72;

    // Warm bright golden radial aura
    final aura = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.divyaTejHalo.withValues(alpha: 0.34 + pulse * 0.14),
          AppColors.kesarGlow.withValues(alpha: 0.12),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: maxR));
    canvas.drawCircle(center, maxR, aura);

    // Clear Divya Tej rays
    final rayPaint = Paint()
      ..color = AppColors.goldLight.withValues(alpha: 0.12 + pulse * 0.06)
      ..strokeWidth = 2.0;
    const count = 18;
    for (var i = 0; i < count; i++) {
      final a = (2 * math.pi * i) / count;
      canvas.drawLine(
        center,
        Offset(
          center.dx + math.cos(a) * maxR,
          center.dy + math.sin(a) * maxR,
        ),
        rayPaint,
      );
    }

    // Carved ornate Temple Toran Scalloped Arch
    final archPaint = Paint()
      ..color = AppColors.goldBright.withValues(alpha: 0.65)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.1;

    final leftArch = Path()
      ..moveTo(0, size.height * 0.66)
      ..quadraticBezierTo(
        size.width * 0.16,
        size.height * 0.3,
        size.width * 0.32,
        0,
      );
    final rightArch = Path()
      ..moveTo(size.width, size.height * 0.66)
      ..quadraticBezierTo(
        size.width * 0.84,
        size.height * 0.3,
        size.width * 0.68,
        0,
      );
    canvas.drawPath(leftArch, archPaint);
    canvas.drawPath(rightArch, archPaint);

    // Scalloped Toran beads along bottom curve
    final beadPaint = Paint()
      ..color = AppColors.goldLight.withValues(alpha: 0.72)
      ..style = PaintingStyle.fill;
    for (var x = 18.0; x < size.width - 14; x += 26.0) {
      canvas.drawCircle(Offset(x, size.height - 6.5), 2.1, beadPaint);
    }

    // Twinkling golden sparkles
    final sparklePaint = Paint()
      ..color = AppColors.goldLight.withValues(alpha: 0.45 + pulse * 0.45);
    final dots = [
      Offset(size.width * 0.16, size.height * 0.35),
      Offset(size.width * 0.84, size.height * 0.32),
      Offset(size.width * 0.25, size.height * 0.74),
      Offset(size.width * 0.75, size.height * 0.74),
      Offset(size.width * 0.38, size.height * 0.22),
      Offset(size.width * 0.62, size.height * 0.22),
    ];
    for (var i = 0; i < dots.length; i++) {
      final r = (i.isEven ? 2.2 : 1.6) + (pulse * 1.1);
      canvas.drawCircle(dots[i], r, sparklePaint);
    }
  }

  @override
  bool shouldRepaint(covariant _DivyaTejHeaderPainter oldDelegate) =>
      oldDelegate.pulse != pulse;
}

/// Smooth staggered 3D entrance animation for list & grid cards across all pages.
class Animated3DEntrance extends StatelessWidget {
  final int index;
  final Widget child;

  const Animated3DEntrance({
    super.key,
    required this.index,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final delayMs = (index.clamp(0, 8) * 35);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: 280 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, t, inner) {
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, (1 - t) * 16),
            child: Transform.scale(
              scale: 0.96 + (0.04 * t),
              child: inner,
            ),
          ),
        );
      },
      child: child,
    );
  }
}

class GoldOrnamentDivider extends StatelessWidget {
  final String? label;

  const GoldOrnamentDivider({super.key, this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 2,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: LinearGradient(
                colors: [
                  AppColors.accentGold.withValues(alpha: 0.05),
                  AppColors.goldBright,
                ],
              ),
            ),
          ),
        ),
        if (label != null) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Embossed3DText(
              label!,
              fontSize: 15,
              isGold: AppColors.isDark(context),
              baseColor: AppColors.isDark(context)
                  ? AppColors.goldLight
                  : AppColors.primaryMaroon,
            ),
          ),
        ] else
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 8),
            child: Icon(Icons.diamond, size: 12, color: AppColors.accentGold),
          ),
        Expanded(
          child: Container(
            height: 2,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(2),
              gradient: LinearGradient(
                colors: [
                  AppColors.goldBright,
                  AppColors.accentGold.withValues(alpha: 0.05),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class AttendanceRingGauge extends StatelessWidget {
  final double percentage;
  final String subtitle;

  const AttendanceRingGauge({
    super.key,
    required this.percentage,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final clamped = (percentage / 100).clamp(0.0, 1.0);
    final ringColor = percentage >= 75
        ? AppColors.royalEmerald
        : (percentage >= 50 ? AppColors.secondarySaffron : AppColors.errorRed);

    return Container(
      width: 156,
      height: 156,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          colors: [Color(0xFFFFFFFF), Color(0xFFF6E9CC)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        border: Border.all(color: AppColors.goldBright, width: 2.5),
        boxShadow: [
          BoxShadow(
            color: AppColors.goldDeep.withValues(alpha: 0.35),
            offset: const Offset(0, 6),
            blurRadius: 10,
          ),
          BoxShadow(
            color: ringColor.withValues(alpha: 0.25),
            offset: Offset.zero,
            blurRadius: 18,
          ),
          const BoxShadow(
            color: Colors.white,
            offset: Offset(-2, -2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0.0, end: clamped),
            duration: const Duration(milliseconds: 900),
            curve: Curves.easeOutCubic,
            builder: (context, val, _) {
              return SizedBox(
                width: 132,
                height: 132,
                child: CircularProgressIndicator(
                  value: val,
                  strokeWidth: 12,
                  backgroundColor: AppColors.borderSoft.withValues(alpha: 0.65),
                  valueColor: AlwaysStoppedAnimation<Color>(ringColor),
                  strokeCap: StrokeCap.round,
                ),
              );
            },
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Embossed3DText(
                '${percentage.toStringAsFixed(0)}%',
                fontSize: 27,
                isGold: false,
                baseColor: AppColors.primaryMaroon,
              ),
              Text(
                subtitle,
                style: RoyalFonts.body(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class StatusBadge extends StatelessWidget {
  final String label;
  final Color color;
  final IconData? icon;

  const StatusBadge({
    super.key,
    required this.label,
    required this.color,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final dark = AppColors.isDark(context);
    final fg = dark ? (Color.lerp(color, Colors.white, 0.72) ?? Colors.white) : color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        gradient: dark
            ? null
            : LinearGradient(
                colors: [
                  Colors.white,
                  color.withValues(alpha: 0.18),
                ],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
        color: dark ? color.withValues(alpha: 0.24) : null,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dark ? fg.withValues(alpha: 0.65) : color.withValues(alpha: 0.68),
          width: 1.35,
        ),
        boxShadow: [
          BoxShadow(
            color: color.withValues(alpha: 0.22),
            offset: const Offset(0, 2),
            blurRadius: 5,
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: RoyalFonts.body(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class StatSummaryCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final IconData icon;

  const StatSummaryCard({
    super.key,
    required this.label,
    required this.value,
    required this.color,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return RoyalFiligreeCard(
      glowColor: color,
      cornerLength: 14,
      padding: const EdgeInsets.all(12),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Color.lerp(color, Colors.white, 0.18)!,
                  color,
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.goldLight, width: 1.6),
              boxShadow: [
                BoxShadow(
                  color: color.withValues(alpha: 0.42),
                  blurRadius: 10,
                  spreadRadius: 1,
                ),
              ],
            ),
            child: Icon(icon, size: 18, color: AppColors.goldLight),
          ),
          const SizedBox(height: 7),
          Embossed3DText(
            value,
            fontSize: 22,
            isGold: false,
            baseColor: color,
          ),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: RoyalFonts.body(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

/// True 3D Extruded Embossed Temple Tile with Golden Filigree corners,
/// pulsing Kesar-Gold Tej halo behind its 3D jewel medallion icon, and spring press.
class ActionGridTile extends StatefulWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const ActionGridTile({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  State<ActionGridTile> createState() => _ActionGridTileState();
}

class _ActionGridTileState extends State<ActionGridTile>
    with SingleTickerProviderStateMixin {
  bool _pressed = false;
  late final AnimationController _haloCtrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _haloCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.9, end: 1.0),
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutBack,
      builder: (context, scale, child) {
        return Transform.scale(scale: scale, child: child);
      },
      child: GestureDetector(
        onTapDown: (_) {
          HapticFeedback.selectionClick();
          setState(() => _pressed = true);
        },
        onTapUp: (_) => setState(() => _pressed = false),
        onTapCancel: () => setState(() => _pressed = false),
        onTap: widget.onTap,
        child: AnimatedScale(
          scale: _pressed ? 0.96 : 1.0,
          duration: const Duration(milliseconds: 90),
          child: AnimatedContainer(
          duration: const Duration(milliseconds: 90),
          transform: Matrix4.translationValues(0, _pressed ? 2.0 : 0.0, 0),
          decoration: BoxDecoration(
            gradient: _pressed || AppColors.isDark(context)
                ? null
                : const LinearGradient(
                    colors: [Color(0xFFFFFFFF), Color(0xFFFFF6E3)],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
            color: _pressed
                ? (AppColors.isDark(context)
                    ? const Color(0xFF1E2742)
                    : const Color(0xFFF6E9CC))
                : (AppColors.isDark(context) ? AppColors.darkCard : null),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: AppColors.isDark(context)
                  ? AppColors.cardBorder(context)
                  : AppColors.goldBorder,
              width: 1.3,
            ),
            boxShadow: _pressed
                ? [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.03),
                      blurRadius: 6,
                      offset: const Offset(0, 2),
                    ),
                  ]
                : [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.05),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(21),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final w = constraints.maxWidth.isFinite
                    ? constraints.maxWidth
                    : 120.0;
                final badgeSize = (w * 0.42).clamp(44.0, 66.0);
                final iconSize = (badgeSize * 0.56).clamp(24.0, 34.0);
                final labelSize = (w * 0.115).clamp(12.0, 15.0);
                return Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 12),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      AnimatedBuilder(
                        animation: _haloCtrl,
                        builder: (context, iconChild) {
                          return Container(
                            width: badgeSize,
                            height: badgeSize,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  widget.color.withValues(alpha: 0.88),
                                  widget.color,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              border: Border.all(
                                color: AppColors.goldBright,
                                width: 1.6,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: widget.color.withValues(alpha: 0.30),
                                  blurRadius: 10,
                                  offset: const Offset(0, 4),
                                ),
                              ],
                            ),
                            child: Icon(
                              widget.icon,
                              size: iconSize,
                              color: AppColors.goldLight,
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 8),
                      Flexible(
                        child: Text(
                          widget.label,
                          textAlign: TextAlign.center,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: RoyalFonts.display(
                            fontSize: labelSize,
                            fontWeight: FontWeight.w600,
                            color: AppColors.textMain(context),
                            height: 1.15,
                            letterSpacing: 0.1,
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ),
      ),
      ),
    );
  }
}

/// Sculpted Royal Maroon-and-Gold Floating Bottom Bar matching Samples A & B.
class RoyalBottomNavItem {
  final IconData icon;
  final IconData selectedIcon;
  final String label;

  const RoyalBottomNavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
  });
}

class RoyalBottomNavBar extends StatelessWidget {
  final List<RoyalBottomNavItem> items;
  final int selectedIndex;
  final ValueChanged<int> onTap;

  const RoyalBottomNavBar({
    super.key,
    required this.items,
    required this.selectedIndex,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: Container(
          decoration: BoxDecoration(
            color: AppColors.cardBg(context).withValues(alpha: 0.90),
            border: Border(
              top: BorderSide(color: AppColors.cardBorder(context), width: 1.0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.05),
                offset: const Offset(0, -4),
                blurRadius: 16,
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: List.generate(items.length, (i) {
                  final item = items[i];
                  final selected = i == selectedIndex;
                  return Expanded(
                    child: InkWell(
                      onTap: () {
                        HapticFeedback.selectionClick();
                        onTap(i);
                      },
                      borderRadius: BorderRadius.circular(14),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        curve: Curves.easeOutCubic,
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: selected
                            ? BoxDecoration(
                                color: AppColors.primaryMaroon
                                    .withValues(alpha: 0.10),
                                borderRadius: BorderRadius.circular(14),
                              )
                            : null,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              selected ? item.selectedIcon : item.icon,
                              size: selected ? 23 : 21,
                              color: selected
                                  ? AppColors.primaryMaroon
                                  : AppColors.textSecondary,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              item.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: RoyalFonts.body(
                                fontSize: 10.8,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: selected
                                    ? AppColors.primaryMaroon
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class EmptyStateView extends StatelessWidget {
  final IconData icon;
  final String message;
  final String? actionLabel;
  final VoidCallback? onAction;

  const EmptyStateView({
    super.key,
    required this.icon,
    required this.message,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final isGu = Localizations.localeOf(context).languageCode == 'gu';
    final displayMsg =
        AppErrorFormatter.sanitizeDisplayMessage(message, isGu: isGu);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFFFFFFF), Color(0xFFF6E9CC)],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.goldBright,
                  width: 2.0,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.divyaTejHalo.withValues(alpha: 0.3),
                    blurRadius: 16,
                  ),
                  BoxShadow(
                    color: AppColors.goldDeep.withValues(alpha: 0.3),
                    offset: const Offset(0, 4),
                    blurRadius: 8,
                  ),
                ],
              ),
              child: Icon(
                icon,
                size: 44,
                color: AppColors.primaryMaroon,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              displayMsg,
              textAlign: TextAlign.center,
              style: RoyalFonts.body(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(
                onPressed: onAction,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(160, 44),
                ),
                child: Text(actionLabel!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// 3D Golden Shimmer Drawer Header for Main Admin & Co-Admin side menus.
class RoyalDrawerHeader extends StatelessWidget {
  final String name;
  final String roleLabel;
  final Widget logo;

  const RoyalDrawerHeader({
    super.key,
    required this.name,
    required this.roleLabel,
    required this.logo,
  });

  @override
  Widget build(BuildContext context) {
    return GoldenShimmerSweep(
      opacity: 0.16,
      child: Container(
        width: double.infinity,
        padding: EdgeInsets.fromLTRB(
          18,
          MediaQuery.of(context).padding.top + 18,
          18,
          18,
        ),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: AppColors.maroonRoyalGradient,
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          border: const Border(
            bottom: BorderSide(color: AppColors.goldBright, width: 2.8),
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primaryDarkMaroon.withValues(alpha: 0.4),
              offset: const Offset(0, 5),
              blurRadius: 10,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(3),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  colors: AppColors.goldMetallicGradient,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.divyaTejHalo.withValues(alpha: 0.55),
                    blurRadius: 16,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: ClipOval(child: logo),
            ),
            const SizedBox(height: 12),
            Embossed3DText(
              name,
              fontSize: 18,
              textAlign: TextAlign.left,
              isGold: true,
            ),
            const SizedBox(height: 3),
            Text(
              roleLabel,
              style: RoyalFonts.body(
                color: AppColors.goldLight,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 3D Embossed Drawer Menu Tile with Gold Rim & Medallion Icon.
class RoyalDrawerTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback onTap;

  const RoyalDrawerTile({
    super.key,
    required this.icon,
    required this.title,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: RoyalFiligreeCard(
          cornerLength: 10,
          borderRadius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          child: Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: AppColors.maroonRoyalGradient,
                  ),
                  border: Border.all(color: AppColors.goldLight, width: 1.5),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.divyaTejHalo.withValues(alpha: 0.25),
                      blurRadius: 6,
                    ),
                  ],
                ),
                child: Icon(icon, size: 18, color: AppColors.goldLight),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: RoyalFonts.display(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMain(context),
                  ),
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: AppColors.isDark(context)
                    ? AppColors.goldLight
                    : AppColors.primaryMaroon,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
