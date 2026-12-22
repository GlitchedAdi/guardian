import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'guardian_button.dart';

/// Inline error shown where the content would have been.
class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.title,
    this.message,
    this.actionLabel = 'Try again',
    this.onRetry,
  });

  final String title;
  final String? message;
  final String actionLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Semantics(
      liveRegion: true,
      child: Container(
        padding: AppSpacing.md.allInsets,
        decoration: BoxDecoration(
          color: AppColors.surfaceContainer,
          borderRadius: AppBorderRadius.card,
          border: Border.all(color: AppColors.error.withValues(alpha: 0.35)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const ExcludeSemantics(
                  child: Icon(
                    Icons.error_outline_rounded,
                    size: 20,
                    color: AppColors.error,
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(child: Text(title, style: textTheme.titleSmall)),
              ],
            ),
            if (message != null) ...<Widget>[
              AppSpacing.xs.vSpace,
              Text(
                message!,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            if (onRetry != null) ...<Widget>[
              AppSpacing.md.vSpace,
              GuardianButton(
                label: actionLabel,
                onPressed: onRetry,
                variant: GuardianButtonVariant.tonal,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
