import 'package:flutter/material.dart';

import '../theme/theme.dart';

enum StatusTone { neutral, safe, caution, emergency }

/// Compact status label. Always an icon plus text, never colour alone.
///
/// Only show a status that comes from real data; when it is not known, use
/// [StatusTone.neutral] with honest wording such as "Status unknown".
class StatusPill extends StatelessWidget {
  const StatusPill({
    super.key,
    required this.label,
    required this.icon,
    this.tone = StatusTone.neutral,
  });

  final String label;
  final IconData icon;
  final StatusTone tone;

  @override
  Widget build(BuildContext context) {
    final (Color foreground, Color background, Color border) = switch (tone) {
      StatusTone.neutral => (
          AppColors.textSecondary,
          AppColors.surfaceContainerHigh,
          AppColors.borderSubtle,
        ),
      StatusTone.safe => (
          AppColors.safe,
          AppColors.safe.withValues(alpha: 0.12),
          AppColors.safe.withValues(alpha: 0.30),
        ),
      StatusTone.caution => (
          AppColors.caution,
          AppColors.caution.withValues(alpha: 0.12),
          AppColors.caution.withValues(alpha: 0.30),
        ),
      // Solid fill: red text on the dark surface would not reach 4.5:1.
      StatusTone.emergency => (
          AppColors.onEmergency,
          AppColors.emergency,
          AppColors.emergency,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm - 2,
        vertical: AppSpacing.xxs,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: AppBorderRadius.pill,
        border: Border.all(color: border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          ExcludeSemantics(child: Icon(icon, size: 16, color: foreground)),
          const SizedBox(width: AppSpacing.xxs + 2),
          // Flexible so very large text wraps inside the pill; a status is
          // never cut short.
          Flexible(
            child: Text(
              label,
              style: context.textTheme.labelMedium?.copyWith(
                color: foreground,
                letterSpacing: 0.2,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
