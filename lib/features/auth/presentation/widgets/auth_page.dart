import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import 'back_to_login.dart';
import 'guardian_logo.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AuthPage — shared layout for Login, Register and Forgot password.
// Order: Guardian mark and name → page purpose → the form. One narrow,
// centred column on every width; no card around the form (the filled inputs
// give it enough structure) and no desktop hero.
// ─────────────────────────────────────────────────────────────────────────────
class AuthPage extends StatelessWidget {
  const AuthPage({
    super.key,
    required this.title,
    required this.message,
    required this.child,
    this.showBackToLogin = false,
  });

  /// Readable form width on tablets and desktop.
  static const double maxContentWidth = 440;

  final String title;
  final String message;
  final Widget child;

  /// Adds the existing Back to Login arrow and Android back handling.
  final bool showBackToLogin;

  @override
  Widget build(BuildContext context) {
    final Widget body = SafeArea(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints constraints) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.xl,
              vertical: AppSpacing.xxl,
            ),
            child: ConstrainedBox(
              // Centred vertically when it fits; scrolls from the top when it
              // doesn't (large text, or the keyboard is open).
              constraints: BoxConstraints(
                minHeight: math.max(0, constraints.maxHeight - AppSpacing.xxl * 2),
              ),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: maxContentWidth),
                  child: RevealSequence(
                    children: <Widget>[
                      const _AuthBrand(),
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xxl),
                        child: _AuthHeading(title: title, message: message),
                      ),
                      Padding(
                        padding: const EdgeInsets.only(top: AppSpacing.xl),
                        child: child,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );

    if (!showBackToLogin) return Scaffold(body: body);

    return BackToLoginScope(
      child: Scaffold(
        appBar: AppBar(leading: const BackToLoginButton()),
        body: body,
      ),
    );
  }
}

class _AuthBrand extends StatelessWidget {
  const _AuthBrand();

  @override
  Widget build(BuildContext context) {
    // The mark grows with the wordmark, up to 1.6x, so the pair stays
    // balanced at large text without crowding a 320px screen.
    final double markSize = MediaQuery.textScalerOf(context)
        .clamp(maxScaleFactor: 1.6)
        .scale(36);

    return Row(
      children: <Widget>[
        GuardianLogo(size: markSize),
        AppSpacing.sm.hSpace,
        Flexible(
          child: Text('Guardian', style: context.textTheme.titleLarge),
        ),
      ],
    );
  }
}

class _AuthHeading extends StatelessWidget {
  const _AuthHeading({required this.title, required this.message});

  final String title;
  final String message;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(title, style: context.textTheme.headlineSmall),
        ),
        AppSpacing.xs.vSpace,
        Text(
          message,
          style: context.textTheme.bodyLarge?.copyWith(
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}
