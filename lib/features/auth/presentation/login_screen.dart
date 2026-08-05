import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import 'widgets/widgets.dart';

class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: <Widget>[
          const _LoginBackground(),
          SafeArea(
            child: LayoutBuilder(
              builder: (BuildContext context, BoxConstraints constraints) {
                final bool wideLayout = constraints.maxWidth >= 960;
                final double maxContentWidth = wideLayout ? 1120 : 560;

                final Widget content = wideLayout
                    ? Row(
                        children: <Widget>[
                          const Expanded(flex: 11, child: _BrandPanel())
                              .animate()
                              .fadeIn(duration: 480.ms)
                              .slideX(begin: -0.04, end: 0, curve: Curves.easeOutCubic),
                          AppSpacing.xl.hSpace,
                          Expanded(
                            flex: 9,
                            child: _FormSurface(
                              child: const LoginForm()
                                  .animate()
                                  .fadeIn(duration: 480.ms, delay: 80.ms)
                                  .slideY(begin: 0.06, end: 0, curve: Curves.easeOutCubic),
                            ),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: <Widget>[
                          const _MobileHeader()
                              .animate()
                              .fadeIn(duration: 420.ms)
                              .slideY(begin: 0.04, end: 0, curve: Curves.easeOutCubic),
                          AppSpacing.xl.vSpace,
                          _FormSurface(
                            child: const LoginForm()
                                .animate()
                                .fadeIn(duration: 480.ms, delay: 80.ms)
                                .slideY(begin: 0.06, end: 0, curve: Curves.easeOutCubic),
                          ),
                        ],
                      );

                return SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 24,
                  ),
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      minHeight: constraints.maxHeight - 48,
                    ),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxContentWidth),
                        child: content,
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _LoginBackground extends StatelessWidget {
  const _LoginBackground();

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Stack(
        children: <Widget>[
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  AppColors.background,
                  Color(0xFF10141A),
                  AppColors.background,
                ],
                stops: <double>[0, 0.48, 1],
              ),
            ),
            child: SizedBox.expand(),
          ),
          Positioned(
            top: -120,
            left: -100,
            child: _GlowBlob(color: AppColors.primary.withValues(alpha: 0.20), size: 260),
          ),
          Positioned(
            right: -80,
            top: 110,
            child: _GlowBlob(color: AppColors.secondary.withValues(alpha: 0.16), size: 220),
          ),
          Positioned(
            bottom: -140,
            right: 60,
            child: _GlowBlob(color: AppColors.primary.withValues(alpha: 0.12), size: 300),
          ),
        ],
      ),
    );
  }
}

class _GlowBlob extends StatelessWidget {
  const _GlowBlob({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: color,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: color,
            blurRadius: 100,
            spreadRadius: 30,
          ),
        ],
      ),
    );
  }
}

class _BrandPanel extends StatelessWidget {
  const _BrandPanel();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        borderRadius: AppBorderRadius.extraLarge,
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            AppColors.surfaceContainerHigh.withValues(alpha: 0.92),
            AppColors.surface.withValues(alpha: 0.88),
          ],
        ),
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.35),
            blurRadius: 40,
            offset: const Offset(0, 20),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              const GuardianLogo(size: 88),
              AppSpacing.xl.vSpace,
              Text(
                'Guardian',
                style: context.textTheme.displaySmall,
              ),
              AppSpacing.sm.vSpace,
              Text(
                'Secure access for your family, team, and critical moments.',
                style: context.textTheme.bodyLarge?.copyWith(
                  color: context.colors.onSurface.withValues(alpha: 0.74),
                ),
              ),
            ],
          ),
          AppSpacing.xxl.vSpace,
          Wrap(
            spacing: AppSpacing.sm,
            runSpacing: AppSpacing.sm,
            children: const <Widget>[
              _FeatureChip(label: 'Material 3'),
              _FeatureChip(label: 'Dark ready'),
              _FeatureChip(label: 'Firebase ready'),
              _FeatureChip(label: 'GoRouter'),
            ],
          ),
        ],
      ),
    );
  }
}

class _MobileHeader extends StatelessWidget {
  const _MobileHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        const GuardianLogo(size: 80),
        AppSpacing.lg.vSpace,
        Text(
          'Guardian',
          textAlign: TextAlign.center,
          style: context.textTheme.headlineMedium,
        ),
        AppSpacing.xs.vSpace,
        Text(
          'Secure access for your family and team.',
          textAlign: TextAlign.center,
          style: context.textTheme.bodyMedium?.copyWith(
            color: context.colors.onSurface.withValues(alpha: 0.72),
          ),
        ),
      ],
    );
  }
}

class _FormSurface extends StatelessWidget {
  const _FormSurface({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return GuardianCard(
      padding: const EdgeInsets.all(28),
      child: child,
    );
  }
}

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer.withValues(alpha: 0.92),
        borderRadius: AppBorderRadius.pill,
        border: Border.all(color: Colors.white.withValues(alpha: 0.06)),
      ),
      child: Text(
        label,
        style: context.textTheme.labelMedium?.copyWith(
          color: context.colors.onSurface.withValues(alpha: 0.84),
        ),
      ),
    );
  }
}