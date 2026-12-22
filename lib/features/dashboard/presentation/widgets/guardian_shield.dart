import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GuardianShield — Parameterized animated shield for reuse across the app.
// Used in: Splash (large, particles, float), Command Wheel (rotation only).
// ─────────────────────────────────────────────────────────────────────────────
class GuardianShield extends StatefulWidget {
  const GuardianShield({
    super.key,
    this.size = 200,
    this.showParticles = true,
    this.showFloat = true,
  });

  final double size;
  final bool showParticles;
  final bool showFloat;

  @override
  State<GuardianShield> createState() => _GuardianShieldState();
}

class _GuardianShieldState extends State<GuardianShield>
    with TickerProviderStateMixin {
  late final AnimationController _rotationController;
  late final AnimationController _floatController;
  late final Animation<double> _floatAnimation;
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;
  late final AnimationController _particleController;

  @override
  void initState() {
    super.initState();

    _rotationController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();

    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _floatAnimation = Tween<double>(begin: -8, end: 8).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );
    if (widget.showFloat) _floatController.repeat(reverse: true);

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );
    _fadeController.forward();

    _particleController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    );
    if (widget.showParticles) _particleController.repeat();
  }

  @override
  void dispose() {
    _rotationController.dispose();
    _floatController.dispose();
    _fadeController.dispose();
    _particleController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    final innerSize = s * 0.6;
    final ringSize = s * 0.73;

    return FadeTransition(
      opacity: _fadeAnimation,
      child: Center(
        child: AnimatedBuilder(
          animation: _floatAnimation,
          builder: (context, child) {
            return Transform.translate(
              offset: Offset(0, widget.showFloat ? _floatAnimation.value : 0),
              child: child,
            );
          },
          child: SizedBox(
            width: s,
            height: s,
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Outer ambient glow rings
                _GlowRing(
                  size: s,
                  color: AppColors.primary.withValues(alpha: 0.06),
                ),
                _GlowRing(
                  size: s * 0.81,
                  color: AppColors.primary.withValues(alpha: 0.10),
                ),

                // Orbiting particles
                if (widget.showParticles)
                  AnimatedBuilder(
                    animation: _particleController,
                    builder: (context, _) {
                      return CustomPaint(
                        size: Size(s * 0.846, s * 0.846),
                        painter: _ParticlePainter(
                          progress: _particleController.value,
                          color: AppColors.primary,
                          orbitRadius: s * 0.404,
                        ),
                      );
                    },
                  ),

                // Rotating dashed ring
                AnimatedBuilder(
                  animation: _rotationController,
                  builder: (context, child) {
                    return Transform.rotate(
                      angle: _rotationController.value * 2 * math.pi,
                      child: child,
                    );
                  },
                  child: CustomPaint(
                    size: Size(ringSize, ringSize),
                    painter: _DashedRingPainter(
                      color: AppColors.primary.withValues(alpha: 0.22),
                    ),
                  ),
                ),

                // Glassmorphism disc
                ClipOval(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                    child: Container(
                      width: innerSize,
                      height: innerSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            AppColors.surfaceContainerHigh
                                .withValues(alpha: 0.85),
                            AppColors.surface.withValues(alpha: 0.55),
                          ],
                        ),
                        border: Border.all(
                          color: AppColors.primary.withValues(alpha: 0.28),
                          width: 1.2,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.primary.withValues(alpha: 0.20),
                            blurRadius: 40,
                            spreadRadius: 4,
                          ),
                          const BoxShadow(
                            color: Color(0x55000000),
                            blurRadius: 28,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Shield image
                Image.asset(
                  'assets/images/guardian_shield.png',
                  width: innerSize * 0.5,
                  height: innerSize * 0.5,
                  fit: BoxFit.contain,
                  color: AppColors.primary,
                  colorBlendMode: BlendMode.srcIn,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _GlowRing
// ─────────────────────────────────────────────────────────────────────────────
class _GlowRing extends StatelessWidget {
  const _GlowRing({required this.size, required this.color});

  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _DashedRingPainter
// ─────────────────────────────────────────────────────────────────────────────
class _DashedRingPainter extends CustomPainter {
  const _DashedRingPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final radius = (size.width / 2) - 1;
    const dashCount = 24;
    const dashAngle = (2 * math.pi) / dashCount;
    const gapFraction = 0.4;
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    for (var i = 0; i < dashCount; i++) {
      final startAngle = i * dashAngle;
      final sweepAngle = dashAngle * (1 - gapFraction);
      canvas.drawArc(
        Rect.fromCircle(center: Offset(cx, cy), radius: radius),
        startAngle,
        sweepAngle,
        false,
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

// ─────────────────────────────────────────────────────────────────────────────
// _ParticlePainter — orbiting dots
// ─────────────────────────────────────────────────────────────────────────────
class _ParticlePainter extends CustomPainter {
  const _ParticlePainter({
    required this.progress,
    required this.color,
    required this.orbitRadius,
  });

  final double progress;
  final Color color;
  final double orbitRadius;

  static const int _count = 6;

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;

    for (var i = 0; i < _count; i++) {
      final phase = (i / _count) + progress;
      final angle = phase * 2 * math.pi;
      final x = cx + orbitRadius * math.cos(angle);
      final y = cy + orbitRadius * math.sin(angle);
      final alpha =
          ((math.sin(angle) + 1) / 2 * 0.55 + 0.15).clamp(0.0, 1.0);
      final dotSize = i.isEven ? 3.0 : 2.0;
      canvas.drawCircle(
        Offset(x, y),
        dotSize,
        Paint()..color = color.withValues(alpha: alpha),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _ParticlePainter old) =>
      old.progress != progress;
}
