import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/guardian_icons.dart';
import '../../../../core/widgets/guardian_icon.dart';
import '../../../../core/theme/theme.dart';
import '../../../auth/providers/auth_providers.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GuardianHeader — Locked design for Guardian Home Screen.
// Top Left: Shield logo + "Guardian" + Current Date + Greeting.
// Top Right: Protected Status Chip.
// No settings button, no placeholder icon, no emojis, minimal spacing.
// ─────────────────────────────────────────────────────────────────────────────
class GuardianHeader extends ConsumerWidget {
  const GuardianHeader({super.key});

  String _greeting() {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Good Morning';
    if (hour >= 12 && hour < 17) return 'Good Afternoon';
    if (hour >= 17 && hour < 21) return 'Good Evening';
    return 'Good Night';
  }

  String _formattedDate() {
    final now = DateTime.now();
    const weekdays = [
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday'
    ];
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    return '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = context.textTheme;
    final colors = context.colors;
    final displayName = ref.watch(currentUserDisplayNameProvider);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Guardian Brand Row: Shield asset + Guardian + Date
              Row(
                children: [
                  const GuardianIcon(
                    outlineAsset: GuardianIcons.home,
                    filledAsset: GuardianIcons.homeFilled,
                    isSelected: false,
                    size: 18,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Text(
                    'Guardian',
                    style: textTheme.labelMedium?.copyWith(
                      color: AppColors.outline,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Container(
                    width: 3,
                    height: 3,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.outline.withValues(alpha: 0.5),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    _formattedDate(),
                    style: textTheme.labelSmall?.copyWith(
                      color: AppColors.outline.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Text(
                displayName == null
                    ? _greeting()
                    : '${_greeting()}, $displayName',
                style: textTheme.headlineSmall?.copyWith(
                  color: colors.onSurface,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.5,
                ),
              ),
            ],
          ),
        ),

        // Protected status chip
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.sm + 2,
            vertical: AppSpacing.xxs + 2,
          ),
          decoration: BoxDecoration(
            borderRadius: AppBorderRadius.pill,
            color: const Color(0xFF4ADE80).withValues(alpha: 0.10),
            border: Border.all(
              color: const Color(0xFF4ADE80).withValues(alpha: 0.30),
              width: 1,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFF4ADE80),
                  boxShadow: [
                    BoxShadow(
                      color: Color(0xFF4ADE80),
                      blurRadius: 4,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Text(
                'Protected',
                style: textTheme.labelSmall?.copyWith(
                  color: const Color(0xFF4ADE80),
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}