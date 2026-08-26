import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/guardian_icons.dart';
import '../../../../core/widgets/guardian_icon.dart';

import '../../auth/models/auth_route_target.dart';
import '../../auth/providers/auth_providers.dart';

// ─────────────────────────────────────────────────────────────────────────────
// SplashScreen — Premium Guardian branding.
// Black background · Y-axis 3D flip · soft glow · tagline.
// ─────────────────────────────────────────────────────────────────────────────
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {
  // Overall fade-in entrance
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  // Y-axis flip (3D perspective rotation) — continuous slow flip
  late final AnimationController _flipController;

  // Float (gentle up/down)
  late final AnimationController _floatController;
  late final Animation<double> _floatAnimation;

  // Text slide-up entrance
  late final AnimationController _textController;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;

  @override
  void initState() {
    super.initState();

    // --- Entrance fade -------------------------------------------------------
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );

    // --- Y-axis flip (5 s per full revolution) --------------------------------
    _flipController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 5000),
    )..repeat();

    // --- Float ---------------------------------------------------------------
    _floatController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3200),
    )..repeat(reverse: true);
    _floatAnimation = Tween<double>(begin: -10, end: 10).animate(
      CurvedAnimation(parent: _floatController, curve: Curves.easeInOut),
    );

    // --- Staggered text entrance ---------------------------------------------
    _textController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 550),
    );
    _textFade = CurvedAnimation(parent: _textController, curve: Curves.easeOut);
    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.18),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _textController, curve: Curves.easeOut));

    // Start: shield fades in → text follows
    _fadeController.forward().whenComplete(() {
      if (mounted) _textController.forward();
    });

    _scheduleNavigation();
  }

  Future<void> _scheduleNavigation() async {
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!mounted) return;

    final AuthRouteTarget routeTarget =
        await ref.read(initialAuthRouteProvider.future);
    ref.read(authListenerEnabledProvider.notifier).enable();
    if (!mounted) return;

    context.goNamed(routeTarget.routeName);
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _flipController.dispose();
    _floatController.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // ── Shield: float + Y-axis 3D flip ──────────────────────────────
            FadeTransition(
              opacity: _fadeAnimation,
              child: AnimatedBuilder(
                animation: Listenable.merge([_floatAnimation, _flipController]),
                builder: (context, child) {
                  // Y-axis perspective flip
                  final angle = _flipController.value * 2 * math.pi;
                  final matrix = Matrix4.identity()
                    ..setEntry(3, 2, 0.0008) // perspective
                    ..rotateY(angle);

                  return Transform.translate(
                    offset: Offset(0, _floatAnimation.value),
                    child: Transform(
                      transform: matrix,
                      alignment: Alignment.center,
                      child: child,
                    ),
                  );
                },
                child: const _SplashShield(),
              ),
            ),

            const SizedBox(height: 44),

            // ── Text block ──────────────────────────────────────────────────
            FadeTransition(
              opacity: _textFade,
              child: SlideTransition(
                position: _textSlide,
                child: const _SplashText(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SplashShield
// ─────────────────────────────────────────────────────────────────────────────
class _SplashShield extends StatelessWidget {
  const _SplashShield();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      height: 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Soft ambient glow (stays stable behind the flip)
          Container(
            width: 180,
            height: 180,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Color(0x28FFFFFF),
                  blurRadius: 60,
                  spreadRadius: 10,
                ),
                BoxShadow(
                  color: Color(0x0EFFFFFF),
                  blurRadius: 110,
                  spreadRadius: 24,
                ),
              ],
            ),
          ),
          // Shield asset — SVG via GuardianIcon
          const GuardianIcon(
            outlineAsset: GuardianIcons.home,
            filledAsset: GuardianIcons.homeFilled,
            isSelected: true,
            size: 130,
            showGlow: false,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SplashText
// ─────────────────────────────────────────────────────────────────────────────
class _SplashText extends StatelessWidget {
  const _SplashText();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Guardian',
          style: TextStyle(
            color: Colors.white,
            fontSize: 40,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            height: 1.1,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          'Protecting the ones who matter.',
          style: TextStyle(
            color: Colors.white.withValues(alpha: 0.50),
            fontSize: 15,
            fontWeight: FontWeight.w400,
            letterSpacing: 0.2,
          ),
        ),
      ],
    );
  }
}
