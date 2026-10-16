import '../models/location_models.dart';

/// Wording for location data. Every location is shown with its age; nothing
/// says "live" or "current".
class LocationText {
  const LocationText._();

  /// "just now", "4 minutes ago", "2 hours ago", "3 days ago".
  static String age(DateTime recordedAt, DateTime now) {
    final Duration d = now.difference(recordedAt);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} ${d.inMinutes == 1 ? 'minute' : 'minutes'} ago';
    if (d.inHours < 24) return '${d.inHours} ${d.inHours == 1 ? 'hour' : 'hours'} ago';
    return '${d.inDays} ${d.inDays == 1 ? 'day' : 'days'} ago';
  }

  /// "12.9716° N, 77.5946° E" (about 11 m of precision).
  static String coordinates(double latitude, double longitude) {
    final String lat = '${latitude.abs().toStringAsFixed(4)}° ${latitude >= 0 ? 'N' : 'S'}';
    final String lng = '${longitude.abs().toStringAsFixed(4)}° ${longitude >= 0 ? 'E' : 'W'}';
    return '$lat, $lng';
  }

  /// Coordinates with their uncertainty, when known: "… (within 15 m)".
  static String place(SharedLocation location) {
    final String where = coordinates(location.latitude, location.longitude);
    final double? accuracy = location.accuracyMeters;
    return accuracy == null ? where : '$where (within ${accuracy.round()} m)';
  }

  /// The honest message for a failure, in the app's plain voice.
  static String failure(LocationFailure failure) => switch (failure) {
        LocationFailure.permissionDenied =>
          'Location access is required for Guardian to share your location.',
        LocationFailure.permissionDeniedForever =>
          'Location access for Guardian is turned off. You can allow it in your device settings.',
        LocationFailure.servicesDisabled => 'Location services are turned off on this device.',
        LocationFailure.timeout => 'Getting your location took too long. Try again.',
        LocationFailure.unavailable => 'Your location isn\'t available right now.',
        LocationFailure.network =>
          'Couldn\'t reach Guardian to send your location. Check your connection.',
        LocationFailure.notPermitted => 'This connection no longer allows location sharing.',
        LocationFailure.noRecipients => 'Connect a family member before sharing your location.',
        LocationFailure.writeFailed => 'Couldn\'t share your location. Try again.',
      };
}
