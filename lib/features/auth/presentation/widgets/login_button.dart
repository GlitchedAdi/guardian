import 'package:flutter/material.dart';

import '../../../../../core/theme/theme.dart';
import '../../../../../core/widgets/widgets.dart';

/// Full-width primary action for the auth forms.
///
/// While the real auth request is in flight it is disabled and shows a small
/// spinner beside its label, so the label stays visible and is still what a
/// screen reader announces. The label wraps rather than overflowing at large
/// text sizes.
class LoginButton extends StatelessWidget {
  const LoginButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final Widget? leading = isLoading
        ? const SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.textSecondary,
            ),
          )
        : icon;

    return SizedBox(
      width: double.infinity,
      child: FocusRing(
        child: FilledButton(
          // Disabled (in flight) stays readable: the label is still the
          // button's name, not a faded-out ghost.
          style: FilledButton.styleFrom(
            disabledBackgroundColor: AppColors.surfaceContainerHigh,
            disabledForegroundColor: AppColors.textSecondary,
          ),
          onPressed: isLoading ? null : onPressed,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: <Widget>[
              if (leading != null) ...<Widget>[leading, AppSpacing.xs.hSpace],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          ),
        ),
      ),
    );
  }
}
