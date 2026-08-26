import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

class LocationPage extends StatefulWidget {
  const LocationPage({super.key});

  @override
  State<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends State<LocationPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 450),
    );
    _fade = CurvedAnimation(parent: _controller, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeOut));
    _controller.forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return Scaffold(
      body: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.xl),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header
                  Text(
                    'Location',
                    style: textTheme.headlineSmall?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Real-time tracking',
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.outline,
                    ),
                  ),
                  const Spacer(),

                  // Glassmorphism placeholder card
                  Center(
                    child: ClipRRect(
                      borderRadius: AppBorderRadius.extraLarge,
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(AppSpacing.xxl),
                          decoration: BoxDecoration(
                            borderRadius: AppBorderRadius.extraLarge,
                            gradient: LinearGradient(
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                              colors: [
                                AppColors.surfaceContainerHigh
                                    .withValues(alpha: 0.80),
                                AppColors.surface.withValues(alpha: 0.60),
                              ],
                            ),
                            border: Border.all(
                              color: colors.primary.withValues(alpha: 0.18),
                              width: 1.1,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: colors.primary.withValues(alpha: 0.08),
                                blurRadius: 32,
                                offset: const Offset(0, 8),
                              ),
                              const BoxShadow(
                                color: Color(0x44000000),
                                blurRadius: 24,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Column(
                            children: [
                              Container(
                                width: 88,
                                height: 88,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      colors.primary.withValues(alpha: 0.18),
                                      colors.primary.withValues(alpha: 0.05),
                                    ],
                                  ),
                                ),
                                child: Icon(
                                  Icons.location_on_rounded,
                                  size: 44,
                                  color: colors.primary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xl),
                              Text(
                                'Live Location',
                                style: textTheme.headlineSmall?.copyWith(
                                  color: colors.onSurface,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'Map Coming Soon',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.outline,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xl),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                  vertical: AppSpacing.xs,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: AppBorderRadius.pill,
                                  color: colors.primary.withValues(alpha: 0.10),
                                  border: Border.all(
                                    color:
                                        colors.primary.withValues(alpha: 0.30),
                                    width: 1,
                                  ),
                                ),
                                child: Text(
                                  'Under Development',
                                  style: textTheme.labelMedium?.copyWith(
                                    color: colors.primary,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
