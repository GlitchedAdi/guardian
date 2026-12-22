import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/constants/guardian_icons.dart';
import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/guardian_icon.dart';
import '../../../core/widgets/guardian_button.dart';

import '../../auth/models/auth_route_target.dart';
import '../../auth/providers/auth_providers.dart';
import '../../family/providers/family_providers.dart';


// ─────────────────────────────────────────────────────────────────────────────
// SplashScreen — Guardian branding while the start route is resolved.
// Shield fades and settles in once, then the name and tagline follow. A thin
// progress line shows that the app is working (static text under reduced
// motion). No continuous decorative motion.
//
// It leaves only for a resolved route. While resolution is slow or has
// failed it says so, with Try again and Sign out; a late success still
// navigates. Nothing unresolved is ever treated as Guardian.
// ─────────────────────────────────────────────────────────────────────────────
class SplashScreen extends ConsumerStatefulWidget {
  const SplashScreen({super.key});

  static const String slowMessage =
      'Still confirming your account. This can take a moment on a slow connection.';
  static const String failedMessage =
      'Couldn\'t confirm your account. Check your connection, then try again.';
  static const String signOutFailedMessage = 'Couldn\'t sign out. Try again.';

  @override
  ConsumerState<SplashScreen> createState() => _SplashScreenState();
}

/// Where route resolution stands while the splash is showing.
enum _Resolution { checking, slow, failed }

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

  _Resolution _resolution = _Resolution.checking;
  ProviderSubscription<AsyncValue<AuthRouteTarget>>? _route;
  Timer? _slowTimer;
  bool _leaving = false;
  bool _signingOut = false;
  bool _signOutFailed = false;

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
    _listen();
  }

  /// Listening (not a one-off read) keeps resolution alive and sees every
  /// outcome, including a success after Riverpod's automatic retries.
  void _listen() {
    _route?.close();
    _route = ref.listenManual<AsyncValue<AuthRouteTarget>>(
      initialAppRouteProvider,
      (_, AsyncValue<AuthRouteTarget> next) => _onRoute(next),
      fireImmediately: true,
    );
    _startSlowTimer();
  }

  void _onRoute(AsyncValue<AuthRouteTarget> next) {
    if (!mounted || _leaving || _signingOut) return;
    switch (next) {
      case AsyncData<AuthRouteTarget>(:final AuthRouteTarget value):
        _go(value);
      case AsyncError<AuthRouteTarget>(:final Object error):
        // Retries are exhausted (a retrying provider is still loading).
        if (kDebugMode) {
          debugPrint('SplashScreen: route resolution failed: $error');
        }
        _slowTimer?.cancel();
        setState(() => _resolution = _Resolution.failed);
      default:
        break; // Still resolving.
    }
  }

  void _startSlowTimer() {
    _slowTimer?.cancel();
    _slowTimer = Timer(routeResolutionSlowAfter, () {
      if (mounted && _resolution == _Resolution.checking) {
        setState(() => _resolution = _Resolution.slow);
      }
    });
  }

  void _go(AuthRouteTarget target) {
    _leaving = true;
    _slowTimer?.cancel();
    _route?.close();
    ref.read(authListenerEnabledProvider.notifier).enable();
    if (kDebugMode) {
      debugPrint(
        '[ROUTING DEBUG] SplashScreen routing to: ${target.routeName} (${target.path})',
      );
    }
    context.goNamed(target.routeName);
  }

  /// Resolves again from scratch, including cached failures.
  void _retry() {
    setState(() {
      _resolution = _Resolution.checking;
      _signOutFailed = false;
    });
    ref.invalidate(currentAppUserProvider);
    ref.invalidate(userExperienceProvider);
    ref.invalidate(initialAppRouteProvider);
    _listen();
  }

  /// Always available while unresolved; whatever resolves meanwhile is ignored.
  Future<void> _signOut() async {
    setState(() {
      _signingOut = true;
      _signOutFailed = false;
    });
    _slowTimer?.cancel();
    _route?.close();
    await ref.read(authControllerProvider.notifier).logout();
    if (!mounted) return;
    if (ref.read(authControllerProvider).hasError) {
      // Still signed in: both actions stay available.
      setState(() {
        _signingOut = false;
        _signOutFailed = true;
        _resolution = _Resolution.failed;
      });
      return;
    }
    _leaving = true;
    ref.read(authListenerEnabledProvider.notifier).enable();
    context.goNamed('login');
  }

  @override
  void dispose() {
    _slowTimer?.cancel();
    _route?.close();
    _shieldController.dispose();
    _textController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: Center(
        // Scrolls only if the notice and large text need it.
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xl,
          ),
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
                  child: _SplashText(
                    showProgress:
                        _resolution != _Resolution.failed || _signingOut,
                  ),
                ),
              ),

              if (_resolution != _Resolution.checking || _signOutFailed)
                _ResolutionNotice(
                  message: _signOutFailed
                      ? SplashScreen.signOutFailedMessage
                      : (_resolution == _Resolution.slow
                            ? SplashScreen.slowMessage
                            : SplashScreen.failedMessage),
                  busy: _signingOut,
                  onRetry: _retry,
                  onSignOut: _signOut,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ResolutionNotice — what is happening, and the two ways forward.
// ─────────────────────────────────────────────────────────────────────────────
class _ResolutionNotice extends StatelessWidget {
  const _ResolutionNotice({
    required this.message,
    required this.busy,
    required this.onRetry,
    required this.onSignOut,
  });

  final String message;
  final bool busy;
  final VoidCallback onRetry;
  final VoidCallback onSignOut;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 360),
      child: Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xl),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                message,
                textAlign: TextAlign.center,
                style: textTheme.bodyLarge?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            GuardianButton(
              label: 'Try again',
              expanded: true,
              onPressed: busy ? null : onRetry,
            ),
            const SizedBox(height: AppSpacing.xs),
            Center(
              child: TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.standard,
                ),
                onPressed: busy ? null : onSignOut,
                child: const Text('Sign out'),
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
  const _SplashText({required this.showProgress});

  /// Off once resolution has failed: nothing is in progress then.
  final bool showProgress;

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
        // Real work in progress: the start route is being resolved.
        if (showProgress) ...[
          const SizedBox(height: AppSpacing.xl),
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
      ],
    );
  }
}
