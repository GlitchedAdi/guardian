import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../models/relationship_role.dart';

/// Shared frame for the family invitation screens: a back button that is
/// 48dp on every platform, a titled heading and one readable centred column
/// that scrolls at large text. Night Watch, no new visual language.
class FamilyPage extends StatelessWidget {
  const FamilyPage({
    super.key,
    required this.title,
    required this.children,
    this.intro,
  });

  static const double maxContentWidth = 560;

  final String title;
  final String? intro;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    // 48dp controls on every platform (desktop's compact density would
    // shrink buttons and chips to 40).
    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: Scaffold(
        appBar: AppBar(
          leading: BackButton(
            style: IconButton.styleFrom(
              minimumSize: const Size(48, 48),
              visualDensity: VisualDensity.standard,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Align(
            alignment: Alignment.topCenter,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: maxContentWidth),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.xl,
                  AppSpacing.xs,
                  AppSpacing.xl,
                  AppSpacing.xxl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Semantics(
                      header: true,
                      child: Text(title, style: textTheme.headlineSmall),
                    ),
                    if (intro != null) ...<Widget>[
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        intro!,
                        style: textTheme.bodyLarge?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ],
                    const SizedBox(height: AppSpacing.xl),
                    ...children,
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A short status or error line that screen readers announce when it
/// appears. Text and icon together, never colour alone.
class FamilyNotice extends StatelessWidget {
  const FamilyNotice({
    super.key,
    required this.message,
    this.icon = Icons.info_outline_rounded,
    this.isError = false,
  });

  final String message;
  final IconData icon;
  final bool isError;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      liveRegion: true,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.sm,
        ),
        decoration: BoxDecoration(
          color: AppColors.surfaceContainer,
          borderRadius: AppBorderRadius.control,
          border: Border.all(
            color: isError ? AppColors.error : AppColors.borderDefault,
          ),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            ExcludeSemantics(
              child: Icon(
                isError ? Icons.error_outline_rounded : icon,
                size: 20,
                color: isError ? AppColors.error : AppColors.textSecondary,
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(message, style: context.textTheme.bodyLarge)),
          ],
        ),
      ),
    );
  }
}

/// Shown beside a button's label while its request runs: the label stays,
/// so the button keeps its name for screen readers (as in Auth).
Widget? busyIndicator(bool busy) => busy
    ? const SizedBox(
        width: 18,
        height: 18,
        child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.textSecondary),
      )
    : null;

/// Human labels for the relationship-type choices.
String relationshipRoleLabel(RelationshipRole role) => switch (role) {
  RelationshipRole.spouse => 'Spouse',
  RelationshipRole.child => 'Child',
  RelationshipRole.parent => 'Parent',
  RelationshipRole.sibling => 'Sibling',
  RelationshipRole.friend => 'Friend',
  RelationshipRole.other => 'Other',
};
