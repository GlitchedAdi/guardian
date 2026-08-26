import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ProtectedPersonCard — Locked design for Guardian Home Screen.
// Glassmorphism, 24px radius, avatar, online indicator, location, arrival time,
// animated battery bar, and GPS status. No extra action buttons.
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedPersonCard extends StatefulWidget {
  const ProtectedPersonCard({
    super.key,
    this.name = 'Sarah',
    this.location = 'Home',
    this.arrivalTime = '5 min ago',
    this.batteryLevel = 0.81,
    this.isGpsActive = true,
    this.isOnline = true,
  });

  final String name;
  final String location;
  final String arrivalTime;
  final double batteryLevel; // 0.0 to 1.0
  final bool isGpsActive;
  final bool isOnline;

  @override
  State<ProtectedPersonCard> createState() => _ProtectedPersonCardState();
}

class _ProtectedPersonCardState extends State<ProtectedPersonCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _animController;
  late final Animation<double> _batteryAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _batteryAnimation = Tween<double>(
      begin: 0.0,
      end: widget.batteryLevel,
    ).animate(
      CurvedAnimation(parent: _animController, curve: Curves.easeOutCubic),
    );
    _animController.forward();
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            color: AppColors.surfaceContainerHigh.withValues(alpha: 0.50),
            border: Border.all(
              color: Colors.white.withValues(alpha: 0.12),
              width: 1,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.25),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Avatar + Name & Location + Online Indicator
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Avatar
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [
                          AppColors.primary.withValues(alpha: 0.3),
                          AppColors.surfaceContainer,
                        ],
                      ),
                    ),
                    child: Center(
                      child: Text(
                        widget.name.isNotEmpty ? widget.name[0] : 'S',
                        style: textTheme.titleLarge?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),

                  // Name + Location & Arrival Time
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.name,
                          style: textTheme.titleLarge?.copyWith(
                            color: colors.onSurface,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            const Icon(
                              Icons.home_rounded,
                              size: 15,
                              color: Color(0xFF4ADE80),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              widget.location,
                              style: textTheme.bodySmall?.copyWith(
                                color: colors.onSurface.withValues(alpha: 0.85),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              width: 3,
                              height: 3,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: AppColors.outline.withValues(alpha: 0.5),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.access_time_rounded,
                              size: 13,
                              color: AppColors.outline.withValues(alpha: 0.7),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              widget.arrivalTime,
                              style: textTheme.bodySmall?.copyWith(
                                color: AppColors.outline.withValues(alpha: 0.8),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Online status indicator
                  if (widget.isOnline)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 7,
                          height: 7,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF4ADE80),
                            boxShadow: [
                              BoxShadow(
                                color: Color(0xFF4ADE80),
                                blurRadius: 6,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Online',
                          style: textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF4ADE80),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                ],
              ),

              const SizedBox(height: AppSpacing.lg),

              // Animated Battery Bar
              AnimatedBuilder(
                animation: _batteryAnimation,
                builder: (context, child) {
                  return Stack(
                    children: [
                      // Track background
                      Container(
                        height: 6,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(3),
                          color: AppColors.surfaceContainer.withValues(alpha: 0.6),
                        ),
                      ),
                      // Progress fill
                      FractionallySizedBox(
                        widthFactor: _batteryAnimation.value.clamp(0.0, 1.0),
                        child: Container(
                          height: 6,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(3),
                            gradient: const LinearGradient(
                              colors: [
                                Color(0xFF22C55E),
                                Color(0xFF4ADE80),
                              ],
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x6622C55E),
                                blurRadius: 8,
                                spreadRadius: 1,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),

              const SizedBox(height: AppSpacing.md),

              // Bottom Stats Row: Battery percentage & GPS status
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Battery info
                  Row(
                    children: [
                      const Icon(
                        Icons.battery_5_bar_rounded,
                        size: 18,
                        color: Color(0xFF4ADE80),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${(widget.batteryLevel * 100).round()}%',
                        style: textTheme.titleMedium?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Battery',
                        style: textTheme.bodySmall?.copyWith(
                          color: AppColors.outline,
                        ),
                      ),
                    ],
                  ),

                  // GPS status
                  Row(
                    children: [
                      Icon(
                        widget.isGpsActive
                            ? Icons.gps_fixed_rounded
                            : Icons.gps_off_rounded,
                        size: 15,
                        color: widget.isGpsActive
                            ? const Color(0xFF4ADE80)
                            : AppColors.outline,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        widget.isGpsActive ? 'GPS Active' : 'GPS Inactive',
                        style: textTheme.bodySmall?.copyWith(
                          color: widget.isGpsActive
                              ? const Color(0xFF4ADE80)
                              : AppColors.outline,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
