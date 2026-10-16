import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/constants/guardian_icons.dart';
import '../../../../core/widgets/guardian_icon.dart';
import '../../../../core/theme/theme.dart';
import '../../../auth/providers/auth_providers.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GuardianHeader — Top of the Guardian and Protected Person home screens.
// One quiet brand line (shield + "Guardian" + date), then the greeting.
// No status here: a status shown without real data would be a false signal.
// ─────────────────────────────────────────────────────────────────────────────
class GuardianHeader extends ConsumerWidget {
  const GuardianHeader({super.key, this.trailing});

  /// Optional action aligned to the top right (e.g. a Settings button).
  final Widget? trailing;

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
    // Non-breaking space: month and day stay together when the line wraps.
    return '${weekdays[now.weekday - 1]}, ${months[now.month - 1]} ${now.day}';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = context.textTheme;
    final displayName = ref.watch(currentUserDisplayNameProvider);
    final TextStyle? brandStyle = textTheme.labelMedium?.copyWith(
      color: AppColors.textSecondary,
      letterSpacing: 0.3,
    );
    // Height of one line of the brand text, so the shield sits on the first
    // line when the text wraps at large sizes.
    final double brandLine = MediaQuery.textScalerOf(context)
            .scale(brandStyle?.fontSize ?? 12) *
        (brandStyle?.height ?? 1.35);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Brand line: shield + Guardian + date
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    height: brandLine < 16 ? 16 : brandLine,
                    child: const Center(
                      child: ExcludeSemantics(
                        child: GuardianIcon(
                          outlineAsset: GuardianIcons.home,
                          filledAsset: GuardianIcons.homeFilled,
                          isSelected: false,
                          color: AppColors.textPrimary,
                          size: 16,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      'Guardian · ${_formattedDate()}',
                      style: brandStyle,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xs),
              Semantics(
                header: true,
                child: Text(
                  displayName == null
                      ? _greeting()
                      : '${_greeting()}, $displayName',
                  style: textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.5,
                  ),
                ),
              ),
            ],
          ),
        ),
        ?trailing,
      ],
    );
  }
}
