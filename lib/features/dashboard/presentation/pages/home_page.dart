import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../alerts/alerts.dart';
import '../../../background_alerts/presentation/background_alerts_setup.dart';
import '../../../family/models/models.dart';
import '../../../family/presentation/add_family.dart';
import '../../../family/presentation/family_invitations_panel.dart';
import '../../../family/providers/family_providers.dart';
import '../../../location/models/location_models.dart';
import '../../../location/presentation/family_map.dart';
import '../../../location/presentation/family_map_screen.dart';
import '../../../location/providers/location_providers.dart';
import '../widgets/dashboard_page_frame.dart';
import '../widgets/guardian_header.dart';
import '../widgets/protected_person_card.dart';

// ─────────────────────────────────────────────────────────────────────────────
// HomePage — Guardian Home: the people this guardian looks out for.
// One person: their map and name lead, with Message under a thumb. Several: a
// map of everyone, then a card each; opening one dims the rest. Someone who
// needs help comes first and is never dimmed. That alerts can't arrive comes
// before all of it until it is fixed; everything else (invitations, their own
// guardian) is quiet and below. Sharing controls live in Settings.
// ─────────────────────────────────────────────────────────────────────────────
class HomePage extends ConsumerWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> family = ref.watch(guardianRelationshipsProvider);
    final bool nobody = family.value?.isEmpty ?? false;
    final bool someone = family.value?.isNotEmpty ?? false;

    return DashboardPageFrame(
      // 48dp controls on every platform (desktop's compact density would
      // shrink them to 40).
      child: Theme(
        data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
        child: DashboardScrollView(
          padding: DashboardLayout.scrollPadding.copyWith(top: AppSpacing.md),
          child: RevealSequence(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                // The one way to add someone: up here once there is somebody,
                // a full button below while there isn't.
                child: GuardianHeader(trailing: nobody ? null : const AddFamilyButton.icon()),
              ),
              // While something is missing, alerts don't reach them once
              // Guardian is closed, so that comes before everything else.
              if (someone)
                // One or two lines, so the person stays in view.
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: const BackgroundAlertsNotice(padding: EdgeInsets.only(bottom: AppSpacing.md)),
                )
              else
                const SizedBox.shrink(),
              const _ProtectedPeople(),
              const Padding(
                padding: EdgeInsets.only(top: AppSpacing.md),
                child: FamilyInvitationsPanel(showAdd: false),
              ),
              if (nobody)
                const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.sm),
                  child: AddFamilyButton(variant: GuardianButtonVariant.filled),
                ),
              const _YourGuardian(),
            ],
          ),
        ),
      ),
    );
  }
}

/// For someone who is also protected: the way to their own side.
class _YourGuardian extends ConsumerWidget {
  const _YourGuardian();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final GuardianRelationship? mine = ref.watch(myGuardianRelationshipProvider).value;
    if (mine == null) return const SizedBox.shrink();
    final String me = mine.protectedPersonUid;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.md),
      child: MergeSemantics(
        child: FocusRing(
          borderRadius: AppBorderRadius.card,
          child: Material(
            color: AppColors.surface,
            borderRadius: AppBorderRadius.card,
            child: InkWell(
              borderRadius: AppBorderRadius.card,
              onTap: () => context.goNamed('protected'),
              child: Semantics(
                button: true,
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Row(
                    children: <Widget>[
                      PersonAvatar(name: mine.otherPersonName(me), size: PersonAvatar.small),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text('Go to your guardian', style: context.textTheme.titleSmall),
                            Text(
                              '${mine.otherPerson(me)} looks out for you',
                              style: context.textTheme.bodyMedium
                                  ?.copyWith(color: AppColors.textSecondary),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      const Icon(Icons.chevron_right_rounded, size: 24),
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

class _ProtectedPeople extends ConsumerStatefulWidget {
  const _ProtectedPeople();

  @override
  ConsumerState<_ProtectedPeople> createState() => _ProtectedPeopleState();
}

class _ProtectedPeopleState extends ConsumerState<_ProtectedPeople> {
  String? _openId;

  void _toggle(String id, bool open) => setState(() => _openId = open ? id : null);

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<GuardianRelationship>> family = ref.watch(guardianRelationshipsProvider);
    final (String stateKey, Widget content) = family.when(
      loading: () => ('loading', const ProtectedPersonCardSkeleton()),
      error: (_, _) => (
        'error',
        ErrorState(
          title: 'Couldn\'t load protected people',
          message: 'Check your connection and try again.',
          onRetry: () => ref.invalidate(guardianRelationshipsProvider),
        ),
      ),
      data: (List<GuardianRelationship> list) => switch (list) {
        <GuardianRelationship>[] => ('empty', const _NobodyYet()),
        <GuardianRelationship>[final GuardianRelationship only] => (
            'one',
            ProtectedPersonCard(
              key: ValueKey<String>(only.id),
              relationship: only,
              alone: true,
              expanded: _openId == only.id,
              onToggle: (bool open) => _toggle(only.id, open),
            ),
          ),
        _ => ('several', _several(context, list)),
      },
    );
    return Semantics(
      container: true,
      explicitChildNodes: true,
      label: 'Protected people',
      child: StateCrossFade(stateKey: stateKey, child: content),
    );
  }

  Widget _several(BuildContext context, List<GuardianRelationship> family) {
    final Set<String> needHelp = <String>{
      for (final IncomingAlert i in ref.watch(incomingAlertsProvider)) i.connection.id,
    };
    final List<GuardianRelationship> people = <GuardianRelationship>[
      ...family.where((GuardianRelationship r) => needHelp.contains(r.id)),
      ...family.where((GuardianRelationship r) => !needHelp.contains(r.id)),
    ];
    final List<MapPerson> located = <MapPerson>[
      for (final GuardianRelationship r in people)
        if (ref.watch(protectedPersonShareProvider(r.id)).value?.latest case final SharedLocation place?)
          MapPerson(id: r.id, name: r.otherPerson(r.guardianUid), place: place),
    ];
    final String? open = people.any((GuardianRelationship r) => r.id == _openId) ? _openId : null;

    final String? helpId = located.where((MapPerson p) => needHelp.contains(p.id)).firstOrNull?.id;

    Widget card(GuardianRelationship r) => ProtectedPersonCard(
          relationship: r,
          expanded: r.id == open,
          onToggle: (bool open) => _toggle(r.id, open),
        );

    return FocusStage(
      focused: open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (located.isNotEmpty) ...<Widget>[
            SizedBox(
              height: math.min(300, ProtectedPersonCard.mapHeight(context) * 0.9),
              child: Builder(
                builder: (BuildContext context) => FamilyMap.preview(
                  people: located,
                  // Nobody chosen: whoever needs help is in the middle.
                  focusedId: open ?? helpId,
                  onPersonTap: (String id) => _toggle(id, _openId != id),
                  onTap: () => FamilyMapScreen.open(
                    context,
                    FamilyMapScreen.family(focusedRelationshipId: open ?? helpId),
                  ),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          for (final (int i, GuardianRelationship r) in people.indexed)
            Padding(
              key: ValueKey<String>(r.id),
              padding: EdgeInsets.only(top: i == 0 ? 0 : AppSpacing.sm),
              child: needHelp.contains(r.id) ? card(r) : FocusStageItem(id: r.id, child: card(r)),
            ),
        ],
      ),
    );
  }
}

class _NobodyYet extends StatelessWidget {
  const _NobodyYet();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: Text('Who do you look out for?', style: context.textTheme.headlineLarge),
        ),
        const SizedBox(height: AppSpacing.md),
        const EmptyState(
          compact: true,
          glyph: GuardianShield(),
          title: 'No one connected yet',
          message: 'Add someone and let them scan your code. They choose what you can see.',
        ),
      ],
    );
  }
}
