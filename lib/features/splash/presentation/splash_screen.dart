import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/guardian_icons.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/guardian_icon.dart';

import '../../auth/models/auth_route_target.dart';
import '../../auth/providers/auth_providers.dart';
import '../../family/providers/family_providers.dart';


// ─────────────────────────────────────────────────────────────────────────────
// SplashScreen — Guardian branding while the start route is resolved.
// Shield fades and settles in once, then the name and tagline follow. A thin
// progress line shows that the app is working (static text under reduced
// motion). No continuous decorative motion.
// ─────────────────────────────────────────────────────────────────────────────
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends ConsumerState<SplashScreen>
    with TickerProviderStateMixin {
  // Shield entrance: fade + slight scale
  late final AnimationController _shieldController;
  late final Animation<double> _shieldFade;
  late final Animation<double> _shieldScale;

  // Text entrance, after the shield
  late final AnimationController _textController;
  late final Animation<double> _textFade;
  late final Animation<Offset> _textSlide;

  bool _entranceStarted = false;

  @override
  void initState() {
    super.initState();

    _shieldController = AnimationController(
      vsync: this,
      duration: AppMotion.rise,
    );
    _shieldFade = CurvedAnimation(
      parent: _shieldController,
      curve: AppMotion.riseCurve,
    );
    _shieldScale = Tween<double>(begin: 0.94, end: 1.0).animate(
      CurvedAnimation(parent: _shieldController, curve: AppMotion.riseCurve),
    );

    _textController = AnimationController(
      vsync: this,
      duration: AppMotion.emphasized,
    );
    _textFade = CurvedAnimation(parent: _textController, curve: AppMotion.enter);
    _textSlide = Tween<Offset>(
      begin: const Offset(0, 0.12),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _textController, curve: AppMotion.enter));

    _scheduleNavigation();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_entranceStarted) return;
    _entranceStarted = true;

    if (AppMotion.reduced(context)) {
      _shieldController.value = 1;
      _textController.value = 1;
    } else {
      // Start: shield settles in → text follows
      _shieldController.forward().whenComplete(() {
        if (mounted) _textController.forward();
      });
    }
  }

  Future<void> _scheduleNavigation() async {
    await Future<void>.delayed(const Duration(seconds: 3));
    if (!mounted) return;

    AuthRouteTarget routeTarget = AuthRouteTarget.user;
    try {
      routeTarget = await ref.read(initialAppRouteProvider.future).timeout(
        const Duration(seconds: 5),
        onTimeout: () {
          if (kDebugMode) {
            debugPrint('SplashScreen: route resolution timed out, falling back to user.');
          }
          return AuthRouteTarget.user;
        },
      );
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('SplashScreen: route resolution failed, falling back to user. Error: $e\n$st');
      }
    }

    ref.read(authListenerEnabledProvider.notifier).enable();
    if (!mounted) return;

    if (kDebugMode) {
      debugPrint('[ROUTING DEBUG] SplashScreen routing to: ${routeTarget.routeName} (${routeTarget.path})');
    }
    context.goNamed(routeTarget.routeName);
  }

  @override
  void dispose() {
    _shieldController.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            FadeTransition(
              opacity: _shieldFade,
              child: ScaleTransition(
                scale: _shieldScale,
                child: const ExcludeSemantics(
                  child: GuardianIcon(
                    outlineAsset: GuardianIcons.home,
                    filledAsset: GuardianIcons.homeFilled,
                    isSelected: true,
                    color: AppColors.textPrimary,
                    size: 120,
                    showGlow: false,
                  ),
                ),
              ),
            ),

            const SizedBox(height: 40),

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
// _SplashText
// ─────────────────────────────────────────────────────────────────────────────
class _SplashText extends StatelessWidget {
  const _SplashText();

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final bool reduced = AppMotion.reduced(context);

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Guardian',
          style: textTheme.displaySmall?.copyWith(
            fontSize: 40,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
            height: 1.1,
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Protecting the ones who matter.',
          style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppSpacing.xl),
        // Real work in progress: the start route is being resolved.
        SizedBox(
          width: 96,
          height: 20,
          child: Center(
            child: reduced
                ? Text(
                    'Loading…',
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  )
                : ClipRRect(
                    borderRadius: AppBorderRadius.pill,
                    child: const LinearProgressIndicator(
                      minHeight: 2,
                      color: AppColors.primary,
                      backgroundColor: AppColors.surfaceContainerHigh,
                      semanticsLabel: 'Loading',
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}
