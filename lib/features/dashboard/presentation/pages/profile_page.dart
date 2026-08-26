import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// CameraPage — Premium placeholder for Remote Camera feature.
// UI only — no backend.
// ─────────────────────────────────────────────────────────────────────────────
class CameraPage extends StatefulWidget {
  const CameraPage({super.key});

  @override
  State<CameraPage> createState() => _CameraPageState();
}

class _CameraPageState extends State<CameraPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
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
                    'Camera',
                    style: textTheme.headlineSmall?.copyWith(
                      color: colors.onSurface,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.4,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    'Remote snapshot',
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
                              // Camera icon with glow
                              Container(
                                width: 96,
                                height: 96,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: RadialGradient(
                                    colors: [
                                      colors.primary.withValues(alpha: 0.18),
                                      colors.primary.withValues(alpha: 0.04),
                                    ],
                                  ),
                                ),
                                child: Icon(
                                  Icons.camera_alt_rounded,
                                  size: 46,
                                  color: colors.primary,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xl),
                              Text(
                                'Remote Camera',
                                style: textTheme.headlineSmall?.copyWith(
                                  color: colors.onSurface,
                                  letterSpacing: -0.3,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xs),
                              Text(
                                'View and capture remotely',
                                style: textTheme.bodyMedium?.copyWith(
                                  color: AppColors.outline,
                                ),
                              ),
                              const SizedBox(height: AppSpacing.xl),

                              // Feature chips
                              Wrap(
                                spacing: AppSpacing.xs,
                                runSpacing: AppSpacing.xs,
                                alignment: WrapAlignment.center,
                                children: [
                                  _FeatureChip(
                                    label: 'Remote Preview',
                                    icon: Icons.preview_rounded,
                                    color: colors.primary,
                                  ),
                                  _FeatureChip(
                                    label: 'Snapshot',
                                    icon: Icons.photo_camera_rounded,
                                    color: AppColors.secondary,
                                  ),
                                ],
                              ),
                              const SizedBox(height: AppSpacing.xl),

                              // Coming soon badge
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
                                  'Coming Soon',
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

class _FeatureChip extends StatelessWidget {
  const _FeatureChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        borderRadius: AppBorderRadius.pill,
        color: color.withValues(alpha: 0.10),
        border: Border.all(color: color.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: textTheme.labelSmall?.copyWith(color: color),
          ),
        ],
      ),
    );
  }
}