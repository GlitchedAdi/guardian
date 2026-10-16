import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../constants/guardian_icons.dart';
import '../theme/theme.dart';

/// The Guardian shield glyph: the one custom glyph in Guardian's icon
/// language. Everything that is not a Guardian concept (actions, data such
/// as location or battery, emergency) keeps its Material icon.
///
/// Drawn from the existing shield assets (the Halo's home glyph), so the
/// silhouette is the same everywhere it appears. Weights follow the Halo:
///
/// * outline: quiet or inactive states, e.g. "no one connected yet"
/// * [filled]: Guardian identity, e.g. the brand mark
///
/// The shield fills a 24 grid like a Material icon, so it sits at the same
/// optical size and can take an Icon's place. Size and colour default to the
/// surrounding [IconTheme], as an [Icon] would.
///
/// Decorative by default (excluded from semantics), because it usually sits
/// next to text that already says what it means. Pass [semanticLabel] only
/// when the shield alone carries meaning.
class GuardianShield extends StatelessWidget {
  const GuardianShield({
    super.key,
    this.size,
    this.color,
    this.filled = false,
    this.semanticLabel,
  });

  final double? size;
  final Color? color;
  final bool filled;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final IconThemeData iconTheme = IconTheme.of(context);
    final double side = size ?? iconTheme.size ?? 24;
    final Color tint = color ?? iconTheme.color ?? AppColors.textPrimary;

    final Widget glyph = SizedBox.square(
      dimension: side,
      child: SvgPicture.asset(
        filled ? GuardianIcons.homeFilled : GuardianIcons.home,
        fit: BoxFit.contain,
        colorFilter: ColorFilter.mode(tint, BlendMode.srcIn),
        excludeFromSemantics: true,
      ),
    );

    if (semanticLabel == null) return ExcludeSemantics(child: glyph);
    return Semantics(label: semanticLabel, image: true, child: glyph);
  }
}
