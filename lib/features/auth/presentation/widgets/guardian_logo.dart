import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/guardian_shield.dart';

/// Guardian mark: the filled Guardian shield (the same shield used on the
/// splash and the Home header), solid in Guardian blue. No tile, gradient or
/// glow.
///
/// Decorative: it is always shown next to the "Guardian" wordmark, which
/// carries the name for screen readers.
class GuardianLogo extends StatelessWidget {
  const GuardianLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) {
    return GuardianShield(filled: true, color: AppColors.primary, size: size);
  }
}
