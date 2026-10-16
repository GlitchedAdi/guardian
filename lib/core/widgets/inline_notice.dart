import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// A short, honest note about the state of a feature, shown in place.
class InlineNotice extends StatelessWidget {
  const InlineNotice({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.iconColor = AppColors.textSecondary,
  });

  final String message;
  final IconData icon;
  final Color iconColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      decoration: BoxDecoration(
        color: AppColors.surfaceContainer,
        borderRadius: AppBorderRadius.control,
        border: Border.all(color: AppColors.borderDefault),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          ExcludeSemantics(child: Icon(icon, size: 20, color: iconColor)),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(message, style: context.textTheme.bodyLarge),
          ),
        ],
      ),
    );
  }
}
