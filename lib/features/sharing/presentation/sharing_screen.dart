import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../battery/presentation/battery_control.dart';
import '../../family/models/models.dart';
import '../../family/presentation/family_page.dart';
import '../../family/providers/family_providers.dart';
import '../../location/models/location_models.dart';
import '../../location/presentation/guardian_location_section.dart';
import '../../location/presentation/protected_location_control.dart';
import '../../location/providers/location_providers.dart';
import '../../photos/presentation/protected_photo_section.dart';
import '../sharing.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Everything this person shares, in one place: for each of their guardians,
// what that guardian can see and the switches for it; and, for someone who
// protects others, sharing their own location. FamilyShell does the
// sending, whichever screen is open.
// ─────────────────────────────────────────────────────────────────────────────
class SharingScreen extends ConsumerStatefulWidget {
  const SharingScreen({super.key, this.openWith});

  /// The connection to open first, when there are several.
  final String? openWith;

  /// Everything a guardian can see apart from the switches above it.
  static String alwaysVisible(String who) =>
      '$who also sees your name, that you\'re connected and since when, and the messages, '
      'alerts and photos you send.';

  @override
  ConsumerState<SharingScreen> createState() => _SharingScreenState();
}

class _SharingScreenState extends ConsumerState<SharingScreen> {
  late String? _open = widget.openWith;

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<GuardianRelationship>> guardians = ref.watch(protectedByProvider);
    final List<GuardianRelationship>? list = guardians.value;
    final AsyncValue<List<GuardianRelationship>> family = ref.watch(guardianRelationshipsProvider);
    final bool protects = family.value?.isNotEmpty ?? false;
    final bool protected = list?.isNotEmpty ?? false;

    return FamilyPage(
      title: 'Sharing',
      intro: protected
          ? (list!.length == 1
              ? 'You decide what they can see, and can change it at any time.'
              : 'You decide what each guardian can see, and can change it at any time.')
          : null,
      children: <Widget>[
        if (list == null && guardians.hasError)
          ErrorState(
            title: 'Couldn\'t load what you share',
            message: 'Check your connection and try again.',
            onRetry: () => ref.invalidate(myGuardianRelationshipProvider),
          )
        else if (list == null)
          Semantics(
            label: 'Loading',
            child: const Skeleton(width: double.infinity, height: 240, borderRadius: AppBorderRadius.card),
          )
        else if (list.length == 1)
          _GuardianSharing(key: ValueKey<String>(list.single.id), connection: list.single, open: true)
        else if (list.isNotEmpty)
          FocusStage(
            focused: _open,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                for (final (int i, GuardianRelationship r) in list.indexed) ...<Widget>[
                  if (i > 0) const SizedBox(height: AppSpacing.sm),
                  FocusStageItem(
                    key: ValueKey<String>(r.id),
                    id: r.id,
                    child: _GuardianSharing(
                      connection: r,
                      open: _open == r.id,
                      onToggle: (bool open) => setState(() => _open = open ? r.id : null),
                    ),
                  ),
                ],
              ],
            ),
          ),
        if (protects) ...<Widget>[
          if (protected) const SizedBox(height: AppSpacing.xxxl),
          const GuardianLocationSection(),
        ],
        if (list != null && !protected && !protects && family.hasValue)
          const EmptyState(
            compact: true,
            icon: Icons.visibility_off_outlined,
            title: 'You\'re not sharing anything',
            message: 'Once you\'re connected with someone, you choose here what they can see.',
          ),
      ],
    );
  }
}

/// One guardian and everything they can see. The only guardian stays open:
/// there is nothing to choose between.
class _GuardianSharing extends ConsumerStatefulWidget {
  const _GuardianSharing({super.key, required this.connection, required this.open, this.onToggle});

  final GuardianRelationship connection;
  final bool open;
  final ValueChanged<bool>? onToggle;

  @override
  ConsumerState<_GuardianSharing> createState() => _GuardianSharingState();
}

class _GuardianSharingState extends ConsumerState<_GuardianSharing> {
  /// Location was seen off here, so the next "on" is news.
  bool _wasOff = false;

  /// Counts what the server confirmed turning on. The pulse is on who gets it,
  /// beside the line that then says so.
  int _confirmed = 0;

  void _follow(AsyncValue<ProtectedPersonLocationShare?> share) {
    if (!share.hasValue) return;
    final ProtectedPersonLocationShare? value = share.value;
    if (value == null) {
      _wasOff = true;
    } else if (_wasOff && value.enabledAt != null) {
      // This device sees its own change at once; the server's time arrives
      // only once the server has stored it.
      _wasOff = false;
      setState(() => _confirmed++);
    }
  }

  @override
  void initState() {
    super.initState();
    _wasOff = switch (ref.read(protectedPersonShareProvider(widget.connection.id))) {
      AsyncData(value: null) => true,
      _ => false,
    };
  }

  @override
  Widget build(BuildContext context) {
    final GuardianRelationship connection = widget.connection;
    ref.listen(protectedPersonShareProvider(connection.id), (_, now) => _follow(now));
    final TextTheme textTheme = context.textTheme;
    final TextStyle? quiet = textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary);
    final String uid = connection.protectedPersonUid;
    final String who = connection.otherPerson(uid);
    final SharingNow sharing = ref.watch(sharingWithProvider(connection.id));

    return ExpandableCard(
      expanded: widget.open,
      onToggle: widget.onToggle,
      header: Row(
        children: <Widget>[
          SuccessPulse(
            trigger: _confirmed == 0 ? null : _confirmed,
            borderRadius: AppBorderRadius.pill,
            child: PersonAvatar(name: connection.otherPersonName(uid), size: 56),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Beside the avatar, growing it further breaks names mid-word.
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: Text(who, style: textTheme.titleLarge),
                ),
                Text(sharing.line ?? (sharing.loading ? 'Checking…' : 'Nothing is shared'), style: quiet),
              ],
            ),
          ),
        ],
      ),
      body: Theme(
        // 48dp controls on every platform.
        data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            ProtectedLocationControl(
              relationshipId: connection.id,
              who: who,
              onResumed: () => setState(() => _confirmed++),
            ),
            const SizedBox(height: AppSpacing.xl),
            BatteryControl(
              relationshipId: connection.id,
              who: who,
              onTurnedOn: () => setState(() => _confirmed++),
            ),
            const SizedBox(height: AppSpacing.xl),
            ProtectedPhotoSection(connection: connection, scope: PhotoScope.shared),
            Text(SharingScreen.alwaysVisible(who), style: quiet),
            const SizedBox(height: AppSpacing.md),
            GuardianButton(
              label: 'Manage or end connection',
              variant: GuardianButtonVariant.tonal,
              expanded: true,
              onPressed: () => context.pushNamed(
                'connection',
                pathParameters: <String, String>{'id': connection.id},
              ),
            ),
          ],
        ),
      ),
    );
  }
}
