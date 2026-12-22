import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// RelationshipCard – Premium Material 3 centerpiece widget.
// Shows wife's real-time safety status on the Guardian Home screen.
// ─────────────────────────────────────────────────────────────────────────────
class RelationshipCard extends StatefulWidget {
  const RelationshipCard({super.key});

  @override
  State<RelationshipCard> createState() => _RelationshipCardState();
}

class _RelationshipCardState extends State<RelationshipCard>
    with TickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;
  late final Animation<Offset> _slideAnimation;

  late final AnimationController _pulseController;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;

  late final AnimationController _batteryController;
  late final Animation<double> _batteryAnimation;

  bool _hovered = false;

  static const double _batteryLevel = 0.82;
  static const String _wifeLocation = 'Home';
  static const String _arrivalStatus = 'Reached Home';
  static const String _arrivalTime = '5 minutes ago';
  static const String _wifeName = 'Sarah';

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnimation =
        CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _slideAnimation = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(
        CurvedAnimation(parent: _fadeController, curve: Curves.easeOut));

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat();
    _pulseScale = Tween<double>(begin: 1.0, end: 2.2).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOut),
    );
    _pulseOpacity = Tween<double>(begin: 0.65, end: 0.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOut),
    );

    _batteryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
    _batteryAnimation = CurvedAnimation(
      parent: _batteryController,
      curve: Curves.easeInOutCubic,
    );

    _fadeController.forward().whenComplete(
          () => _batteryController.animateTo(_batteryLevel),
        );
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _pulseController.dispose();
    _batteryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: SlideTransition(
        position: _slideAnimation,
        child: MouseRegion(
          onEnter: (_) => setState(() => _hovered = true),
          onExit: (_) => setState(() => _hovered = false),
          child: AnimatedScale(
            scale: _hovered ? 1.012 : 1.0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: _CardShell(
              hovered: _hovered,
              child: _CardBody(
                pulseScale: _pulseScale,
                pulseOpacity: _pulseOpacity,
                batteryAnimation: _batteryAnimation,
                wifeName: _wifeName,
                wifeLocation: _wifeLocation,
                batteryLevel: _batteryLevel,
                arrivalStatus: _arrivalStatus,
                arrivalTime: _arrivalTime,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CardShell
// ─────────────────────────────────────────────────────────────────────────────
class _CardShell extends StatelessWidget {
  const _CardShell({required this.child, required this.hovered});

  final Widget child;
  final bool hovered;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        borderRadius: AppBorderRadius.extraLarge,
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          stops: const [0.0, 0.55, 1.0],
          colors: [
            AppColors.surfaceContainerHigh
                .withValues(alpha: hovered ? 0.88 : 0.78),
            AppColors.surfaceContainer
                .withValues(alpha: hovered ? 0.82 : 0.72),
            AppColors.surface.withValues(alpha: hovered ? 0.78 : 0.68),
          ],
        ),
        border: Border.all(
          color: AppColors.primary.withValues(alpha: hovered ? 0.22 : 0.13),
          width: 1.1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primary.withValues(alpha: hovered ? 0.12 : 0.06),
            blurRadius: hovered ? 40 : 28,
            offset: const Offset(0, 8),
          ),
          BoxShadow(
            color: Colors.black.withValues(alpha: hovered ? 0.55 : 0.45),
            blurRadius: hovered ? 32 : 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: AppBorderRadius.extraLarge,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: child,
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _CardBody
// ─────────────────────────────────────────────────────────────────────────────
class _CardBody extends StatelessWidget {
  const _CardBody({
    required this.pulseScale,
    required this.pulseOpacity,
    required this.batteryAnimation,
    required this.wifeName,
    required this.wifeLocation,
    required this.batteryLevel,
    required this.arrivalStatus,
    required this.arrivalTime,
  });

  final Animation<double> pulseScale;
  final Animation<double> pulseOpacity;
  final Animation<double> batteryAnimation;
  final String wifeName;
  final String wifeLocation;
  final double batteryLevel;
  final String arrivalStatus;
  final String arrivalTime;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(AppSpacing.xl),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          _TopRow(
            pulseScale: pulseScale,
            pulseOpacity: pulseOpacity,
            wifeName: wifeName,
          ),
          const SizedBox(height: AppSpacing.xl),
          _GradientDivider(),
          const SizedBox(height: AppSpacing.md),
          _StatusSection(
            batteryAnimation: batteryAnimation,
            wifeLocation: wifeLocation,
            batteryLevel: batteryLevel,
            arrivalStatus: arrivalStatus,
            arrivalTime: arrivalTime,
          ),
          const SizedBox(height: AppSpacing.md),
          _GradientDivider(),
          const SizedBox(height: AppSpacing.md),
          _StatusChipsRow(),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _TopRow – avatar · name · online indicator
// ─────────────────────────────────────────────────────────────────────────────
class _TopRow extends StatelessWidget {
  const _TopRow({
    required this.pulseScale,
    required this.pulseOpacity,
    required this.wifeName,
  });

  final Animation<double> pulseScale;
  final Animation<double> pulseOpacity;
  final String wifeName;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Avatar stack
        Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            // Glow
            Container(
              width: 68,
              height: 68,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppColors.primary.withValues(alpha: 0.18),
                    AppColors.primary.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
            // Gradient ring
            Container(
              width: 60,
              height: 60,
              decoration: const BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primary, AppColors.secondary],
                ),
              ),
              padding: const EdgeInsets.all(2.0),
              child: CircleAvatar(
                radius: 28,
                backgroundColor: AppColors.surfaceContainer,
                child: Text(
                  wifeName[0],
                  style: textTheme.headlineSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ),
            // Online pulse
            Positioned(
              bottom: 2,
              right: 2,
              child: _OnlinePulse(scale: pulseScale, opacity: pulseOpacity),
            ),
          ],
        ),
        const SizedBox(width: AppSpacing.md),

        // Name + online status
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                wifeName,
                style: textTheme.titleLarge?.copyWith(
                  color: colors.onSurface,
                  letterSpacing: -0.3,
                ),
              ),
              const SizedBox(height: 3),
              Row(
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF4ADE80),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF4ADE80).withValues(alpha: 0.5),
                          blurRadius: 6,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Online',
                    style: textTheme.labelMedium?.copyWith(
                      color: const Color(0xFF4ADE80),
                      letterSpacing: 0.3,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }
}



// ─────────────────────────────────────────────────────────────────────────────
// _OnlinePulse
// ─────────────────────────────────────────────────────────────────────────────
class _OnlinePulse extends StatelessWidget {
  const _OnlinePulse({required this.scale, required this.opacity});

  final Animation<double> scale;
  final Animation<double> opacity;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 16,
      height: 16,
      child: AnimatedBuilder(
        animation: scale,
        builder: (context, _) {
          return Stack(
            alignment: Alignment.center,
            children: [
              Opacity(
                opacity: opacity.value.clamp(0.0, 1.0),
                child: Transform.scale(
                  scale: scale.value,
                  child: Container(
                    width: 10,
                    height: 10,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFF4ADE80).withValues(alpha: 0.45),
                    ),
                  ),
                ),
              ),
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF4ADE80),
                  border: Border.all(
                    color: AppColors.surfaceContainer,
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: const Color(0xFF4ADE80).withValues(alpha: 0.6),
                      blurRadius: 6,
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _GradientDivider
// ─────────────────────────────────────────────────────────────────────────────
class _GradientDivider extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      height: 1,
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Colors.transparent,
            AppColors.outline.withValues(alpha: 0.28),
            Colors.transparent,
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatusSection – location · arrival · battery
// ─────────────────────────────────────────────────────────────────────────────
class _StatusSection extends StatelessWidget {
  const _StatusSection({
    required this.batteryAnimation,
    required this.wifeLocation,
    required this.batteryLevel,
    required this.arrivalStatus,
    required this.arrivalTime,
  });

  final Animation<double> batteryAnimation;
  final String wifeLocation;
  final double batteryLevel;
  final String arrivalStatus;
  final String arrivalTime;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Current location
        _StatusRow(
          icon: Icons.location_on_outlined,
          label: 'Location',
          value: wifeLocation,
        ),
        const SizedBox(height: AppSpacing.sm),

        // Arrival status
        _ArrivalRow(
          status: arrivalStatus,
          time: arrivalTime,
        ),
        const SizedBox(height: AppSpacing.sm),

        // Battery
        _BatteryRow(
          batteryAnimation: batteryAnimation,
          batteryLevel: batteryLevel,
        ),
      ],
    );
  }
}

class _StatusRow extends StatelessWidget {
  const _StatusRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            borderRadius: AppBorderRadius.small,
            color: colors.primary.withValues(alpha: 0.10),
          ),
          child: Icon(icon, size: 18, color: colors.primary),
        ),
        const SizedBox(width: AppSpacing.sm),
        Text(
          label,
          style: textTheme.bodyMedium?.copyWith(
            color: AppColors.outline,
            letterSpacing: 0.1,
          ),
        ),
        const Spacer(),
        Text(
          value,
          style: textTheme.bodyMedium?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _ArrivalRow extends StatelessWidget {
  const _ArrivalRow({required this.status, required this.time});

  final String status;
  final String time;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return Row(
      children: [
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            borderRadius: AppBorderRadius.small,
            color: const Color(0xFF4ADE80).withValues(alpha: 0.10),
          ),
          child: const Icon(
            Icons.home_rounded,
            size: 18,
            color: Color(0xFF4ADE80),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                status,
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Text(
                time,
                style: textTheme.bodySmall?.copyWith(
                  color: AppColors.outline,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BatteryRow extends StatelessWidget {
  const _BatteryRow({
    required this.batteryAnimation,
    required this.batteryLevel,
  });

  final Animation<double> batteryAnimation;
  final double batteryLevel;

  Color _batteryColor(double level) {
    if (level >= 0.6) return const Color(0xFF4ADE80);
    if (level >= 0.25) return const Color(0xFFFBBF24);
    return const Color(0xFFF87171);
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;
    final batteryColor = _batteryColor(batteryLevel);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                borderRadius: AppBorderRadius.small,
                color: batteryColor.withValues(alpha: 0.10),
              ),
              child: Icon(
                Icons.battery_5_bar_rounded,
                size: 18,
                color: batteryColor,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Text(
              'Battery',
              style: textTheme.bodyMedium?.copyWith(
                color: AppColors.outline,
                letterSpacing: 0.1,
              ),
            ),
            const Spacer(),
            AnimatedBuilder(
              animation: batteryAnimation,
              builder: (context, _) {
                final displayPct =
                    (batteryAnimation.value * batteryLevel * 100).round();
                return Text(
                  '$displayPct%',
                  style: textTheme.bodyMedium?.copyWith(
                    color: batteryColor,
                    fontWeight: FontWeight.w700,
                  ),
                );
              },
            ),
          ],
        ),
        const SizedBox(height: AppSpacing.xs),
        Padding(
          padding: const EdgeInsets.only(left: 46),
          child: ClipRRect(
            borderRadius: AppBorderRadius.pill,
            child: AnimatedBuilder(
              animation: batteryAnimation,
              builder: (context, _) {
                return LinearProgressIndicator(
                  value: batteryAnimation.value * batteryLevel,
                  minHeight: 5,
                  backgroundColor: colors.primary.withValues(alpha: 0.10),
                  valueColor: AlwaysStoppedAnimation<Color>(batteryColor),
                );
              },
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _StatusChipsRow – Online · Charging · GPS Active
// ─────────────────────────────────────────────────────────────────────────────
class _StatusChipsRow extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _StatusChip(
          label: 'Online',
          icon: Icons.wifi_rounded,
          color: const Color(0xFF4ADE80),
        ),
        const SizedBox(width: AppSpacing.xs),
        _StatusChip(
          label: 'Charging',
          icon: Icons.bolt_rounded,
          color: const Color(0xFFFBBF24),
        ),
        const SizedBox(width: AppSpacing.xs),
        _StatusChip(
          label: 'GPS Active',
          icon: Icons.gps_fixed_rounded,
          color: AppColors.primary,
        ),
      ],
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.icon,
    required this.color,
  });

  final String label;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        borderRadius: AppBorderRadius.pill,
        color: color.withValues(alpha: 0.10),
        border: Border.all(
          color: color.withValues(alpha: 0.30),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Text(
            label,
            style: context.textTheme.labelSmall?.copyWith(
              color: color,
              fontWeight: FontWeight.w600,
              letterSpacing: 0.3,
            ),
          ),
        ],
      ),
    );
  }
}