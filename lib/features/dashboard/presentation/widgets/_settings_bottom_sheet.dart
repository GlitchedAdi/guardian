import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../auth/models/app_user.dart';
import '../../../auth/models/auth_role.dart';
import '../../../auth/providers/auth_providers.dart';
import '../../../background_alerts/background_alerts.dart';
import '../../../background_alerts/presentation/background_alerts_setup.dart';
import '../../../family/providers/family_providers.dart';
import '../../../push/push.dart';
import '../../../settings/presentation/edit_name_dialog.dart';
import '../../../settings/presentation/privacy_screen.dart';
import '../../../sharing/sharing.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Settings, opened from the wheel on either home and from the account list.
// Few, large rows in the order people need them: you, what you share, how
// alerts reach you, reading about Guardian, leaving. Every row does something,
// except the one line that says when alerts don't arrive.
// ─────────────────────────────────────────────────────────────────────────────
void showSettingsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    sheetAnimationStyle: AppMotion.reduced(context) ? AnimationStyle.noAnimation : null,
    builder: (_) => const _SettingsSheet(),
  );
}

/// Shown under About. Matches pubspec.yaml.
const String _version = '1.0.0';

class _SettingsSheet extends ConsumerStatefulWidget {
  const _SettingsSheet();

  @override
  ConsumerState<_SettingsSheet> createState() => _SettingsSheetState();
}

class _SettingsSheetState extends ConsumerState<_SettingsSheet> {
  /// Counts confirmed renames, for the pulse.
  int _renamed = 0;

  Future<void> _logout() async {
    // Captured: neither outlives the sheet otherwise.
    final ScaffoldMessengerState messenger = ScaffoldMessenger.of(context);
    final ProviderContainer container = ProviderScope.containerOf(context, listen: false);

    // Closed first, so it isn't on top when the router replaces the pages.
    Navigator.of(context).pop();

    // Guarded: never throws.
    await container.read(authControllerProvider.notifier).logout();
    if (container.read(authControllerProvider).hasError) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Couldn\'t log out. Try again.')),
      );
    }
  }

  Future<void> _rename(AppUser me) async {
    final bool saved = await showEditNameDialog(context, me);
    if (saved && mounted) setState(() => _renamed++);
  }

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    final String? name = ref.watch(currentUserDisplayNameProvider);
    final AppUser? me = ref.watch(currentAppUserProvider).value;
    final String? email = (me?.email.isEmpty ?? true) ? null : me!.email;
    // Administrators have an account list, not a family.
    final bool hasFamily = me != null && me.role != AuthRole.admin;

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(AppSpacing.xs),
        padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        decoration: const BoxDecoration(
          borderRadius: AppBorderRadius.sheet,
          color: AppColors.surface,
        ),
        clipBehavior: Clip.antiAlias,
        // 48dp controls on every platform.
        child: Theme(
          data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
          child: Material(
            type: MaterialType.transparency,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Padding(
                  padding: const EdgeInsetsDirectional.fromSTEB(
                    AppSpacing.xl,
                    AppSpacing.md,
                    AppSpacing.sm,
                    AppSpacing.xs,
                  ),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text('Settings', style: textTheme.headlineMedium),
                        ),
                      ),
                      IconButton(
                        tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                        style: IconButton.styleFrom(minimumSize: const Size(48, 48)),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded, size: 24),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.xs, AppSpacing.md, AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        SuccessPulse(
                          trigger: _renamed == 0 ? null : _renamed,
                          borderRadius: AppBorderRadius.card,
                          child: _Profile(
                            name: name,
                            email: email,
                            onEdit: me == null ? null : () => _rename(me),
                          ),
                        ),
                        if (hasFamily) ...<Widget>[
                          const SizedBox(height: AppSpacing.sm),
                          const _SharingRow(),
                          const SizedBox(height: AppSpacing.sm),
                          const _Alerts(),
                        ],
                        const SizedBox(height: AppSpacing.sm),
                        _Group(
                          children: <Widget>[
                            _Row(
                              icon: Icons.lock_outline_rounded,
                              title: 'Privacy',
                              detail: 'Who can see what, and for how long',
                              onTap: () => Navigator.of(context).push(
                                MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
                              ),
                            ),
                            _Row(
                              icon: Icons.info_outline_rounded,
                              title: 'About',
                              detail: 'Version $_version and licences',
                              onTap: () => showLicensePage(
                                context: context,
                                applicationName: 'Guardian',
                                applicationVersion: _version,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.md),
                        // Ends the session, so it stands apart, in the error
                        // colour and never the emergency red.
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            foregroundColor: AppColors.error,
                            minimumSize: const Size(0, 56),
                          ),
                          onPressed: _logout,
                          icon: const Icon(Icons.logout_rounded, size: 22),
                          label: const Text('Log out'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Who is signed in. The whole card changes the name.
class _Profile extends StatelessWidget {
  const _Profile({required this.name, required this.email, required this.onEdit});

  final String? name;
  final String? email;

  /// Null until the profile has loaded.
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    final Widget content = Padding(
      padding: const EdgeInsets.all(AppSpacing.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          PersonAvatar(name: name, size: 56),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(name ?? email ?? 'Signed in', style: textTheme.titleLarge),
                if (name != null && email != null)
                  Text(email!, style: textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary)),
                if (onEdit != null) ...<Widget>[
                  const SizedBox(height: AppSpacing.xxs),
                  Text('Edit name', style: textTheme.titleSmall?.copyWith(color: AppColors.primary)),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    return _Group(
      children: <Widget>[if (onEdit == null) MergeSemantics(child: content) else _Pressable(onTap: onEdit!, child: content)],
    );
  }
}

/// One tap from here to everything they share, and what that is right now.
class _SharingRow extends ConsumerWidget {
  const _SharingRow();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool protected = ref.watch(protectedByProvider).value?.isNotEmpty ?? false;
    final bool protects = ref.watch(guardianRelationshipsProvider).value?.isNotEmpty ?? false;
    final SharingNow sharing = ref.watch(sharingNowProvider);
    final String detail = sharing.line ??
        (protected
            ? (sharing.loading ? 'Location and battery' : 'Nothing is shared')
            : protects
                ? 'Share where you are'
                : 'What others can see');
    return _Group(
      children: <Widget>[
        _Row(
          icon: Icons.visibility_outlined,
          title: 'Sharing',
          detail: detail,
          onTap: () => context.pushNamed('sharing'),
        ),
      ],
    );
  }
}

/// How alerts reach this device: the switch where Guardian can listen while
/// closed, notifications where this build has them, or the plain limit.
class _Alerts extends ConsumerWidget {
  const _Alerts();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(backgroundAlertsProvider).value?.supported ?? false) {
      return const BackgroundAlertsSettings();
    }
    final PushState push = ref.watch(pushStateProvider).value ?? PushState.unavailable;
    return _Group(
      children: <Widget>[
        _Row(
          icon: Icons.notifications_outlined,
          title: 'Alerts',
          detail: switch (push) {
            PushState.on => 'On. They reach you when Guardian is closed.',
            PushState.off => 'Off. They reach you only while Guardian is open. Turn on notifications.',
            PushState.blocked => 'Off. Allow notifications for Guardian in your device settings.',
            PushState.unavailable => 'They reach this device only while Guardian is open.',
          },
          onTap: push == PushState.off || push == PushState.blocked
              ? () => ref.read(pushStateProvider.notifier).enable()
              : null,
        ),
      ],
    );
  }
}

/// Rows that belong together, on one surface.
class _Group extends StatelessWidget {
  const _Group({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Material(
        color: AppColors.surfaceContainer,
        borderRadius: AppBorderRadius.card,
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      );
}

/// A large row that goes somewhere, or, without [onTap], only says something.
class _Row extends StatelessWidget {
  const _Row({required this.icon, required this.title, required this.detail, this.onTap});

  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final Widget content = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 72),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
        child: Row(
          children: <Widget>[
            ExcludeSemantics(child: Icon(icon, size: 24)),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(title, style: context.textTheme.titleMedium),
                  Text(
                    detail,
                    style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                  ),
                ],
              ),
            ),
            if (onTap != null) const ExcludeSemantics(child: Icon(Icons.chevron_right_rounded, size: 24)),
          ],
        ),
      ),
    );
    return onTap == null ? MergeSemantics(child: content) : _Pressable(onTap: onTap!, child: content);
  }
}

class _Pressable extends StatelessWidget {
  const _Pressable({required this.onTap, required this.child});

  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Semantics(
          button: true,
          child: FocusRing(
            borderRadius: AppBorderRadius.card,
            child: InkWell(borderRadius: AppBorderRadius.card, onTap: onTap, child: child),
          ),
        ),
      );
}
