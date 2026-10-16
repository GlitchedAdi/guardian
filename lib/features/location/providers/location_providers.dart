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

/// The clock used for "x minutes ago" (overridable in tests).
final locationClockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

/// A protected person's sharing state for one relationship (null = off).
/// Readable only by the relationship's participants while it is accepted.
final protectedPersonShareProvider = StreamProvider.autoDispose
    .family<ProtectedPersonLocationShare?, String>((ref, String relationshipId) {
  return ref.watch(locationRepositoryProvider).watchProtectedPersonShare(relationshipId);
});

/// The guardian's last manually shared location for one relationship.
final guardianSharedLocationProvider =
    StreamProvider.autoDispose.family<SharedLocation?, String>((ref, String relationshipId) {
  return ref.watch(locationRepositoryProvider).watchGuardianLocation(relationshipId);
});

/// Whether this device can provide a location now (no prompt). Invalidate to
/// re-check, e.g. when the app resumes from system settings.
final locationAccessProvider = FutureProvider.autoDispose<LocationAccess>((ref) {
  return ref.watch(deviceLocationSourceProvider).checkAccess();
});

/// The protected person's periodic sharer, alive while its screen is.
final protectedPersonLocationSharerProvider =
    Provider.autoDispose<ProtectedPersonLocationSharer>((ref) {
  final ProtectedPersonLocationSharer sharer = ProtectedPersonLocationSharer(
    repository: ref.watch(locationRepositoryProvider),
    source: ref.watch(deviceLocationSourceProvider),
  );
  ref.onDispose(sharer.dispose);
  return sharer;
});

final guardianLocationSharerProvider = Provider<GuardianLocationSharer>((ref) {
  return GuardianLocationSharer(
    repository: ref.watch(locationRepositoryProvider),
    source: ref.watch(deviceLocationSourceProvider),
  );
});
