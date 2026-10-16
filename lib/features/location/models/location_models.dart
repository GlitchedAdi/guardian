import 'package:cloud_firestore/cloud_firestore.dart';

/// How often a protected person's device tries to send its location, and
/// when a location stops counting as recent.
///
/// The interval is an attempt, not a guarantee: updates only happen while
/// Guardian is open on the protected person's device, and the operating
/// system decides when a location fix is available. The fix's own
/// [SharedLocation.recordedAt] is always the authority on its age.
class LocationSharingPolicy {
  const LocationSharingPolicy._();

  static const Duration interval = Duration(minutes: 15);

  /// Two missed intervals: older than this, a location is shown as outdated.
  static const Duration staleAfter = Duration(minutes: 30);
}

/// A fix obtained from this device, before it is shared.
class DeviceLocation {
  const DeviceLocation({
    required this.latitude,
    required this.longitude,
    required this.recordedAt,
    this.accuracyMeters,
  });

  final double latitude;
  final double longitude;

  /// Radius of uncertainty, when the platform reports one.
  final double? accuracyMeters;

  /// When the device obtained the fix (not when it was sent).
  final DateTime recordedAt;
}

/// A location shared through a relationship: the latest only, never a history.
class SharedLocation {
  const SharedLocation({
    required this.latitude,
    required this.longitude,
    required this.recordedAt,
    this.accuracyMeters,
    this.receivedAt,
  });

  final double latitude;
  final double longitude;
  final double? accuracyMeters;

  /// When the sharer's device obtained the fix. The age shown to people.
  final DateTime recordedAt;

  /// When the server stored it (null while a local write is pending).
  final DateTime? receivedAt;

  /// Parses a stored location, or null when any required field is missing or
  /// out of range: a bad record is never shown as a place.
  static SharedLocation? fromMap(Map<String, dynamic>? map) {
    if (map == null) return null;
    final Object? lat = map['latitude'];
    final Object? lng = map['longitude'];
    final Object? recorded = map['recordedAt'];
    if (lat is! num || lng is! num || recorded is! Timestamp) return null;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return null;
    final Object? accuracy = map['accuracy'];
    final Object? updated = map['updatedAt'];
    return SharedLocation(
      latitude: lat.toDouble(),
      longitude: lng.toDouble(),
      recordedAt: recorded.toDate(),
      accuracyMeters: accuracy is num && accuracy >= 0 ? accuracy.toDouble() : null,
      receivedAt: updated is Timestamp ? updated.toDate() : null,
    );
  }

  bool isStale(DateTime now) => now.difference(recordedAt) > LocationSharingPolicy.staleAfter;

  @override
  bool operator ==(Object other) =>
      other is SharedLocation &&
      other.latitude == latitude &&
      other.longitude == longitude &&
      other.accuracyMeters == accuracyMeters &&
      other.recordedAt == recordedAt &&
      other.receivedAt == receivedAt;

  @override
  int get hashCode => Object.hash(latitude, longitude, accuracyMeters, recordedAt, receivedAt);
}

/// A protected person's sharing state for one relationship. It exists only
/// while they have chosen to share; [latest] is null until the first fix
/// arrives.
class ProtectedPersonLocationShare {
  const ProtectedPersonLocationShare({this.enabledAt, this.latest});

  /// When they turned sharing on (server time; null while pending).
  final DateTime? enabledAt;

  /// The latest location the server has confirmed storing (never a write
  /// still pending on this device). Stored is not the same as seen.
  final SharedLocation? latest;

  static ProtectedPersonLocationShare fromMap(Map<String, dynamic> map) {
    final Object? enabled = map['enabledAt'];
    return ProtectedPersonLocationShare(
      enabledAt: enabled is Timestamp ? enabled.toDate() : null,
      latest: SharedLocation.fromMap(map),
    );
  }
}

/// Whether this device can provide a location right now.
enum LocationAccess {
  granted,

  /// Not granted yet; asking may show the system prompt.
  denied,

  /// Refused permanently or restricted: only system settings can change it.
  deniedForever,

  /// Location services are switched off on the device.
  servicesDisabled,
}

/// Why a location could not be obtained or shared. Each case gets its own
/// honest message; none is reported as success.
enum LocationFailure {
  permissionDenied,
  permissionDeniedForever,
  servicesDisabled,
  timeout,
  unavailable,

  /// The server didn't confirm the write in time. It may still be queued and
  /// arrive later (the rules make sure an older location never replaces a
  /// newer one), so this says only that it isn't confirmed.
  network,

  /// The server refused the write. The response doesn't say why: the
  /// relationship may no longer be accepted, sharing may have been turned off
  /// elsewhere, or the fix wasn't newer than the stored one or its time was
  /// out of range. So no cause is claimed.
  refused,

  /// Nobody to share with (no accepted family members).
  noRecipients,
  writeFailed,
}

class LocationException implements Exception {
  const LocationException(this.failure);

  final LocationFailure failure;

  static LocationFailure forAccess(LocationAccess access) => switch (access) {
        LocationAccess.granted => LocationFailure.unavailable,
        LocationAccess.denied => LocationFailure.permissionDenied,
        LocationAccess.deniedForever => LocationFailure.permissionDeniedForever,
        LocationAccess.servicesDisabled => LocationFailure.servicesDisabled,
      };

  @override
  String toString() => 'LocationException(${failure.name})';
}
