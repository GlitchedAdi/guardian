import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'guardian_button.dart';

class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.inbox_rounded,
    this.actionLabel,
    this.onAction,
  });

  final String title;
  final String? message;
  final IconData icon;
  final String? actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: AppSpacing.xl.allInsets,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            icon,
            size: 40,
            color: context.colors.onSurface.withValues(alpha: 0.72),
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
                color: context.colors.onSurface.withValues(alpha: 0.75),
              ),
              textAlign: TextAlign.center,
            ),
          ],
          if (actionLabel != null && onAction != null) ...<Widget>[
            AppSpacing.lg.vSpace,
            GuardianButton(
              label: actionLabel!,
              onPressed: onAction,
              variant: GuardianButtonVariant.tonal,
            ),
          ],
        ],
      ),
    );
  }
}
