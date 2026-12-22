import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether a guardian shares their own location. Kept on this device only:
/// the protected person can read the location's document, and must not learn
/// from it that sharing was turned off.
abstract class GuardianSharingStore {
  Future<bool> read(String uid);

  /// Throws when it couldn't be saved.
  Future<void> write(String uid, bool on);
}

class DeviceGuardianSharingStore implements GuardianSharingStore {
  static String key(String uid) => 'guardian_shares_location_$uid';

  @override
  Future<bool> read(String uid) async =>
      (await SharedPreferences.getInstance()).getBool(key(uid)) ?? false;

  @override
  Future<void> write(String uid, bool on) async {
    if (!await (await SharedPreferences.getInstance()).setBool(key(uid), on)) {
      throw StateError('Not saved');
    }
  }
}

final guardianSharingStoreProvider =
    Provider<GuardianSharingStore>((ref) => DeviceGuardianSharingStore());

/// The switch, by the guardian's uid: accounts on one device keep their own.
final guardianSharingProvider =
    AsyncNotifierProvider.family<GuardianSharing, bool, String>(GuardianSharing.new);

class GuardianSharing extends AsyncNotifier<bool> {
  GuardianSharing(this.uid);

  final String uid;

  @override
  Future<bool> build() async {
    try {
      return await ref.watch(guardianSharingStoreProvider).read(uid);
    } catch (_) {
      return false; // Never share without knowing that they chose to.
    }
  }

  /// Off takes effect at once, on only when it is saved. Returns whether it
  /// was saved: if not, an "off" may be forgotten when Guardian restarts.
  Future<bool> set(bool on) async {
    if (!on) state = const AsyncData<bool>(false);
    try {
      await ref.read(guardianSharingStoreProvider).write(uid, on);
      if (on) state = const AsyncData<bool>(true);
      return true;
    } catch (_) {
      return false;
    }
  }
}
