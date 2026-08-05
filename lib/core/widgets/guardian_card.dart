import 'package:flutter/material.dart';

import '../theme/theme.dart';

class GuardianCard extends StatelessWidget {
  const GuardianCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(AppSpacing.md),
    this.margin,
    this.onTap,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget content = Padding(
      padding: padding,
      child: child,
    );

    return Card(
      margin: margin,
      child: InkWell(
        onTap: onTap,
        borderRadius: AppBorderRadius.large,
        child: content,
      ),
    );
  }
}
