import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';

class GuardianLogo extends StatelessWidget {
  const GuardianLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    final double iconSize = size * 0.52;

    return Semantics(
      label: 'Guardian logo',
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: <Color>[
              AppColors.primary.withValues(alpha: 0.95),
              AppColors.secondary.withValues(alpha: 0.86),
            ],
          ),
          borderRadius: AppBorderRadius.extraLarge,
          border: Border.all(
            color: Colors.white.withValues(alpha: 0.12),
            width: 1,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.22),
              blurRadius: 32,
              offset: const Offset(0, 18),
            ),
          ],
        ),
        child: Center(
          child: Icon(
            Icons.shield_rounded,
            size: iconSize,
            color: AppColors.onPrimary,
          ),
        ),
      ),
    );
  }
}