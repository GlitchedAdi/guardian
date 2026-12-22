import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../models/relationship_role.dart';

/// Shared frame for the family screens: a back button that is 48dp on every
/// platform, a large heading and one readable centred column that scrolls at
/// large text. Pass [header] when the heading is a person rather than a title,
/// and [footer] for the actions: they sit at the bottom, within reach of a
/// thumb, and scroll below the content when it doesn't fit.
class FamilyPage extends StatelessWidget {
  const FamilyPage({
    super.key,
    required this.title,
    required this.children,
    this.intro,
    this.header,
    this.footer,
  });

  static const double maxContentWidth = 560;

  final String title;
  final String? intro;

  /// Leads instead of the heading; [title] then moves up beside the back button.
  final Widget? header;
  final List<Widget> children;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    final Widget content = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (header != null)
          header!
        else
          Semantics(
            header: true,
            // Already large: growing it further leaves no room for the rest.
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: Text(title, style: textTheme.headlineMedium),
            ),
          ),
        if (intro != null) ...<Widget>[
          const SizedBox(height: AppSpacing.xs),
          Text(
            breakableEmail(intro!),
            semanticsLabel: intro,
            style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
          ),
        ],
        const SizedBox(height: AppSpacing.xl),
        ...children,
      ],
    );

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
          title: header == null
              ? null
              : Text(title, style: textTheme.titleMedium?.copyWith(color: AppColors.textSecondary)),
        ),
        body: SafeArea(
          top: false,
          child: LayoutBuilder(
            builder: (BuildContext context, BoxConstraints box) {
              final EdgeInsets padding = EdgeInsets.fromLTRB(
                AppSpacing.xl,
                // A person's avatar needs room for its pulse.
                header == null ? AppSpacing.xs : AppSpacing.md,
                AppSpacing.xl,
                AppSpacing.xl,
              );
              // On a wide, tall window the actions stay with the content.
              final double fill = box.maxWidth > maxContentWidth ? 0 : box.maxHeight - padding.vertical;
              return Align(
                alignment: Alignment.topCenter,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: maxContentWidth),
                  child: SingleChildScrollView(
                    padding: padding,
                    // The same shape with or without a footer, so a heading
                    // keeps its state (its pulse) when the actions go away.
                    child: ConstrainedBox(
                      constraints: BoxConstraints(minHeight: fill < 0 ? 0 : fill),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: <Widget>[
                          content,
                          if (footer != null)
                            Padding(
                              padding: const EdgeInsets.only(top: AppSpacing.xl),
                              child: footer,
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A person as the dominant thing on a page: who they are, large, then what
/// they are to you. One sentence for a screen reader.
class PersonHeading extends StatelessWidget {
  const PersonHeading({
    super.key,
    required this.name,
    this.avatarName,
    this.details = const <String>[],
    this.pulse,
  });

  final String name;

  /// The name to take an initial from; without one the avatar shows a person.
  final String? avatarName;
  final List<String> details;

  /// The trigger of a [SuccessPulse] on the avatar.
  final Object? pulse;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    return MergeSemantics(
      child: Semantics(
        header: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            SuccessPulse(
              trigger: pulse,
              borderRadius: AppBorderRadius.pill,
              child: PersonAvatar(name: avatarName, size: PersonAvatar.hero),
            ),
            const SizedBox(height: AppSpacing.lg),
            // Already large: growing it further only breaks names mid-word.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: Text(breakableEmail(name), semanticsLabel: name, style: textTheme.headlineLarge),
            ),
            for (final String line in details) ...<Widget>[
              const SizedBox(height: AppSpacing.xxs),
              Text(
                breakableEmail(line),
                semanticsLabel: line,
                style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ],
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

/// [text], where an email address may wrap after "@" and the dots before it,
/// rather than in the middle of a word.
String breakableEmail(String text) =>
    text.replaceAllMapped(RegExp(r'@|\.(?=\S*@)'), (Match m) => '${m[0]}\u200B');

/// Trimmed [text], or null when there is nothing in it.
String? nonEmptyText(String? text) {
  final String? t = text?.trim();
  return (t == null || t.isEmpty) ? null : t;
}
