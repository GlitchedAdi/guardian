import 'package:flutter/material.dart';

import '../../../../../core/widgets/widgets.dart';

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
    return GuardianButton(
      label: label,
      onPressed: onPressed,
      icon: icon,
      isLoading: isLoading,
      expanded: true,
    );
  }
}