import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../../../auth/providers/auth_providers.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Settings bottom sheet. Opened from the Halo (Guardian) and from the
// Protected Person home screen.
//
// Order: who is signed in → app information → Logout. Information rows are
// static (not buttons); only real actions are focusable. Features that don't
// exist yet say so.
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
    // Capture the messenger before popping the sheet
    final messenger = ScaffoldMessenger.of(context);
    final authController = ref.read(authControllerProvider.notifier);

    // Pop the sheet immediately to avoid a race condition when the router
    // replaces the page stack on successful logout.
    Navigator.of(context).pop();

    // Reuses the existing controller; logout() is guarded and never throws.
    await authController.logout();

    if (ref.read(authControllerProvider).hasError) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Could not log out. Please try again.')),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final textTheme = context.textTheme;
    final bottomPadding = MediaQuery.viewInsetsOf(context).bottom;

    final displayName = ref.watch(currentUserDisplayNameProvider);
    final email = ref.watch(currentAppUserProvider).value?.email;
    final profileSubtitle = displayName ??
        ((email != null && email.isNotEmpty) ? email : 'Signed in');
    // The signed-in email as a second line, only when a name is shown above.
    final String? profileEmail =
        (displayName != null && email != null && email.isNotEmpty) ? email : null;

    return SafeArea(
      child: Container(
        margin: const EdgeInsets.all(AppSpacing.md),
        padding: EdgeInsets.only(
          top: AppSpacing.xs,
          bottom: AppSpacing.xl + bottomPadding,
        ),
        decoration: BoxDecoration(
          borderRadius: AppBorderRadius.sheet,
          color: AppColors.surface,
          border: Border.all(color: AppColors.borderSubtle),
          boxShadow: AppShadows.elevated,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Drag handle (decorative; the Close button is the accessible
              // way out, alongside drag, scrim tap, Back and Esc).
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(top: AppSpacing.xs),
                  decoration: BoxDecoration(
                    borderRadius: AppBorderRadius.pill,
                    color: AppColors.borderDefault,
                  ),
                ),
              ),

              // Title + Close
              Padding(
                padding: const EdgeInsets.only(
                  left: AppSpacing.xl,
                  right: AppSpacing.xs,
                  top: AppSpacing.xs,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Semantics(
                        header: true,
                        child: Text('Settings', style: textTheme.headlineSmall),
                      ),
                    ),
                    IconButton(
                      tooltip: MaterialLocalizations.of(context).closeButtonTooltip,
                      style: IconButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        visualDensity: VisualDensity.standard,
                      ),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded, size: 24),
                    ),
                  ],
                ),
              ),

              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.md,
                    AppSpacing.xl,
                    0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // 1. Who is signed in
                      const SectionHeader(title: 'Profile'),
                      const SizedBox(height: AppSpacing.sm),
                      _ProfileSummary(
                        name: displayName,
                        title: profileSubtitle,
                        email: profileEmail,
                      ),
                      const SizedBox(height: AppSpacing.xl),

                      // 2. App information (static)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.xs,
                        ),
                        decoration: const BoxDecoration(
                          color: AppColors.surfaceContainer,
                          borderRadius: AppBorderRadius.card,
                        ),
                        child: const Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _InfoRow(
                              icon: Icons.notifications_outlined,
                              label: 'Notifications',
                              value: 'Not available yet',
                            ),
                            _InfoRow(
                              icon: Icons.palette_outlined,
                              label: 'Theme',
                              value: 'Dark',
                            ),
                            _InfoRow(
                              icon: Icons.privacy_tip_outlined,
                              label: 'Privacy',
                              value: 'Not available yet',
                            ),
                            _InfoRow(
                              icon: Icons.info_outline_rounded,
                              label: 'About',
                              value: 'Guardian v1.0.0',
                            ),
                          ],
                        ),
                      ),

                      // 3. Logout: session-ending, so set apart and in the
                      // error colour (reserved for routine destructive
                      // actions), but not the emergency red.
                      const SizedBox(height: AppSpacing.xl),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.error,
                          visualDensity: VisualDensity.standard,
                        ),
                        onPressed: () => _handleLogout(context, ref),
                        icon: const Icon(Icons.logout_rounded, size: 20),
                        label: const Text('Logout'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Who is signed in. Static information, read as one summary.
class _ProfileSummary extends StatelessWidget {
  const _ProfileSummary({
    required this.name,
    required this.title,
    required this.email,
  });

  final String? name;
  final String title;
  final String? email;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return MergeSemantics(
      child: Row(
        // Top-aligned, like the identity rows on Home and Protected Person.
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PersonAvatar(name: name, size: 40),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: textTheme.titleMedium),
                if (email != null)
                  Text(
                    email!,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A static label and value. Not focusable, not a button; wraps at large
/// text instead of clipping.
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.icon, required this.label, required this.value});

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(icon, size: 20, color: AppColors.textSecondary),
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: textTheme.bodyLarge),
                  Text(
                    value,
                    style: textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
