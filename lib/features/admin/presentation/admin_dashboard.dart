import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/models/app_user.dart';
import '../../auth/models/auth_role.dart';
import '../../auth/providers/auth_providers.dart';
import '../../dashboard/presentation/widgets/_settings_bottom_sheet.dart';

/// The most accounts loaded at once.
const int adminUserLimit = 200;

final adminUsersProvider = FutureProvider.autoDispose<List<AppUser>>((ref) async {
  final List<AppUser> users =
      await ref.watch(firestoreUserServiceProvider).listUsers(limit: adminUserLimit);
  return users..sort((AppUser a, AppUser b) => b.createdAt.compareTo(a.createdAt));
});

// ─────────────────────────────────────────────────────────────────────────────
// Administrators: the accounts, read-only. The rules give administrators no
// access to relationships, locations, messages, alerts or photos, so there is
// nothing of the kind here. Roles are changed outside the app.
// ─────────────────────────────────────────────────────────────────────────────
class AdminDashboard extends ConsumerStatefulWidget {
  const AdminDashboard({super.key});

  @override
  ConsumerState<AdminDashboard> createState() => _AdminDashboardState();
}

class _AdminDashboardState extends ConsumerState<AdminDashboard> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final AsyncValue<List<AppUser>> users = ref.watch(adminUsersProvider);
    final TextTheme textTheme = context.textTheme;
    final List<AppUser>? all = users.value;
    final String q = _query.trim().toLowerCase();
    final List<AppUser> found = <AppUser>[
      for (final AppUser u in all ?? const <AppUser>[])
        if (q.isEmpty || u.name.toLowerCase().contains(q) || u.email.toLowerCase().contains(q)) u,
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounts'),
        actions: <Widget>[
          IconButton(
            tooltip: 'Refresh',
            onPressed: users.isLoading ? null : () => ref.invalidate(adminUsersProvider),
            icon: const Icon(Icons.refresh_rounded, size: 24),
          ),
          IconButton(
            tooltip: 'Settings',
            onPressed: () => showSettingsSheet(context),
            icon: const Icon(Icons.settings_outlined, size: 24),
          ),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: CustomScrollView(
              slivers: <Widget>[
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xs, AppSpacing.xl, AppSpacing.sm),
                  sliver: SliverList.list(
                    children: <Widget>[
                      TextField(
                        onChanged: (String v) => setState(() => _query = v),
                        decoration: const InputDecoration(
                          hintText: 'Search by name or email',
                          prefixIcon: Icon(Icons.search_rounded),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.md),
                      if (all == null && users.hasError)
                        ErrorState(
                          title: 'Couldn\'t load accounts',
                          message: 'Check your connection and try again.',
                          onRetry: () => ref.invalidate(adminUsersProvider),
                        )
                      else if (all == null)
                        Text('Loading accounts…', style: textTheme.bodyLarge)
                      else
                        Semantics(
                          liveRegion: true,
                          child: Text(
                            _summary(all.length, found.length, q.isNotEmpty),
                            style: textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                          ),
                        ),
                    ],
                  ),
                ),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.xl, 0, AppSpacing.xl, AppSpacing.xxl),
                  sliver: SliverList.separated(
                    itemCount: found.length,
                    separatorBuilder: (_, _) => const Divider(),
                    itemBuilder: (_, int i) => _AccountRow(user: found[i]),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _summary(int total, int found, bool searching) {
    final String loaded = total >= adminUserLimit
        ? 'the first $total accounts'
        : '$total ${total == 1 ? 'account' : 'accounts'}';
    if (!searching) return total >= adminUserLimit ? 'Showing $loaded' : loaded;
    return found == 0 ? 'No match in $loaded' : '$found of $loaded';
  }
}

class _AccountRow extends StatelessWidget {
  const _AccountRow({required this.user});

  final AppUser user;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    final String name = user.name.trim();
    final TextStyle? quiet = textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);
    final bool hasDate = user.createdAt.millisecondsSinceEpoch > 0;

    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            PersonAvatar(name: name, size: 40),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(name.isEmpty ? 'No name' : name, style: textTheme.titleMedium),
                  if (user.email.isNotEmpty) Text(user.email, style: quiet),
                  if (hasDate) Text('Joined ${DateFormat.yMMMd().format(user.createdAt)}', style: quiet),
                  if (user.role == AuthRole.admin)
                    const Padding(
                      padding: EdgeInsets.only(top: AppSpacing.xs),
                      child: StatusPill(label: 'Administrator', icon: Icons.admin_panel_settings_outlined),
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
