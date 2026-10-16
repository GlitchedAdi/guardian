import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/guardian_icons.dart';
import '../../../core/theme/theme.dart';
import '../../../core/widgets/guardian_icon.dart';
import '../../../core/widgets/widgets.dart';
import '../../dashboard/presentation/widgets/_settings_bottom_sheet.dart';
import '../../dashboard/presentation/widgets/guardian_header.dart';
import '../../family/models/models.dart';
import '../../family/providers/family_providers.dart';
import '../../location/models/location_models.dart';
import '../../location/presentation/location_text.dart';
import '../../location/presentation/protected_location_control.dart';
import '../../location/providers/location_providers.dart';

// ─────────────────────────────────────────────────────────────────────────────
// ProtectedHomeScreen — Protected Person experience (consent-first).
// Order: who protects you → what the relationship is → what your guardian can
// see → what you can control.
//
// Data actually used (existing providers only):
// • myGuardianRelationshipProvider: guardianUid, protectedPersonUid,
//   initiatedBy, acceptedAt, and the guardian's own identity projection
//   (guardianDisplayName, guardianEmail). `role` is not shown: its direction is
//   ambiguous from this side ("child" of whom?).
// The guardian's users/{uid} profile is never read: the participant-only
// relationship document is the privacy boundary for family identity.
// Location (Phase 13): shared only when this person turns it on (consent on
// the relationship's location document); battery and activity are not
// supported, so they are stated as not shared. Nothing here is live: every
// location shown carries its age.
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedHomeScreen extends StatelessWidget {
  const ProtectedHomeScreen({super.key});

  static const double _maxContentWidth = 640;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: _maxContentWidth),
            child: SizedBox(
              width: double.infinity,
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: RevealSequence(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppSpacing.xxl),
                      child: GuardianHeader(
                        trailing: IconButton(
                          tooltip: 'Settings',
                          onPressed: () => showSettingsSheet(context),
                          // Decorative: the tooltip already names the button.
                          icon: const ExcludeSemantics(
                            child: GuardianIcon(
                              outlineAsset: GuardianIcons.settings,
                              filledAsset: GuardianIcons.settingsFilled,
                              color: AppColors.textSecondary,
                              size: 24,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(bottom: AppSpacing.xxl),
                      child: _GuardianSection(),
                    ),
                    const Padding(
                      padding: EdgeInsets.only(bottom: AppSpacing.xxl),
                      child: _SharingSection(),
                    ),
                    const _ControlsSection(),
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

// ── 1. Protected by ──────────────────────────────────────────────────────────
class _GuardianSection extends ConsumerWidget {
  const _GuardianSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final relationship = ref.watch(myGuardianRelationshipProvider);

    final (String stateKey, Widget content) = relationship.when(
      loading: () => ('loading', const _GuardianCardSkeleton()),
      error: (_, _) => (
        'error',
        ErrorState(
          title: 'Couldn\'t load your guardian',
          message: 'Check your connection and try again.',
          onRetry: () => ref.invalidate(myGuardianRelationshipProvider),
        ),
      ),
      data: (GuardianRelationship? value) => value == null
          ? (
              'empty',
              const EmptyState(
                compact: true,
                glyph: GuardianShield(),
                title: 'No guardian connected yet',
                message:
                    'When a guardian is connected to you, their details will '
                    'appear here.',
              ),
            )
          : ('data', _GuardianCard(relationship: value)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Protected by'),
        const SizedBox(height: AppSpacing.sm),
        StateCrossFade(stateKey: stateKey, child: content),
      ],
    );
  }
}

class _GuardianCard extends ConsumerWidget {
  const _GuardianCard({required this.relationship});

  final GuardianRelationship relationship;

  static String? _nonEmpty(String? s) {
    final String? t = s?.trim();
    return (t == null || t.isEmpty) ? null : t;
  }

  /// Who sent the request, from the real initiatedBy field. Null when it
  /// matches neither person (e.g. created by an admin).
  String? get _initiatedLine {
    if (relationship.initiatedBy == relationship.guardianUid) {
      return 'Request sent by your guardian';
    }
    if (relationship.initiatedBy == relationship.protectedPersonUid) {
      return 'Request sent by you';
    }
    return null;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = context.textTheme;
    // The location they chose to share with you, if any (always with its age).
    final SharedLocation? shared =
        ref.watch(guardianSharedLocationProvider(relationship.id)).value;
    final DateTime now = ref.watch(locationClockProvider)();

    // Identity from the guardian's own projection on the relationship, most
    // specific real value first; never invented. Older relationships without
    // it fall back to "Your guardian" (the relationship itself is still real).
    final String? name = _nonEmpty(relationship.guardianDisplayName);
    final String? email = _nonEmpty(relationship.guardianEmail);
    final String title = name ?? email ?? 'Your guardian';
    final DateTime? since = relationship.acceptedAt;
    final String? initiated = _initiatedLine;

    final TextStyle? meta =
        textTheme.bodySmall?.copyWith(color: AppColors.textSecondary);

    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppBorderRadius.card,
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            PersonAvatar(name: name),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Identity wraps in full at large text; never cut short.
                  Text(title, style: textTheme.titleLarge),
                  // Email as a second identity line only when a name is shown.
                  if (name != null && email != null)
                    Text(email, style: meta),
                  const SizedBox(height: AppSpacing.sm),
                  // Consent state of the relationship (accepted), not presence.
                  const StatusPill(
                    label: 'Accepted',
                    icon: Icons.how_to_reg_outlined,
                  ),
                  if (since != null || initiated != null)
                    const SizedBox(height: AppSpacing.sm),
                  if (since != null)
                    Text(
                      'Connected since ${DateFormat.yMMMd().format(since)}',
                      style: meta,
                    ),
                  if (initiated != null) Text(initiated, style: meta),
                  if (shared != null) ...[
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      'Shared their location ${LocationText.age(shared.recordedAt, now)}: '
                      '${LocationText.place(shared)}',
                      style: textTheme.bodyMedium,
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuardianCardSkeleton extends StatelessWidget {
  const _GuardianCardSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.lg),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: AppBorderRadius.card,
          border: Border.all(color: AppColors.borderSubtle),
        ),
        child: const Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Skeleton(width: 48, height: 48, borderRadius: AppBorderRadius.pill),
            SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Skeleton(width: 140, height: 22),
                  SizedBox(height: AppSpacing.sm),
                  Skeleton(width: 100, height: 26, borderRadius: AppBorderRadius.pill),
                  SizedBox(height: AppSpacing.sm),
                  Skeleton(width: 170, height: 14),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── 2. What your guardian can see (central) ──────────────────────────────────
class _SharingSection extends ConsumerWidget {
  const _SharingSection();

  /// Scoped to what Guardian shows.
  static const String connectedStatement =
      'In Guardian, your guardian sees only that you\'re connected and since '
      'when.';
  static const String connectedSharingStatement =
      'In Guardian, your guardian sees that you\'re connected, since when, and '
      'the latest location you share, with its time.';
  static const String notConnectedStatement =
      'You\'re not connected to a guardian, so there\'s nothing for a guardian '
      'to see.';
  static const String notSupportedNote =
      'Guardian doesn\'t support sharing battery or activity yet.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = context.textTheme;
    final relationship = ref.watch(myGuardianRelationshipProvider);

    // Location counts as shared only when this person's sharing is on.
    final GuardianRelationship? connected = relationship.value;
    final bool sharing = connected != null &&
        ref.watch(protectedPersonShareProvider(connected.id)).value != null;

    // Only make a statement when the relationship state is actually known.
    final String? statement = relationship.whenOrNull(
      data: (GuardianRelationship? r) => r == null
          ? notConnectedStatement
          : (sharing ? connectedSharingStatement : connectedStatement),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'What your guardian can see'),
        const SizedBox(height: AppSpacing.sm),
        Container(
          padding: const EdgeInsets.all(AppSpacing.lg),
          decoration: const BoxDecoration(
            color: AppColors.surface,
            borderRadius: AppBorderRadius.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              StateCrossFade(
                stateKey: statement ?? 'unknown',
                child: statement == null
                    ? const SizedBox.shrink()
                    : Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.md),
                        child: Text(statement, style: textTheme.bodyLarge),
                      ),
              ),
              DetailRow(
                icon: Icons.place_outlined,
                label: 'Location',
                value: sharing ? 'Shared' : 'Not shared',
                muted: !sharing,
              ),
              const DetailRow(
                icon: Icons.battery_unknown_rounded,
                label: 'Battery',
                value: 'Not shared',
                muted: true,
              ),
              const DetailRow(
                icon: Icons.history_rounded,
                label: 'Activity',
                value: 'Not shared',
                muted: true,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                notSupportedNote,
                style: textTheme.bodyMedium?.copyWith(
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ── 3. Your controls ─────────────────────────────────────────────────────────
class _ControlsSection extends ConsumerWidget {
  const _ControlsSection();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GuardianRelationship? connected = ref.watch(myGuardianRelationshipProvider).value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionHeader(title: 'Your controls'),
        const SizedBox(height: AppSpacing.sm),
        if (connected == null)
          const EmptyState(
            compact: true,
            icon: Icons.tune_rounded,
            title: 'Nothing to switch on or off yet',
            message:
                'There are no sharing controls while nothing is shared. Changing '
                'or ending this connection isn\'t available in the app yet.',
          )
        else ...[
          // Sends location while sharing is on and Guardian is open here.
          ProtectedLocationRunner(
            key: ValueKey<String>('runner-${connected.id}'),
            relationshipId: connected.id,
          ),
          ProtectedLocationControl(
            key: ValueKey<String>('control-${connected.id}'),
            relationshipId: connected.id,
          ),
          const SizedBox(height: AppSpacing.md),
          Text(
            'Changing or ending this connection isn\'t available in the app yet.',
            style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ],
    );
  }
}
