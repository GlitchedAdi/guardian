import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/models/app_user.dart';
import '../auth/providers/auth_providers.dart';
import '../family/models/models.dart';
import '../family/providers/family_providers.dart';

/// Longest name the rules accept on a connection.
const int maxNameLength = 80;

enum NameChange {
  everywhere,

  /// On the profile, but not on every connection.
  partly,

  /// Waiting to reach the server; it happens once back online.
  unconfirmed,
}

final profileNameUpdaterProvider = Provider<ProfileNameUpdater>(ProfileNameUpdater.new);

/// Changes the signed-in user's name on their profile and on each connection
/// (where the other person sees it).
class ProfileNameUpdater {
  ProfileNameUpdater(this._ref);

  final Ref _ref;

  /// Throws when the profile itself was refused; nothing has changed then.
  Future<NameChange> update(AppUser me, String name) async {
    final List<GuardianRelationship> protecting =
        _ref.read(guardianRelationshipsProvider).value ?? const <GuardianRelationship>[];
    final List<GuardianRelationship>? guardians = await _guardians();
    bool confirmed = true;
    try {
      await _ref
          .read(firestoreUserServiceProvider)
          .updateName(uid: me.uid, name: name)
          .timeout(const Duration(seconds: 20));
    } on TimeoutException {
      // Still queued, so the connections are queued with it (without waiting
      // again): otherwise they would keep the old name.
      confirmed = false;
    }
    final Duration limit = confirmed ? const Duration(seconds: 20) : const Duration(milliseconds: 100);
    final repository = _ref.read(relationshipRepositoryProvider);
    final List<bool> shown = await Future.wait(<Future<bool>>[
      for (final GuardianRelationship r in protecting)
        _attempt(repository.updateGuardianIdentity(r.id, displayName: name, email: me.email), limit),
      for (final GuardianRelationship r in guardians ?? const <GuardianRelationship>[])
        _attempt(repository.updateProtectedPersonIdentity(r.id, displayName: name), limit),
    ]);
    _ref.invalidate(currentAppUserProvider);
    if (!confirmed) return NameChange.unconfirmed;
    return guardians != null && !shown.contains(false) ? NameChange.everywhere : NameChange.partly;
  }

  /// Null when they couldn't be loaded.
  Future<List<GuardianRelationship>?> _guardians() async {
    try {
      return await _ref.read(myGuardiansProvider.future).timeout(const Duration(seconds: 5));
    } catch (_) {
      return null;
    }
  }

  static Future<bool> _attempt(Future<void> write, Duration limit) async {
    try {
      await write.timeout(limit);
      return true;
    } catch (_) {
      return false;
    }
  }
}
