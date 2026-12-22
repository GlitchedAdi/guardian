import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/providers/auth_providers.dart';
import '../../sharing/sharing.dart';
import '../models/models.dart';
import '../providers/family_providers.dart';
import '../services/confirmed_write.dart';
import 'family_page.dart';

// ─────────────────────────────────────────────────────────────────────────────
// One connection, for either person: who it is with, what it allows, and
// ending it. What is shared is chosen on SharingScreen only. Ending needs no agreement from the other side.
// ─────────────────────────────────────────────────────────────────────────────
class ConnectionScreen extends ConsumerStatefulWidget {
  const ConnectionScreen({super.key, required this.relationshipId});

  final String relationshipId;

  static const String consequences =
      'Location, battery and photos shared through this connection are deleted. '
      'Messages and alerts stay stored, but neither of you can read them any more. '
      'To connect again, one of you needs a new invitation.';

  @override
  ConsumerState<ConnectionScreen> createState() => _ConnectionScreenState();
}

class _ConnectionScreenState extends ConsumerState<ConnectionScreen> {
  bool _ending = false;
  bool _showRules = false;
  String? _problem;

  Future<void> _end(String who, bool asProtectedPerson) async {
    final bool? confirmed = await showDialog<bool>(
      context: context,
      // Inside the shell, so an incoming alert appears above it.
      useRootNavigator: false,
      builder: (BuildContext context) => AlertDialog(
        title: Text('End your connection with $who?'),
        content: const SingleChildScrollView(child: Text(ConnectionScreen.consequences)),
        actions: <Widget>[
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep it')),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('End connection'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() {
      _ending = true;
      _problem = null;
    });
    try {
      await ref.read(relationshipRepositoryProvider).endConnection(widget.relationshipId);
      // Which home a person gets follows from their connections.
      ref.invalidate(userExperienceProvider);
    } on WriteException catch (error) {
      _problem = error.failure == WriteFailure.unconfirmed
          ? 'Couldn\'t confirm this with the server yet. It will finish when you\'re back online.'
          : 'The connection wasn\'t ended. Try again.';
    } catch (_) {
      _problem = 'The connection wasn\'t ended. Try again.';
    }
    if (mounted) setState(() => _ending = false);
  }

  void _home(bool asProtectedPerson) {
    if (asProtectedPerson) {
      // Their other guardians, if any, decide where they belong now.
      final List<GuardianRelationship> others =
          ref.read(myGuardiansProvider).value ?? const <GuardianRelationship>[];
      final bool stillProtected = others.any((GuardianRelationship r) => r.id != widget.relationshipId);
      context.goNamed(stillProtected ? 'protected' : 'user');
    } else {
      context.goNamed('user');
    }
  }

  @override
  Widget build(BuildContext context) {
    final String? uid = ref.watch(currentAppUserProvider).value?.uid;
    final AsyncValue<GuardianRelationship?> connection =
        ref.watch(relationshipByIdProvider(widget.relationshipId));
    // Watched so _home knows about other guardians.
    ref.watch(myGuardiansProvider);
    final GuardianRelationship? r = connection.value;

    if (uid == null || (r == null && connection.isLoading)) {
      return const FamilyPage(
        title: 'Connection',
        children: <Widget>[Skeleton(width: double.infinity, height: 120)],
      );
    }
    final bool asProtectedPerson = r != null && !r.isGuardian(uid);
    if (r == null || r.status != RelationshipStatus.accepted) {
      return FamilyPage(
        title: 'Connection',
        children: <Widget>[
          // This device shows it as ended before the server has confirmed it.
          if (_ending)
            const FamilyNotice(message: 'Ending the connection. Not confirmed yet.')
          else if (_problem != null)
            FamilyNotice(message: _problem!, isError: true)
          else
            FamilyNotice(
              message: r?.status == RelationshipStatus.removed
                  ? 'This connection has ended. Location, battery and photos shared through it have been '
                      'deleted. Messages and alerts stay stored, but neither of you can read them.'
                  : 'This connection isn\'t available.',
            ),
          const SizedBox(height: AppSpacing.xl),
          GuardianButton(
            label: 'Back to Home',
            variant: GuardianButtonVariant.tonal,
            expanded: true,
            onPressed: () => _home(asProtectedPerson),
          ),
        ],
      );
    }

    final TextTheme textTheme = context.textTheme;
    final String who = r.otherPerson(uid);
    final DateTime? since = r.acceptedAt;
    return FamilyPage(
      title: 'Connection',
      header: PersonHeading(
        name: who,
        avatarName: r.otherPersonName(uid),
        details: <String>[
          // Without a name, what they are to you is already the heading.
          if (!asProtectedPerson && r.otherPersonName(uid) != null && r.role != RelationshipRole.other)
            'Your ${relationshipRoleLabel(r.role).toLowerCase()}',
          switch (since) {
            null => asProtectedPerson ? 'Your guardian' : 'You look out for them',
            final DateTime day =>
              '${asProtectedPerson ? 'Your guardian' : 'You\'ve looked out for them'} since '
                  '${DateFormat.yMMMd().format(day)}',
          },
        ],
      ),
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (_problem != null) ...<Widget>[
            FamilyNotice(message: _problem!, isError: true),
            const SizedBox(height: AppSpacing.md),
          ],
          // What ending does is said in the question that follows.
          OutlinedButton(
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.error,
              side: BorderSide.none,
            ),
            onPressed: _ending ? null : () => _end(who, asProtectedPerson),
            child: Text(_ending ? 'Ending…' : 'End connection'),
          ),
        ],
      ),
      children: <Widget>[
        if (asProtectedPerson) ...<Widget>[
          _SharingRow(relationshipId: r.id, who: who),
          const SizedBox(height: AppSpacing.sm),
        ],
        ExpandableCard(
          expanded: _showRules,
          onToggle: (bool open) => setState(() => _showRules = open),
          header: Text(
            asProtectedPerson ? 'What they can see and do' : 'What you can see and do',
            style: textTheme.titleMedium,
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              for (final String line in asProtectedPerson
                  ? const <String>[
                      'They see your name and that you\'re connected.',
                      'They see your location while you share it. If you pause, they keep the last one '
                          'and see when you paused, until you remove it.',
                      'They see your battery level only while you share it.',
                      'They can ask for a photo. You take it and decide whether to send it.',
                      'You can message and alert each other.',
                    ]
                  : const <String>[
                      'You see their name and that you\'re connected.',
                      'You see their location while they share it. If they pause, you keep the last one '
                          'and see when they paused, until they remove it.',
                      'You see their battery level only while they share it.',
                      'You can ask for a photo. They take it and decide whether to send it.',
                      'You can message and alert each other.',
                    ])
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: Text(line, style: textTheme.bodyLarge),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// What this guardian sees right now, and the way to change it.
class _SharingRow extends ConsumerWidget {
  const _SharingRow({required this.relationshipId, required this.who});

  final String relationshipId;
  final String who;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final SharingNow sharing = ref.watch(sharingWithProvider(relationshipId));
    return MergeSemantics(
      child: Semantics(
        button: true,
        child: FocusRing(
          borderRadius: AppBorderRadius.card,
          child: Material(
            color: AppColors.surfaceContainer,
            borderRadius: AppBorderRadius.card,
            child: InkWell(
              borderRadius: AppBorderRadius.card,
              onTap: () => context.pushNamed(
                'sharing',
                queryParameters: <String, String>{'with': relationshipId},
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text('What you share with $who', style: context.textTheme.titleMedium),
                          Text(
                            sharing.line ?? (sharing.loading ? 'Checking…' : 'Nothing is shared'),
                            style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    const Icon(Icons.chevron_right_rounded, size: 24, color: AppColors.textSecondary),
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
