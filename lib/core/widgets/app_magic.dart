import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../constants/app_colors.dart';

/// Smooth Apple-style staggered fade + upward slide entrance animation.
class MagicEntrance extends StatelessWidget {
  final Widget child;
  final int index;
  final double offsetY;

  const MagicEntrance({
    super.key,
    required this.child,
    this.index = 0,
    this.offsetY = 16,
  });

  @override
  Widget build(BuildContext context) {
    final ms = (320 + index * 55).clamp(320, 720);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: Duration(milliseconds: ms),
      curve: Curves.easeOutCubic,
      builder: (context, t, inner) {
        return Opacity(
          opacity: t.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, offsetY * (1.0 - t)),
            child: inner,
          ),
        );
      },
      child: child,
    );
  }
}

/// Smoothly counts up to [value] like an Apple Health / iOS stat widget.
class AnimatedCounterText extends StatelessWidget {
  final int value;
  final String prefix;
  final String suffix;
  final TextStyle? style;

  const AnimatedCounterText({
    super.key,
    required this.value,
    this.prefix = '',
    this.suffix = '',
    this.style,
  });

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<int>(
      tween: IntTween(begin: 0, end: value),
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOutCubic,
      builder: (context, val, _) {
        return Text('$prefix$val$suffix', style: style);
      },
    );
  }
}

/// Subtle live pulsing indicator dot for active Sabha / live counts.
class MagicPulseDot extends StatefulWidget {
  final Color color;
  final double size;

  const MagicPulseDot({
    super.key,
    this.color = AppColors.successGreen,
    this.size = 8,
  });

  @override
  State<MagicPulseDot> createState() => _MagicPulseDotState();
}

class _MagicPulseDotState extends State<MagicPulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value;
        return Container(
          width: widget.size + 6,
          height: widget.size + 6,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: widget.color.withValues(alpha: 0.14 + 0.16 * (1 - t)),
          ),
          child: Container(
            width: widget.size,
            height: widget.size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: widget.color,
            ),
          ),
        );
      },
    );
  }
}

/// Pure-Flutter Apple-style shimmer skeleton box for smooth loading states.
class MagicShimmerBox extends StatefulWidget {
  final double width;
  final double height;
  final double borderRadius;

  const MagicShimmerBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.borderRadius = 14,
  });

  @override
  State<MagicShimmerBox> createState() => _MagicShimmerBoxState();
}

class _MagicShimmerBoxState extends State<MagicShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1350),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final slide = _ctrl.value * 2.0 - 0.5;
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            gradient: LinearGradient(
              begin: Alignment(slide - 0.8, -0.3),
              end: Alignment(slide + 0.8, 0.3),
              colors: const [
                Color(0xFFEBEBF0),
                Color(0xFFF7F7FA),
                Color(0xFFEBEBF0),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Celebratory golden/festive confetti burst overlay (for birthdays & milestones).
class MagicConfettiOverlay extends StatefulWidget {
  final Widget child;
  final bool trigger;

  const MagicConfettiOverlay({
    super.key,
    required this.child,
    this.trigger = false,
  });

  @override
  State<MagicConfettiOverlay> createState() => _MagicConfettiOverlayState();
}

class _MagicConfettiOverlayState extends State<MagicConfettiOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2800),
  );
  late final List<_ConfettiParticle> _particles = _generateParticles();
  bool _fired = false;

  static List<_ConfettiParticle> _generateParticles() {
    final rng = math.Random(42);
    const palette = [
      AppColors.goldBright,
      AppColors.primaryMaroon,
      AppColors.accentGold,
      AppColors.lotusPink,
      AppColors.royalEmerald,
      AppColors.peacockTeal,
    ];
    return List.generate(38, (i) {
      return _ConfettiParticle(
        x: rng.nextDouble(),
        speed: 0.45 + rng.nextDouble() * 0.75,
        drift: (rng.nextDouble() - 0.5) * 0.25,
        size: 5 + rng.nextDouble() * 6,
        rotation: rng.nextDouble() * math.pi * 2,
        color: palette[i % palette.length],
      );
    });
  }

  @override
  void initState() {
    super.initState();
    if (widget.trigger) {
      _fired = true;
      _ctrl.forward();
    }
  }

  @override
  void didUpdateWidget(covariant MagicConfettiOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.trigger && !_fired) {
      _fired = true;
      _ctrl.forward(from: 0);
    }
  }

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
        if (_fired)
          Positioned.fill(
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: _ctrl,
                builder: (context, _) {
                  if (_ctrl.value >= 1.0) return const SizedBox.shrink();
                  return CustomPaint(
                    painter: _ConfettiPainter(
                      progress: _ctrl.value,
                      particles: _particles,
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

class _ConfettiParticle {
  final double x;
  final double speed;
  final double drift;
  final double size;
  final double rotation;
  final Color color;

  const _ConfettiParticle({
    required this.x,
    required this.speed,
    required this.drift,
    required this.size,
    required this.rotation,
    required this.color,
  });
}

class _ConfettiPainter extends CustomPainter {
  final double progress;
  final List<_ConfettiParticle> particles;

  const _ConfettiPainter({
    required this.progress,
    required this.particles,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final fade = progress > 0.72 ? (1.0 - (progress - 0.72) / 0.28) : 1.0;
    for (final p in particles) {
      final px = (p.x + p.drift * progress) * size.width;
      final py = (-0.08 + p.speed * progress * 1.15) * size.height;
      if (py < -20 || py > size.height + 20) continue;
      final paint = Paint()
        ..color = p.color.withValues(alpha: fade.clamp(0.0, 1.0));
      canvas.save();
      canvas.translate(px, py);
      canvas.rotate(p.rotation + progress * 6.0);
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset.zero,
            width: p.size,
            height: p.size * 0.55,
          ),
          const Radius.circular(2),
        ),
        paint,
      );
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _ConfettiPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

/// Interactive 3D perspective card with holographic light reflection on touch/drag.
class Magic3DTiltCard extends StatefulWidget {
  final Widget child;
  final double borderRadius;
  final double maxTilt;

  const Magic3DTiltCard({
    super.key,
    required this.child,
    this.borderRadius = 22,
    this.maxTilt = 0.09,
  });

  @override
  State<Magic3DTiltCard> createState() => _Magic3DTiltCardState();
}

class _Magic3DTiltCardState extends State<Magic3DTiltCard> {
  double _nx = 0.0;
  double _ny = 0.0;
  bool _active = false;

  void _updateFromLocal(Offset pos, Size size) {
    if (size.width <= 0 || size.height <= 0) return;
    final dx = ((pos.dx / size.width) - 0.5) * 2.0;
    final dy = ((pos.dy / size.height) - 0.5) * 2.0;
    setState(() {
      _nx = dx.clamp(-1.0, 1.0);
      _ny = dy.clamp(-1.0, 1.0);
      _active = true;
    });
  }

  void _reset() {
    if (!_active && _nx == 0 && _ny == 0) return;
    setState(() {
      _nx = 0.0;
      _ny = 0.0;
      _active = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final size = Size(
          constraints.maxWidth.isFinite ? constraints.maxWidth : 320,
          constraints.maxHeight.isFinite ? constraints.maxHeight : 180,
        );
        return GestureDetector(
          onPanDown: (d) => _updateFromLocal(d.localPosition, size),
          onPanUpdate: (d) => _updateFromLocal(d.localPosition, size),
          onPanEnd: (_) => _reset(),
          onPanCancel: _reset,
          child: TweenAnimationBuilder<Offset>(
            tween: Tween(begin: Offset.zero, end: Offset(_nx, _ny)),
            duration: Duration(milliseconds: _active ? 60 : 320),
            curve: Curves.easeOutCubic,
            builder: (context, tilt, child) {
              final matrix = Matrix4.identity()
                ..setEntry(3, 2, 0.0012)
                ..rotateX(-tilt.dy * widget.maxTilt)
                ..rotateY(tilt.dx * widget.maxTilt);
              return Transform(
                alignment: Alignment.center,
                transform: matrix,
                child: Stack(
                  children: [
                    child!,
                    if (_active)
                      Positioned.fill(
                        child: IgnorePointer(
                          child: ClipRRect(
                            borderRadius:
                                BorderRadius.circular(widget.borderRadius),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                gradient: RadialGradient(
                                  center: Alignment(tilt.dx, tilt.dy),
                                  radius: 0.95,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.24),
                                    AppColors.goldBright
                                        .withValues(alpha: 0.08),
                                    Colors.transparent,
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              );
            },
            child: widget.child,
          ),
        );
      },
    );
  }
}

/// Futuristic 3D rotating Quantum Neural Orb with interactive tap pulse.
class QuantumNeuralOrb3D extends StatefulWidget {
  final double size;
  final VoidCallback? onTap;

  const QuantumNeuralOrb3D({
    super.key,
    this.size = 92,
    this.onTap,
  });

  @override
  State<QuantumNeuralOrb3D> createState() => _QuantumNeuralOrb3DState();
}

class _QuantumNeuralOrb3DState extends State<QuantumNeuralOrb3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 7),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _ctrl,
          builder: (context, _) {
            return CustomPaint(
              painter: _QuantumOrbPainter(phase: _ctrl.value * 2 * math.pi),
            );
          },
        ),
      ),
    );
  }
}

class _QuantumOrbPainter extends CustomPainter {
  final double phase;

  const _QuantumOrbPainter({required this.phase});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width * 0.42;

    // Outer quantum aura glow
    final aura = Paint()
      ..shader = RadialGradient(
        colors: [
          AppColors.accentGold.withValues(alpha: 0.36),
          AppColors.primaryMaroon.withValues(alpha: 0.16),
          Colors.transparent,
        ],
      ).createShader(Rect.fromCircle(center: center, radius: radius * 1.25));
    canvas.drawCircle(center, radius * 1.25, aura);

    // 3 tilted 3D orbital rings + orbiting qubit nodes
    final ringSpecs = [
      (tilt: 0.38, speed: 1.0, color: AppColors.primaryMaroon),
      (tilt: -0.68, speed: 1.35, color: AppColors.accentGold),
      (tilt: 1.22, speed: 0.85, color: AppColors.peacockTeal),
    ];

    for (var idx = 0; idx < ringSpecs.length; idx++) {
      final spec = ringSpecs[idx];
      final rot = phase * spec.speed + idx * 1.05;
      final ringPaint = Paint()
        ..color = spec.color.withValues(alpha: 0.42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;

      final path = Path();
      const steps = 48;
      for (var i = 0; i <= steps; i++) {
        final a = (i / steps) * 2 * math.pi;
        final x0 = math.cos(a) * radius;
        final y0 = math.sin(a) * radius * 0.42;
        final x1 = x0 * math.cos(spec.tilt) - y0 * math.sin(spec.tilt);
        final y1 = x0 * math.sin(spec.tilt) + y0 * math.cos(spec.tilt);
        final pt = Offset(center.dx + x1, center.dy + y1);
        if (i == 0) {
          path.moveTo(pt.dx, pt.dy);
        } else {
          path.lineTo(pt.dx, pt.dy);
        }
      }
      canvas.drawPath(path, ringPaint);

      // Orbiting qubit node with 3D depth scale
      final qx0 = math.cos(rot) * radius;
      final qy0 = math.sin(rot) * radius * 0.42;
      final depth = (math.sin(rot) + 1.0) * 0.5; // 0..1 front/back
      final qx1 = qx0 * math.cos(spec.tilt) - qy0 * math.sin(spec.tilt);
      final qy1 = qx0 * math.sin(spec.tilt) + qy0 * math.cos(spec.tilt);
      final nodePos = Offset(center.dx + qx1, center.dy + qy1);
      final nodeRadius = 2.6 + depth * 2.2;
      canvas.drawCircle(
        nodePos,
        nodeRadius + 3,
        Paint()..color = spec.color.withValues(alpha: 0.22 + depth * 0.18),
      );
      canvas.drawCircle(
        nodePos,
        nodeRadius,
        Paint()..color = spec.color,
      );
    }

    // Central pulsing Quantum Core
    final corePulse = 1.0 + math.sin(phase * 2) * 0.08;
    final corePaint = Paint()
      ..shader = RadialGradient(
        colors: [
          Colors.white,
          AppColors.goldBright,
          AppColors.primaryMaroon,
        ],
      ).createShader(
        Rect.fromCircle(center: center, radius: radius * 0.34 * corePulse),
      );
    canvas.drawCircle(center, radius * 0.34 * corePulse, corePaint);
  }

  @override
  bool shouldRepaint(covariant _QuantumOrbPainter oldDelegate) =>
      oldDelegate.phase != phase;
}
