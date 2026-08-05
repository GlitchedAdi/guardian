import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'guardian_button.dart';

class ErrorState extends StatelessWidget {
  const ErrorState({
    super.key,
    required this.title,
    this.message,
    this.actionLabel,
    this.onRetry,
  });

  final String title;
  final String? message;
  final String? actionLabel;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppSpacing.xl.allInsets,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.error_outline_rounded,
            size: 42,
            color: context.colors.error,
          ),
          AppSpacing.md.vSpace,
          Text(
            title,
            style: context.textTheme.titleMedium,
            textAlign: TextAlign.center,
          ),
          if (message != null) ...<Widget>[
            AppSpacing.xs.vSpace,
            Text(
              message!,
              style: context.textTheme.bodyMedium?.copyWith(
                color: context.colors.onSurface.withValues(alpha: 0.78),
              ),
              textAlign: TextAlign.center,
            ),
          ],
          if (actionLabel != null && onRetry != null) ...<Widget>[
            AppSpacing.lg.vSpace,
            GuardianButton(
              label: actionLabel!,
              onPressed: onRetry,
            ),
          ],
        ],
      ),
    );
  }
}
