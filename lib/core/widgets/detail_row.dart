import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// One labelled fact, e.g. "Location · Not available yet".
///
/// Set [muted] when the value is a placeholder for missing data, so it never
/// reads like a live value.
class DetailRow extends StatelessWidget {
  const DetailRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.muted = false,
    this.valueColor,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool muted;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
        // Both sides are loose Flexibles (label 2 : value 3), so neither is
        // forced to fill a fixed share; whatever space they don't use goes
        // between them (spaceBetween), which keeps every value on the trailing
        // edge. Each side wraps only when its text genuinely exceeds its share.
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            // Icon + label stay together as the leading group.
            Flexible(
              flex: 2,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  ExcludeSemantics(
                    child: Icon(icon, size: 20, color: AppColors.textSecondary),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Flexible(
                    child: Text(
                      label,
                      style: textTheme.bodyMedium?.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              flex: 3,
              child: Padding(
                padding: const EdgeInsetsDirectional.only(start: AppSpacing.md),
                child: Text(
                  value,
                  textAlign: TextAlign.end,
                  // Values are primary content: Body role (16).
                  style: textTheme.bodyLarge?.copyWith(
                    color: valueColor ??
                        (muted ? AppColors.textSecondary : AppColors.textPrimary),
                    fontWeight: muted ? FontWeight.w400 : FontWeight.w600,
                    fontFeatures: AppTypography.tabularFigures,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
