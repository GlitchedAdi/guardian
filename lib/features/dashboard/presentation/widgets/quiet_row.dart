import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/focus_ring.dart';

/// A whole-width line that leads somewhere, without the weight of a button.
/// Used for the actions inside an opened card and for the way to the other
/// home.
class QuietRow extends StatelessWidget {
  const QuietRow({
    super.key,
    required this.title,
    required this.icon,
    required this.onTap,
    this.detail,
    this.inset = AppSpacing.lg,
  });

  final String title;
  final String? detail;
  final IconData icon;
  final VoidCallback onTap;

  /// Space on both sides. Zero lines it up with the words of a card it is in.
  final double inset;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: FocusRing(
          child: Material(
            type: MaterialType.transparency,
            child: InkWell(
              borderRadius: AppBorderRadius.control,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 52),
                child: Padding(
                  padding: EdgeInsets.symmetric(horizontal: inset, vertical: AppSpacing.xs),
                  child: Row(
                    children: <Widget>[
                      ExcludeSemantics(child: Icon(icon, size: 22)),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(title, style: textTheme.bodyLarge),
                            if (detail != null)
                              Text(
                                detail!,
                                style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                              ),
                          ],
                        ),
                      ),
                      const ExcludeSemantics(
                        child: Icon(Icons.chevron_right_rounded, size: 24, color: AppColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
