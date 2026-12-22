import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'guardian_button.dart';

/// Honest "nothing here" or "not available yet" state.
///
/// Only pass an action when the action really exists. [compact] renders a
/// left-aligned row for use inside a section instead of a centred block, with
/// its action full width below.
///
/// [glyph] replaces [icon] when the state is a Guardian concept, e.g.
/// `GuardianShield()` for "no one connected yet". It takes the icon's size and
/// colour from the surrounding [IconTheme].
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.title,
    this.message,
    this.icon = Icons.inbox_rounded,
    this.glyph,
    this.actionLabel,
    this.onAction,
    this.compact = false,
  });

  final String title;
  final String? message;
  final IconData icon;
  final Widget? glyph;
  final String? actionLabel;
  final VoidCallback? onAction;
  final bool compact;

  /// Decorative: the title and message carry the meaning.
  Widget _leading(double size) => IconTheme(
        data: IconThemeData(size: size, color: AppColors.textSecondary),
        child: glyph ?? Icon(icon),
      );

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final Widget messageText = Text(
      message ?? '',
      style: (compact ? textTheme.bodyMedium : textTheme.bodyLarge)?.copyWith(color: AppColors.textSecondary),
      textAlign: compact ? TextAlign.start : TextAlign.center,
    );

    if (compact) {
      final Widget words = MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              ExcludeSemantics(child: _leading(24)),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(title, style: textTheme.titleSmall),
                    if (message != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xxs),
                      messageText,
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      );
      if (actionLabel == null || onAction == null) return words;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          words,
          const SizedBox(height: AppSpacing.md),
          GuardianButton(
            label: actionLabel!,
            onPressed: onAction,
            variant: GuardianButtonVariant.tonal,
            size: GuardianButtonSize.large,
            expanded: true,
          ),
        ],
      );
    }

    return Padding(
      padding: AppSpacing.xl.allInsets,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ExcludeSemantics(child: _leading(32)),
            AppSpacing.md.vSpace,
            Text(
              title,
              style: textTheme.titleLarge,
              textAlign: TextAlign.center,
            ),
            if (message != null) ...<Widget>[
              AppSpacing.xs.vSpace,
              messageText,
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
      ),
    );
  }
}
