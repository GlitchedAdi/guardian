import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../background_alerts/presentation/background_alerts_setup.dart';
import '../../../dashboard/presentation/halo_shell.dart';
import '../../../dashboard/presentation/widgets/dashboard_page_frame.dart';
import '../../../dashboard/presentation/widgets/guardian_halo.dart';
import '../../../dashboard/presentation/widgets/guardian_header.dart';
import '../../../dashboard/presentation/widgets/quiet_row.dart';
import '../../../family/models/models.dart';
import '../../../family/presentation/add_family.dart';
import '../../../family/presentation/family_invitations_panel.dart';
import '../../../family/providers/family_providers.dart';
import '../../../family/services/code_scanner.dart';
import '../../../messaging/messaging.dart';
import '../../../photos/presentation/protected_photo_section.dart';
import '../../../sharing/sharing.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Protected Home: who protects you, and reaching them. Nothing to configure:
// sharing lives on SharingScreen, and only a small eye beside the greeting
// says that something is shared.
// A guardian's identity is their own projection on the relationship, never
// their users/{uid} profile, which this person may not read.
// ─────────────────────────────────────────────────────────────────────────────
class ProtectedHomePage extends ConsumerWidget {
  const ProtectedHomePage({super.key});

  /// Below this height the main button scrolls with the page instead of
  /// staying under the thumb: it would leave no room for anything else.
  static const double _roomForPinned = 480;

  /// A phone on its side: the person and the alert button fit next to each
  /// other, so neither has to be scrolled to.
  static const double _roomForTwo = 560;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> state = ref.watch(protectedByProvider);
    final List<GuardianRelationship>? guardians = state.value;
    final bool connected = guardians != null && guardians.isNotEmpty;

    // Under the thumb: the alert, or a way to get a guardian. While loading,
    // or if that failed, there is nothing to press yet.
    final Widget? main = guardians == null
        ? null
        : connected
            ? GuardianButton(
                label: 'Send alert',
                icon: const Icon(Icons.campaign_rounded),
                variant: GuardianButtonVariant.emergency,
                size: GuardianButtonSize.large,
                expanded: true,
                onPressed: () => HaloShell.of(context).goTo(HaloItem.alert),
              )
            : const _ScanButton();

    return DashboardPageFrame(
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints space) {
          final bool pinned = main != null && space.maxHeight >= _roomForPinned;
          final bool beside = main != null && !pinned && space.maxWidth >= _roomForTwo;
          return Column(
            children: <Widget>[
              Expanded(
                child: SingleChildScrollView(
                  // A short page gives and springs back too.
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    DashboardLayout.gutter,
                    AppSpacing.md,
                    DashboardLayout.gutter,
                    pinned ? AppSpacing.md : DashboardLayout.floatingButtonClearance,
                  ),
                  child: RevealSequence(
                    children: <Widget>[
                      GuardianHeader(
                        trailing: connected
                            ? const Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  _SharingEye(),
                                  AddFamilyButton.icon(label: 'Add another guardian', scanFirst: true),
                                ],
                              )
                            : null,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      // While something is missing, alerts don't reach them
                      // once Guardian is closed, so that comes first.
                      if (connected)
                        // One or two lines, so the person stays in view.
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.4,
                          child: const BackgroundAlertsNotice(padding: EdgeInsets.only(bottom: AppSpacing.md)),
                        ),
                      if (guardians == null && state.hasError)
                        ErrorState(
                          title: 'Couldn\'t load your guardian',
                          message: 'Check your connection and try again.',
                          onRetry: () => ref
                            ..invalidate(myGuardianRelationshipProvider)
                            ..invalidate(myGuardiansProvider),
                        )
                      else if (guardians == null)
                        const _GuardianSkeleton()
                      else if (!connected)
                        _NoGuardian(main: pinned ? null : main, beside: beside)
                      else ...<Widget>[
                        for (final GuardianRelationship r in guardians)
                          ProtectedPhotoSection(
                            key: ValueKey<String>('photo-${r.id}'),
                            connection: r,
                            scope: PhotoScope.request,
                          ),
                        if (beside)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Expanded(child: _Guardians(guardians: guardians, compact: true)),
                              const SizedBox(width: AppSpacing.md),
                              Expanded(child: main),
                            ],
                          )
                        else ...<Widget>[
                          _Guardians(guardians: guardians),
                          if (!pinned) ...<Widget>[const SizedBox(height: AppSpacing.md), main!],
                        ],
                        const _Invitations(),
                        const _PeopleYouProtect(),
                      ],
                    ],
                  ),
                ),
              ),
              if (pinned)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    DashboardLayout.gutter,
                    AppSpacing.xs,
                    DashboardLayout.gutter,
                    DashboardLayout.floatingButtonClearance,
                  ),
                  child: main,
                ),
            ],
          );
        },
      ),
    );
  }
}

/// The people who protect you. Opening one shows the rest about them.
class _Guardians extends StatefulWidget {
  const _Guardians({required this.guardians, this.compact = false});

  final List<GuardianRelationship> guardians;
  final bool compact;

  @override
  State<_Guardians> createState() => _GuardiansState();
}

class _GuardiansState extends State<_Guardians> {
  String? _open;

  @override
  Widget build(BuildContext context) {
    final bool only = widget.guardians.length == 1;
    return FocusStage(
      focused: _open,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (!only) ...<Widget>[
            Semantics(
              header: true,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.4,
                child: Text('Protected by', style: context.textTheme.headlineMedium),
              ),
            ),
            const SizedBox(height: AppSpacing.md),
          ],
          for (final (int i, GuardianRelationship r) in widget.guardians.indexed) ...<Widget>[
            if (i > 0) const SizedBox(height: AppSpacing.sm),
            FocusStageItem(
              key: ValueKey<String>(r.id),
              id: r.id,
              child: _GuardianCard(
                connection: r,
                only: only,
                compact: widget.compact,
                open: _open == r.id,
                onToggle: (bool open) => setState(() => _open = open ? r.id : null),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GuardianCard extends ConsumerWidget {
  const _GuardianCard({
    required this.connection,
    required this.only,
    required this.compact,
    required this.open,
    required this.onToggle,
  });

  final GuardianRelationship connection;

  /// The one guardian is who this page is about.
  final bool only;

  /// Little height: the avatar goes beside the name.
  final bool compact;
  final bool open;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextTheme textTheme = context.textTheme;
    final TextStyle? quiet = textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary);
    final String uid = connection.protectedPersonUid;
    final String? name = connection.otherPersonName(uid);
    // Older connections carry no identity: nothing is invented.
    final String who = connection.otherPerson(uid);
    final String? email = connection.guardianEmail?.trim();
    final int unread = ref.watch(unreadMessagesProvider(connection.id));

    // Already large: growing it further only breaks names mid-word, and the
    // name has to be there without scrolling.
    final Widget hero = MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text('Protected by', style: quiet),
          Text(who, style: textTheme.headlineLarge),
        ],
      ),
    );
    // With large text the name matters more than the picture.
    final bool largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;

    return ExpandableCard(
      expanded: open,
      onToggle: onToggle,
      // Level with the name.
      chevronAlignment: only && !compact ? CrossAxisAlignment.end : CrossAxisAlignment.center,
      header: only
          ? compact
              ? Row(
                  children: <Widget>[
                    PersonAvatar(name: name, size: PersonAvatar.large),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(child: hero),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    PersonAvatar(name: name, size: largeText ? PersonAvatar.small : PersonAvatar.hero),
                    SizedBox(height: largeText ? AppSpacing.sm : AppSpacing.lg),
                    hero,
                  ],
                )
          : Row(
              crossAxisAlignment: largeText ? CrossAxisAlignment.start : CrossAxisAlignment.center,
              children: <Widget>[
                PersonAvatar(name: name, size: largeText ? PersonAvatar.small : 56),
                const SizedBox(width: AppSpacing.md),
                Expanded(child: Text(who, style: textTheme.titleLarge)),
              ],
            ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (name != null && email != null && email.isNotEmpty) Text(email, style: quiet),
          QuietRow(
            icon: Icons.photo_camera_outlined,
            title: 'Send a photo',
            inset: 0,
            onTap: () => HaloShell.of(context).goTo(HaloItem.camera),
          ),
          QuietRow(
            icon: Icons.tune_rounded,
            title: 'Manage connection',
            inset: 0,
            onTap: () => context.pushNamed(
              'connection',
              pathParameters: <String, String>{'id': connection.id},
            ),
          ),
        ],
      ),
      footer: GuardianButton(
        label: unread == 0 ? 'Message' : 'Message ($unread new)',
        icon: Icon(Icons.chat_bubble_rounded, size: compact ? 20 : null),
        variant: GuardianButtonVariant.tonal,
        size: compact ? GuardianButtonSize.regular : GuardianButtonSize.large,
        expanded: true,
        onPressed: () => only
            ? HaloShell.of(context).goTo(HaloItem.messages)
            : context.pushNamed('conversation', pathParameters: <String, String>{'id': connection.id}),
      ),
    );
  }
}

/// Always there while anything is shared, and never otherwise: a person must
/// be able to tell.
class _SharingEye extends ConsumerWidget {
  const _SharingEye();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? line = ref.watch(sharingNowProvider).line;
    if (line == null) return const SizedBox.shrink();
    return IconButton(
      tooltip: line,
      style: IconButton.styleFrom(
        minimumSize: const Size(48, 48),
        visualDensity: VisualDensity.standard,
      ),
      onPressed: () => context.pushNamed('sharing'),
      icon: const Icon(Icons.visibility_outlined, size: 24),
    );
  }
}

/// The way to a guardian: straight to the camera, or to typing the code where
/// there isn't one Guardian can use.
class _ScanButton extends ConsumerWidget {
  const _ScanButton();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool canScan = ref.watch(codeScannerProvider).isSupported;
    final bool invited = ref.watch(pendingInvitationsProvider).value?.isNotEmpty ?? false;
    return GuardianButton(
      label: canScan ? 'Scan code' : 'Enter code',
      icon: Icon(canScan ? Icons.qr_code_scanner_rounded : Icons.keyboard_rounded),
      // Answering someone who already asked comes first.
      variant: invited ? GuardianButtonVariant.tonal : GuardianButtonVariant.filled,
      size: GuardianButtonSize.large,
      expanded: true,
      onPressed: () => context.pushNamed(canScan ? 'family-scan' : 'family-join'),
    );
  }
}

/// Invitations waiting for an answer. Adding someone is in the header.
class _Invitations extends ConsumerWidget {
  const _Invitations();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final AsyncValue<List<GuardianRelationship>> received = ref.watch(pendingInvitationsProvider);
    final AsyncValue<List<GuardianRelationship>> created = ref.watch(createdInvitationsProvider);
    final bool any = received.hasError ||
        created.hasError ||
        (received.value?.isNotEmpty ?? false) ||
        (created.value?.isNotEmpty ?? false);
    if (!any) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.only(top: AppSpacing.md),
      child: FamilyInvitationsPanel(showAdd: false, scanFirst: true),
    );
  }
}

/// For someone who also protects others: the way to their side of Guardian.
class _PeopleYouProtect extends ConsumerWidget {
  const _PeopleYouProtect();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final List<GuardianRelationship> people =
        ref.watch(guardianRelationshipsProvider).value ?? const <GuardianRelationship>[];
    if (people.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: QuietRow(
        title: 'Go to Guardian home',
        detail: 'You protect ${<String>[
          for (final GuardianRelationship r in people) r.otherPerson(r.guardianUid),
        ].join(', ')}',
        icon: Icons.group_outlined,
        onTap: () => context.goNamed('user'),
      ),
    );
  }
}

/// Known to have no guardian, e.g. they ended it: not a dead end.
class _NoGuardian extends ConsumerWidget {
  const _NoGuardian({required this.main, required this.beside});

  /// The main button, when it isn't pinned under the page.
  final Widget? main;

  /// Room for [main] next to the words.
  final bool beside;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final Widget words = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        MediaQuery.withClampedTextScaling(
          maxScaleFactor: 1.4,
          child: Text('Who looks out for you?', style: context.textTheme.headlineLarge),
        ),
        const SizedBox(height: AppSpacing.md),
        EmptyState(
          compact: true,
          glyph: const GuardianShield(),
          title: 'No guardian connected yet',
          message: ref.watch(codeScannerProvider).isSupported
              ? 'Ask them to show their code in Guardian, then scan it here.'
              : 'Ask them to show their code in Guardian, then enter it here.',
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (beside)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: words),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: main!),
            ],
          )
        else ...<Widget>[
          words,
          if (main != null) ...<Widget>[const SizedBox(height: AppSpacing.lg), main!],
        ],
        const _Invitations(),
        const SizedBox(height: AppSpacing.md),
        QuietRow(
          icon: Icons.group_outlined,
          title: 'I look out for someone',
          inset: 0,
          onTap: () {
            ref.invalidate(userExperienceProvider);
            context.goNamed('user');
          },
        ),
      ],
    );
  }
}

class _GuardianSkeleton extends StatelessWidget {
  const _GuardianSkeleton();

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'Loading',
      child: const GuardianCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Skeleton(
              width: PersonAvatar.hero,
              height: PersonAvatar.hero,
              borderRadius: AppBorderRadius.pill,
            ),
            SizedBox(height: AppSpacing.lg),
            Skeleton(width: 96, height: 20),
            SizedBox(height: AppSpacing.xs),
            Skeleton(width: 200, height: 34),
            SizedBox(height: AppSpacing.xl),
            Skeleton(width: double.infinity, height: 48),
          ],
        ),
      ),
    );
  }
}
