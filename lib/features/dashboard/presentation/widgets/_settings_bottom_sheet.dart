import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme.dart';
import '../../../auth/models/auth_role.dart';
import '../../../auth/providers/auth_providers.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Settings bottom sheet – opened by GuardianHeader settings icon.
// UI only — no backend logic.
// ─────────────────────────────────────────────────────────────────────────────
void showSettingsSheet(BuildContext context) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (context) => const _SettingsSheet(),
  );
}

class _SettingsSheet extends ConsumerWidget {
  const _SettingsSheet();

  Future<void> _handleLogout(BuildContext context, WidgetRef ref) async {
    // Capture context-bound objects before the await so they are not read
    // across an async gap once the sheet may have been torn down.
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final authController = ref.read(authControllerProvider.notifier);

    // Reuses the existing controller; logout() is guarded and never throws.
    await authController.logout();

    if (!context.mounted) return;

    if (ref.read(authControllerProvider).hasError) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not log out. Please try again.')),
      );
    } else {
      // Close the sheet and let the auth listener in main.dart route to login.
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = context.textTheme;
    final colors = context.colors;
    final bottomPadding = MediaQuery.viewInsetsOf(context).bottom;

    final displayName = ref.watch(currentUserDisplayNameProvider);
    final role = ref.watch(currentAppUserProvider).value?.role;
    final roleLabel =
        role == AuthRole.admin ? 'Guardian Admin' : 'Guardian User';
    final profileSubtitle =
        displayName == null ? roleLabel : '$displayName · $roleLabel';

    return Container(
      margin: const EdgeInsets.all(AppSpacing.md),
      padding: EdgeInsets.only(
        top: AppSpacing.xl,
        left: AppSpacing.md,
        right: AppSpacing.md,
        bottom: AppSpacing.xl + bottomPadding,
      ),
      decoration: BoxDecoration(
        borderRadius: AppBorderRadius.extraLarge,
        color: AppColors.surface,
        border: Border.all(
          color: AppColors.outline.withValues(alpha: 0.22),
          width: 1,
        ),
        boxShadow: AppShadows.elevated,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle bar
          Center(
            child: Container(
              width: 36,
              height: 4,
              decoration: BoxDecoration(
                borderRadius: AppBorderRadius.pill,
                color: AppColors.outline.withValues(alpha: 0.35),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.xl),

          // Sheet title
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xxs),
            child: Text(
              'Settings',
              style: textTheme.titleLarge?.copyWith(
                color: colors.onSurface,
                letterSpacing: -0.3,
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),

          // Settings items
          _SettingsTile(
            icon: Icons.person_outline_rounded,
            label: 'Profile',
            subtitle: profileSubtitle,
          ),
          _SettingsTile(
            icon: Icons.notifications_outlined,
            label: 'Notifications',
            subtitle: 'Manage alerts',
          ),
          _SettingsTile(
            icon: Icons.palette_outlined,
            label: 'Theme',
            subtitle: 'Dark · Placeholder',
          ),
          _SettingsTile(
            icon: Icons.privacy_tip_outlined,
            label: 'Privacy',
            subtitle: 'Data & permissions',
          ),
          _SettingsTile(
            icon: Icons.info_outline_rounded,
            label: 'About',
            subtitle: 'Guardian v1.0.0',
          ),

          const SizedBox(height: AppSpacing.sm),

          // Divider
          Container(
            height: 1,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.transparent,
                  AppColors.outline.withValues(alpha: 0.25),
                  Colors.transparent,
                ],
              ),
            ),
          ),

          const SizedBox(height: AppSpacing.sm),

          // Logout
          _LogoutTile(onTap: () => _handleLogout(context, ref)),
        ],
      ),
    );
  }
}

class _SettingsTile extends StatelessWidget {
  const _SettingsTile({
    required this.icon,
    required this.label,
    required this.subtitle,
  });

  final IconData icon;
  final String label;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxs,
        vertical: 0,
      ),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          borderRadius: AppBorderRadius.small,
          color: colors.primary.withValues(alpha: 0.10),
        ),
        child: Icon(icon, size: 20, color: colors.primary),
      ),
      title: Text(
        label,
        style: textTheme.bodyMedium?.copyWith(
          color: colors.onSurface,
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: Text(
        subtitle,
        style: textTheme.bodySmall?.copyWith(color: AppColors.outline),
      ),
      trailing: Icon(
        Icons.chevron_right_rounded,
        color: AppColors.outline,
        size: 20,
      ),
      onTap: () {},
    );
  }
}

class _LogoutTile extends StatelessWidget {
  const _LogoutTile({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.xxs,
        vertical: 0,
      ),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          borderRadius: AppBorderRadius.small,
          color: colors.error.withValues(alpha: 0.10),
        ),
        child: Icon(Icons.logout_rounded, size: 20, color: colors.error),
      ),
      title: Text(
        'Logout',
        style: textTheme.bodyMedium?.copyWith(
          color: colors.error,
          fontWeight: FontWeight.w600,
        ),
      ),
      onTap: onTap,
    );
  }
}
