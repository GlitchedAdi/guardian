import 'dart:async';

import 'package:geolocator/geolocator.dart';

import '../models/location_models.dart';

/// Where location fixes come from. Widgets never talk to the platform
/// location APIs directly; tests use a fake.
abstract class DeviceLocationSource {
  /// Current access, without prompting.
  Future<LocationAccess> checkAccess();

  /// Asks for permission when it can still be asked (may show a prompt).
  Future<LocationAccess> requestAccess();

  /// One fix. Throws [LocationException] with the specific reason.
  Future<DeviceLocation> currentLocation();

  Future<bool> openAppSettings();

  Future<bool> openLocationSettings();
}

/// [DeviceLocationSource] backed by geolocator. When-in-use permission and
/// single fixes only: no streams, no background location.
class GeolocatorLocationSource implements DeviceLocationSource {
  GeolocatorLocationSource([GeolocatorPlatform? platform])
      : _platform = platform ?? GeolocatorPlatform.instance;

  final GeolocatorPlatform _platform;

  static const Duration fixTimeLimit = Duration(seconds: 30);

  static LocationAccess _fromPermission(LocationPermission permission) => switch (permission) {
        LocationPermission.whileInUse || LocationPermission.always => LocationAccess.granted,
        LocationPermission.deniedForever => LocationAccess.deniedForever,
        LocationPermission.denied || LocationPermission.unableToDetermine => LocationAccess.denied,
      };

  @override
  Future<LocationAccess> checkAccess() async {
    if (!await _platform.isLocationServiceEnabled()) return LocationAccess.servicesDisabled;
    return _fromPermission(await _platform.checkPermission());
  }

  @override
  Future<LocationAccess> requestAccess() async {
    if (!await _platform.isLocationServiceEnabled()) return LocationAccess.servicesDisabled;
    final LocationAccess current = _fromPermission(await _platform.checkPermission());
    if (current != LocationAccess.denied) return current;
    try {
      return _fromPermission(await _platform.requestPermission());
    } on PermissionRequestInProgressException {
      return LocationAccess.denied;
    }
  }

  Future<DeviceLocation>? _pending;

  /// Callers at the same time (sharing with two guardians, an alert) get the
  /// same fix: on iOS a second request makes the first one never answer.
  @override
  Future<DeviceLocation> currentLocation() =>
      _pending ??= _requestLocation().whenComplete(() => _pending = null);

  Future<DeviceLocation> _requestLocation() async {
    final Position position;
    try {
      position = await _platform.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: fixTimeLimit,
        ),
      );
    } on LocationServiceDisabledException {
      throw const LocationException(LocationFailure.servicesDisabled);
    } on PermissionDeniedException {
      throw const LocationException(LocationFailure.permissionDenied);
    } on TimeoutException {
      throw const LocationException(LocationFailure.timeout);
    } catch (_) {
      throw const LocationException(LocationFailure.unavailable);
    }
    if (position.latitude.isNaN ||
        position.longitude.isNaN ||
        position.latitude.abs() > 90 ||
        position.longitude.abs() > 180) {
      throw const LocationException(LocationFailure.unavailable);
    }
    return DeviceLocation(
      latitude: position.latitude,
      longitude: position.longitude,
      accuracyMeters: position.accuracy >= 0 && position.accuracy.isFinite ? position.accuracy : null,
      recordedAt: position.timestamp,
    );
  }

  @override
  Future<bool> openAppSettings() => _platform.openAppSettings();

  @override
  Future<bool> openLocationSettings() => _platform.openLocationSettings();
}
