import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Circular avatar showing a name's initial, or a person glyph when no name
/// is known. Decorative: the name next to it carries the meaning.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, this.name, this.size = 48});

  final String? name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final String? initial = (name != null && name!.trim().isNotEmpty)
        ? name!.trim()[0].toUpperCase()
        : null;

    return ExcludeSemantics(
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: AppColors.surfaceContainerHigh,
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: initial != null
            ? Text(
                initial,
                style: context.textTheme.titleMedium?.copyWith(
                  color: AppColors.primary,
                  fontWeight: FontWeight.w700,
                ),
              )
            : Icon(
                Icons.person_rounded,
                size: size * 0.5,
                color: AppColors.primary,
              ),
      ),
    );
  }
}
