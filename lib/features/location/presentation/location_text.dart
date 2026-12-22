import 'dart:math' as math;

import 'package:flutter/material.dart' show DateUtils;
import 'package:intl/intl.dart';

import '../models/location_models.dart';

/// Wording for location data. A protected person's location is shown with its
/// age, or with when they paused; a guardian's never is ([fromGuardian]).
/// Nothing says "live" or "current".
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

  /// All a protected person is told about a guardian's location, whether or
  /// not it still updates: the guardian decided not to share that, and these
  /// words keep anyone from taking it for where they are now.
  static const String fromGuardian = 'Last shared location. They may be somewhere else now.';

  /// "10:51 PM", with the day when it isn't today.
  static String clock(DateTime at, DateTime now) => DateUtils.isSameDay(at, now)
      ? DateFormat.jm().format(at)
      : '${DateFormat.jm().format(at)} on ${DateFormat.MMMd().format(at)}';

  static String pausedAt(DateTime at, DateTime now) => 'Paused at ${clock(at, now)}';

  /// Why there is no location, when that is because they paused first.
  static String? pausedWithout(ProtectedPersonLocationShare? share, DateTime now) =>
      switch (share?.pausedAt) {
        final DateTime at => '${pausedAt(at, now)}. No location was sent before that.',
        null => null,
      };

  /// How old the location is as a sentence; an old one says it is outdated,
  /// and a paused one when.
  static String lastLocation(SharedLocation location, DateTime now) {
    if (location.pausedAt case final DateTime at) {
      return '${pausedAt(at, now)}. Last location from ${clock(location.recordedAt, now)}.';
    }
    final String when = age(location.recordedAt, now);
    return location.isStale(now) ? 'Outdated: last location $when.' : 'Last location $when.';
  }

  /// How far off the pin may be, or null when the device didn't say.
  static String? accuracy(SharedLocation location) {
    final double? metres = location.accuracyMeters;
    if (metres == null) return null;
    if (metres >= 1000) return 'They could be up to ${(metres / 1000).toStringAsFixed(1)} km from the pin.';
    return 'They could be up to ${math.max(1, metres.round())} metres from the pin.';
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

  /// [place] for a narrow column: breaks only between the two coordinates,
  /// and gives the uncertainty only when it's large enough to mislead.
  static String shortPlace(SharedLocation location) {
    final String where = coordinates(location.latitude, location.longitude)
        .replaceAll('° ', '°\u00A0');
    final double accuracy = location.accuracyMeters ?? 0;
    return accuracy <= 100 ? where : '$where (within\u00A0${accuracy.round()}\u00A0m)';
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
          'Couldn\'t confirm your location was sent. Check your connection.',
        LocationFailure.refused => 'Your location update wasn\'t accepted.',
        LocationFailure.noRecipients => 'Connect a family member before sharing your location.',
        LocationFailure.writeFailed => 'Couldn\'t share your location. Try again.',
      };
}
