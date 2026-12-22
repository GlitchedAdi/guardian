import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/providers/auth_providers.dart';
import '../controllers/location_sharers.dart';
import '../models/location_models.dart';
import '../repositories/location_repository.dart';
import '../services/device_location_source.dart';

final deviceLocationSourceProvider = Provider<DeviceLocationSource>((ref) {
  return GeolocatorLocationSource();
});

final locationRepositoryProvider = Provider<LocationRepository>((ref) {
  return FirestoreLocationRepository(ref.watch(firestoreProvider));
});

/// The clock used for "x minutes ago" (overridable in tests). Everyone
/// watching it rebuilds each minute and when the app comes back, so an old
/// value never keeps looking recent.
final locationClockProvider = Provider.autoDispose<DateTime Function()>((ref) {
  final Timer minute = Timer(const Duration(minutes: 1), ref.invalidateSelf);
  final AppLifecycleListener lifecycle = AppLifecycleListener(onResume: ref.invalidateSelf);
  ref.onDispose(() {
    minute.cancel();
    lifecycle.dispose();
  });
  return _Clock().now;
});

/// A new instance's [now] differs from the last one's, which is what tells
/// watchers to rebuild.
class _Clock {
  DateTime now() => DateTime.now();
}

/// A protected person's sharing state for one relationship (null = nothing shared).
/// Readable only by the relationship's participants while it is accepted.
final protectedPersonShareProvider = StreamProvider.autoDispose
    .family<ProtectedPersonLocationShare?, String>((ref, String relationshipId) {
  return ref.watch(locationRepositoryProvider).watchProtectedPersonShare(relationshipId);
});

/// The last location the guardian shared through one relationship. Its age and
/// whether it still updates are theirs to know: see [LocationText.fromGuardian].
final guardianSharedLocationProvider =
    StreamProvider.autoDispose.family<SharedLocation?, String>((ref, String relationshipId) {
  return ref.watch(locationRepositoryProvider).watchGuardianLocation(relationshipId);
});

/// Whether this device can provide a location now (no prompt). Invalidate to
/// re-check, e.g. when the app resumes from system settings.
final locationAccessProvider = FutureProvider.autoDispose<LocationAccess>((ref) {
  return ref.watch(deviceLocationSourceProvider).checkAccess();
});

/// The protected person's periodic sharer for one connection, alive while
/// its runner is.
final protectedPersonLocationSharerProvider =
    Provider.autoDispose.family<ProtectedPersonLocationSharer, String>((ref, String relationshipId) {
  final ProtectedPersonLocationSharer sharer = ProtectedPersonLocationSharer(
    repository: ref.watch(locationRepositoryProvider),
    source: ref.watch(deviceLocationSourceProvider),
  );
  ref.onDispose(sharer.dispose);
  return sharer;
});

/// The guardian's periodic sharer, alive while its runner is.
final guardianLocationSharerProvider = Provider.autoDispose<GuardianLocationSharer>((ref) {
  final GuardianLocationSharer sharer = GuardianLocationSharer(
    repository: ref.watch(locationRepositoryProvider),
    source: ref.watch(deviceLocationSourceProvider),
  );
  ref.onDispose(sharer.dispose);
  return sharer;
});
