import 'package:flutter/material.dart';

import '../theme/theme.dart';

enum GuardianButtonVariant { filled, tonal, outlined, text }

class GuardianButton extends StatelessWidget {
  const GuardianButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = GuardianButtonVariant.filled,
    this.isLoading = false,
    this.expanded = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final GuardianButtonVariant variant;
  final bool isLoading;
  final bool expanded;

  @override
  Widget build(BuildContext context) {
    final bool enabled = onPressed != null && !isLoading;
    final Widget child = _ButtonContent(label: label, icon: icon, isLoading: isLoading);

    final Widget button = switch (variant) {
      GuardianButtonVariant.filled => FilledButton(
        onPressed: enabled ? onPressed : null,
        child: child,
      ),
      GuardianButtonVariant.tonal => FilledButton.tonal(
        onPressed: enabled ? onPressed : null,
        child: child,
      ),
      GuardianButtonVariant.outlined => OutlinedButton(
        onPressed: enabled ? onPressed : null,
        child: child,
      ),
      GuardianButtonVariant.text => TextButton(
        onPressed: enabled ? onPressed : null,
        child: child,
      ),
    };

    if (expanded) {
      return SizedBox(width: double.infinity, child: button);
    }

    return button;
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.icon,
    required this.isLoading,
  });

  final String label;
  final Widget? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    if (isLoading) {
      return const SizedBox(
        width: 20,
        height: 20,
        child: CircularProgressIndicator(strokeWidth: 2.2),
      );
    }

    return Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: <Widget>[
        if (icon != null) ...<Widget>[
          icon!,
          AppSpacing.xs.hSpace,
        ],
        Text(label),
      ],
    );
  }
}
