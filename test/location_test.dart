// Phase 13: location sharing below the UI. Models refuse bad records, text
// never says "live", the geolocator mapping reports each failure honestly,
// repository writes have exactly the shapes firestore.rules allows (the rules
// side is proven in firestore_rules_test/), and the sharers never fake
// success, never overlap and never send after sharing stops.
// ignore_for_file: subtype_of_sealed_class
import 'dart:async';
import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:guardian/features/location/controllers/location_sharers.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/presentation/location_text.dart';
import 'package:guardian/features/location/providers/guardian_sharing.dart';
import 'package:guardian/features/location/repositories/location_repository.dart';
import 'package:guardian/features/location/services/device_location_source.dart';

import 'support/location_fakes.dart';

final DateTime _t = DateTime(2026, 5, 1, 12);

DeviceLocation _fix({double lat = 12.9716, double lng = 77.5946, double? accuracy = 15, DateTime? at}) =>
    DeviceLocation(latitude: lat, longitude: lng, accuracyMeters: accuracy, recordedAt: at ?? _t);

// ── A recording Firestore (only what FirestoreLocationRepository uses) ───────

class _Op {
  _Op(this.kind, this.path, [this.data]);
  final String kind; // set | update | delete
  final String path;
  final Map<String, dynamic>? data;
}

class _Db implements FirebaseFirestore {
  final List<_Op> writes = <_Op>[];
  final List<List<_Op>> commits = <List<_Op>>[];
  final Map<String, StreamController<DocumentSnapshot<Map<String, dynamic>>>> watchers =
      <String, StreamController<DocumentSnapshot<Map<String, dynamic>>>>{};

  /// Thrown by the next write or commit.
  Object? error;

  /// When set, writes never complete (to exercise the timeout).
  bool hang = false;

  Future<void> _complete() {
    if (hang) return Completer<void>().future;
    final Object? e = error;
    if (e != null) return Future<void>.error(e);
    return Future<void>.value();
  }

  /// Listen options per watched path.
  final Map<String, bool> includeMetadataChanges = <String, bool>{};

  /// [pending]: the snapshot carries this device's own unconfirmed write.
  void emit(String path, Map<String, dynamic>? data, {bool pending = false}) =>
      watchers[path]!.add(_Snap(data, pending: pending));

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _Collection(this, path);

  @override
  WriteBatch batch() => _Batch(this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Collection implements CollectionReference<Map<String, dynamic>> {
  _Collection(this._db, this.path);
  final _Db _db;

  @override
  final String path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) => _Doc(_db, '$path/$id');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this._db, this.path);
  final _Db _db;

  @override
  final String path;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _Collection(_db, '$path/$collectionPath');

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) {
    _db.writes.add(_Op('set', path, data));
    return _db._complete();
  }

  @override
  Future<void> update(Map<Object, Object?> data) {
    _db.writes.add(_Op('update', path, data.cast<String, dynamic>()));
    return _db._complete();
  }

  @override
  Future<void> delete() {
    _db.writes.add(_Op('delete', path));
    return _db._complete();
  }

  @override
  Stream<DocumentSnapshot<Map<String, dynamic>>> snapshots({
    bool includeMetadataChanges = false,
    ListenSource source = ListenSource.defaultSource,
  }) {
    _db.includeMetadataChanges[path] = includeMetadataChanges;
    return (_db.watchers[path] ??= StreamController<DocumentSnapshot<Map<String, dynamic>>>.broadcast())
        .stream;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Snap implements DocumentSnapshot<Map<String, dynamic>> {
  _Snap(this._data, {bool pending = false}) : metadata = _Meta(pending);
  final Map<String, dynamic>? _data;

  @override
  final SnapshotMetadata metadata;

  @override
  Map<String, dynamic>? data() => _data;

  @override
  bool get exists => _data != null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Meta implements SnapshotMetadata {
  _Meta(this.hasPendingWrites);

  @override
  final bool hasPendingWrites;

  @override
  bool get isFromCache => hasPendingWrites;
}

class _Batch implements WriteBatch {
  _Batch(this._db);
  final _Db _db;
  final List<_Op> _ops = <_Op>[];

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) =>
      _ops.add(_Op('set', document.path, data as Map<String, dynamic>));

  @override
  void delete(DocumentReference<Object?> document) => _ops.add(_Op('delete', document.path));

  @override
  Future<void> commit() {
    _db.commits.add(_ops);
    return _db._complete();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ── A scripted geolocator platform ───────────────────────────────────────────

class _Platform extends GeolocatorPlatform {
  bool servicesOn = true;
  LocationPermission permission = LocationPermission.whileInUse;
  LocationPermission afterRequest = LocationPermission.whileInUse;
  Object? positionError;
  Position? position;
  int requests = 0;
  int positionRequests = 0;
  Completer<void>? gate;
  LocationSettings? lastSettings;

  @override
  Future<bool> isLocationServiceEnabled() async => servicesOn;

  @override
  Future<LocationPermission> checkPermission() async => permission;

  @override
  Future<LocationPermission> requestPermission() async {
    requests++;
    return permission = afterRequest;
  }

  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) async {
    lastSettings = locationSettings;
    positionRequests++;
    if (gate != null) await gate!.future;
    if (positionError != null) throw positionError!;
    return position!;
  }
}

Position _position({double lat = 1.5, double lng = 2.5, double accuracy = 12, DateTime? at}) => Position(
      latitude: lat,
      longitude: lng,
      timestamp: at ?? _t,
      accuracy: accuracy,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

// ── A controllable periodic timer ────────────────────────────────────────────

class _Timer implements Timer {
  _Timer(this.duration, this.callback);
  final Duration duration;
  final void Function(Timer) callback;
  bool cancelled = false;

  void fire() => callback(this);

  @override
  void cancel() => cancelled = true;

  @override
  bool get isActive => !cancelled;

  @override
  int get tick => 0;
}

void main() {
  group('SharedLocation.fromMap: a bad record is never shown as a place', () {
    Map<String, dynamic> stored() => <String, dynamic>{
          'latitude': 12.5,
          'longitude': -70.25,
          'accuracy': 20,
          'recordedAt': Timestamp.fromDate(_t),
          'updatedAt': Timestamp.fromDate(_t.add(const Duration(seconds: 3))),
        };

    test('a valid record parses, with both times kept apart', () {
      final SharedLocation l = SharedLocation.fromMap(stored())!;
      expect(l.latitude, 12.5);
      expect(l.longitude, -70.25);
      expect(l.accuracyMeters, 20);
      expect(l.recordedAt, _t);
      expect(l.receivedAt, _t.add(const Duration(seconds: 3)));
    });

    test('missing or wrong-typed fields give null', () {
      expect(SharedLocation.fromMap(null), isNull);
      for (final String key in <String>['latitude', 'longitude', 'recordedAt']) {
        expect(SharedLocation.fromMap(stored()..remove(key)), isNull, reason: key);
      }
      expect(SharedLocation.fromMap(stored()..['recordedAt'] = 12345), isNull);
      expect(SharedLocation.fromMap(stored()..['latitude'] = '12.5'), isNull);
    });

    test('out-of-range coordinates give null', () {
      expect(SharedLocation.fromMap(stored()..['latitude'] = 90.01), isNull);
      expect(SharedLocation.fromMap(stored()..['latitude'] = -91), isNull);
      expect(SharedLocation.fromMap(stored()..['longitude'] = 180.5), isNull);
      expect(SharedLocation.fromMap(stored()..['longitude'] = -181), isNull);
    });

    test('accuracy is optional; a nonsensical one is dropped, not shown', () {
      expect(SharedLocation.fromMap(stored()..remove('accuracy'))!.accuracyMeters, isNull);
      expect(SharedLocation.fromMap(stored()..['accuracy'] = -1)!.accuracyMeters, isNull);
      expect(SharedLocation.fromMap(stored()..['accuracy'] = null)!.accuracyMeters, isNull);
    });

    test('a pending server time leaves receivedAt null; recordedAt still rules', () {
      final SharedLocation l = SharedLocation.fromMap(stored()..['updatedAt'] = null)!;
      expect(l.receivedAt, isNull);
      expect(l.recordedAt, _t);
    });

    test('stale after two missed intervals (30 minutes), by recordedAt', () {
      final SharedLocation l = SharedLocation.fromMap(stored())!;
      expect(LocationSharingPolicy.interval, const Duration(minutes: 15));
      expect(LocationSharingPolicy.staleAfter, const Duration(minutes: 30));
      expect(l.isStale(_t.add(const Duration(minutes: 30))), isFalse);
      expect(l.isStale(_t.add(const Duration(minutes: 30, seconds: 1))), isTrue);
    });

    test('a consent-only document: sharing on, no location yet', () {
      final ProtectedPersonLocationShare share = ProtectedPersonLocationShare.fromMap(<String, dynamic>{
        'enabledAt': Timestamp.fromDate(_t),
        'updatedAt': Timestamp.fromDate(_t),
      });
      expect(share.enabledAt, _t);
      expect(share.latest, isNull);
      expect(ProtectedPersonLocationShare.fromMap(stored()).latest, isNotNull);
    });
  });

  group('LocationText', () {
    test('age is relative and never "live"', () {
      String age(Duration d) => LocationText.age(_t.subtract(d), _t);
      expect(age(Duration.zero), 'just now');
      expect(age(const Duration(seconds: 59)), 'just now');
      expect(age(const Duration(minutes: 1)), '1 minute ago');
      expect(age(const Duration(minutes: 42)), '42 minutes ago');
      expect(age(const Duration(hours: 1)), '1 hour ago');
      expect(age(const Duration(hours: 5)), '5 hours ago');
      expect(age(const Duration(days: 1)), '1 day ago');
      expect(age(const Duration(days: 3)), '3 days ago');
    });

    test('paused: when, and when the location is from; the day when it isn\'t today', () {
      SharedLocation paused(DateTime at) => SharedLocation(
            latitude: 1, longitude: 2, recordedAt: at.subtract(const Duration(minutes: 3)), pausedAt: at);
      final DateTime at = DateTime(2026, 5, 1, 22, 51);
      final String line = LocationText.lastLocation(paused(at), DateTime(2026, 5, 1, 22, 55));
      expect(line.replaceAll('\u202F', ' '), 'Paused at 10:51 PM. Last location from 10:48 PM.');
      final String later = LocationText.lastLocation(paused(at), DateTime(2026, 5, 3));
      expect(later.replaceAll('\u202F', ' '),
          'Paused at 10:51 PM on May 1. Last location from 10:48 PM on May 1.');
      expect(paused(at).isOld(at), isTrue);
      expect(paused(at).isStale(at), isFalse);
    });

    test('a guardian\'s location: neutral words, no time and no pause', () {
      expect(LocationText.fromGuardian, 'Last shared location. They may be somewhere else now.');
      expect(LocationText.fromGuardian, isNot(matches(RegExp(r'\d|ago|paused|outdated', caseSensitive: false))));
    });

    test('coordinates name their hemisphere; accuracy is rounded', () {
      expect(LocationText.coordinates(12.97164, 77.59456), '12.9716° N, 77.5946° E');
      expect(LocationText.coordinates(-33.8688, -151.2093), '33.8688° S, 151.2093° W');
      final SharedLocation l = SharedLocation(latitude: 1, longitude: 2, accuracyMeters: 14.6, recordedAt: _t);
      expect(LocationText.place(l), '1.0000° N, 2.0000° E (within 15 m)');
      expect(LocationText.shortPlace(l), '1.0000°\u00A0N, 2.0000°\u00A0E');
      final SharedLocation rough = SharedLocation(
          latitude: 1, longitude: 2, accuracyMeters: 1500, recordedAt: DateTime(2026));
      expect(LocationText.shortPlace(rough), contains('within\u00A01500\u00A0m'));
      expect(LocationText.place(SharedLocation(latitude: 1, longitude: 2, recordedAt: _t)),
          '1.0000° N, 2.0000° E');
    });

    test('every failure has its own honest message', () {
      final Set<String> messages = <String>{
        for (final LocationFailure f in LocationFailure.values) LocationText.failure(f),
      };
      expect(messages, hasLength(LocationFailure.values.length));
      for (final String m in messages) {
        expect(m.toLowerCase(), isNot(contains('shared successfully')));
        expect(m.toLowerCase(), isNot(contains('live')));
      }
    });
  });

  test('simultaneous callers share one platform request (iOS answers only the last)', () async {
    final _Platform platform = _Platform()
      ..position = _position()
      ..gate = Completer<void>();
    final GeolocatorLocationSource source = GeolocatorLocationSource(platform);
    final Future<List<DeviceLocation>> both =
        Future.wait(<Future<DeviceLocation>>[source.currentLocation(), source.currentLocation()]);
    platform.gate!.complete();
    expect((await both).map((DeviceLocation l) => l.latitude), <double>[1.5, 1.5]);
    expect(platform.positionRequests, 1);
    await source.currentLocation();
    expect(platform.positionRequests, 2, reason: 'later callers get a new fix');
    platform.positionError = StateError('x');
    await expectLater(source.currentLocation(), throwsA(isA<LocationException>()));
    platform.positionError = null;
    expect((await source.currentLocation()).latitude, 1.5, reason: 'a failure isn\'t kept');
  });

  group('GeolocatorLocationSource: permission and failures, mapped honestly', () {
    late _Platform platform;
    late GeolocatorLocationSource source;
    setUp(() {
      platform = _Platform();
      source = GeolocatorLocationSource(platform);
    });

    test('checkAccess maps every state, and never prompts', () async {
      expect(await source.checkAccess(), LocationAccess.granted);
      platform.permission = LocationPermission.always;
      expect(await source.checkAccess(), LocationAccess.granted);
      platform.permission = LocationPermission.denied;
      expect(await source.checkAccess(), LocationAccess.denied);
      platform.permission = LocationPermission.unableToDetermine;
      expect(await source.checkAccess(), LocationAccess.denied);
      platform.permission = LocationPermission.deniedForever;
      expect(await source.checkAccess(), LocationAccess.deniedForever);
      platform.servicesOn = false;
      expect(await source.checkAccess(), LocationAccess.servicesDisabled);
      expect(platform.requests, 0);
    });

    test('requestAccess prompts only when it still can', () async {
      platform.permission = LocationPermission.denied;
      expect(await source.requestAccess(), LocationAccess.granted);
      expect(platform.requests, 1);

      platform.permission = LocationPermission.deniedForever;
      expect(await source.requestAccess(), LocationAccess.deniedForever);
      platform.permission = LocationPermission.whileInUse;
      expect(await source.requestAccess(), LocationAccess.granted);
      platform.servicesOn = false;
      platform.permission = LocationPermission.denied;
      expect(await source.requestAccess(), LocationAccess.servicesDisabled);
      expect(platform.requests, 1);
    });

    test('a refused prompt stays refused', () async {
      platform
        ..permission = LocationPermission.denied
        ..afterRequest = LocationPermission.denied;
      expect(await source.requestAccess(), LocationAccess.denied);
    });

    test('one fix: device time is recordedAt; a single bounded request', () async {
      final DateTime deviceTime = DateTime(2026, 5, 1, 11, 58);
      platform.position = _position(at: deviceTime);
      final DeviceLocation fix = await source.currentLocation();
      expect(fix.latitude, 1.5);
      expect(fix.longitude, 2.5);
      expect(fix.accuracyMeters, 12);
      expect(fix.recordedAt, deviceTime);
      expect(platform.lastSettings!.timeLimit, GeolocatorLocationSource.fixTimeLimit);
    });

    test('each platform failure has its own reason', () async {
      Future<LocationFailure?> failureFor(Object error) async {
        platform.positionError = error;
        try {
          await source.currentLocation();
          return null;
        } on LocationException catch (e) {
          return e.failure;
        }
      }

      expect(await failureFor(const LocationServiceDisabledException()), LocationFailure.servicesDisabled);
      expect(await failureFor(const PermissionDeniedException('no')), LocationFailure.permissionDenied);
      expect(await failureFor(TimeoutException('slow')), LocationFailure.timeout);
      expect(await failureFor(StateError('?')), LocationFailure.unavailable);
    });

    test('an impossible position is refused, not shared', () async {
      platform.position = _position(lat: double.nan);
      await expectLater(source.currentLocation(), throwsA(isA<LocationException>()));
      platform.position = _position(lat: 91);
      await expectLater(source.currentLocation(), throwsA(isA<LocationException>()));
      platform.position = _position(accuracy: -1);
      expect((await source.currentLocation()).accuracyMeters, isNull);
    });
  });

  group('FirestoreLocationRepository: the shapes the rules allow', () {
    late _Db db;
    late FirestoreLocationRepository repo;
    setUp(() {
      db = _Db();
      repo = FirestoreLocationRepository(db);
    });

    const String pp = 'guardian_relationships/r1/locations/protectedPerson';

    test('turning sharing on writes consent only: server times, no coordinates', () async {
      await repo.enableProtectedPersonSharing('r1');
      expect(db.writes, hasLength(1));
      final _Op op = db.writes.single;
      expect(op.kind, 'set');
      expect(op.path, pp);
      expect(op.data!.keys.toSet(), <String>{'enabledAt', 'updatedAt'});
      expect(op.data!.values, everyElement(isA<FieldValue>()));
    });

    test('a fix is an update (never a set that could recreate consent)', () async {
      await repo.recordProtectedPersonLocation('r1', _fix());
      final _Op op = db.writes.single;
      expect(op.kind, 'update');
      expect(op.path, pp);
      expect(op.data!.keys.toSet(), <String>{'latitude', 'longitude', 'accuracy', 'recordedAt', 'updatedAt'});
      expect(op.data!['latitude'], 12.9716);
      expect(op.data!['longitude'], 77.5946);
      expect(op.data!['accuracy'], 15);
      expect(op.data!['recordedAt'], Timestamp.fromDate(_t));
      expect(op.data!['updatedAt'], isA<FieldValue>());
    });

    test('pausing and resuming touch only pausedAt, with the server\'s time', () async {
      await repo.pauseProtectedPersonSharing('r1');
      await repo.resumeProtectedPersonSharing('r1');
      expect(db.writes.map((_Op o) => (o.kind, o.path)), everyElement(('update', pp)));
      expect(db.writes.map((_Op o) => o.data), <Map<String, dynamic>>[
        <String, dynamic>{'pausedAt': FieldValue.serverTimestamp()},
        <String, dynamic>{'pausedAt': FieldValue.delete()},
      ]);
    });

    test('removing a guardian\'s location deletes it for everyone at once', () async {
      await repo.removeGuardianLocation(<String>['r1', 'r2']);
      expect(db.commits.single.map((_Op o) => (o.kind, o.path)), <(String, String)>[
        ('delete', 'guardian_relationships/r1/locations/guardian'),
        ('delete', 'guardian_relationships/r2/locations/guardian'),
      ]);
    });

    test('removing deletes the document (and its location)', () async {
      await repo.disableProtectedPersonSharing('r1');
      expect(db.writes.single.kind, 'delete');
      expect(db.writes.single.path, pp);
    });

    test('a guardian share is one atomic batch, one document per relationship', () async {
      await repo.shareGuardianLocation(<String>['r1', 'r2'], _fix(accuracy: null));
      expect(db.writes, isEmpty);
      expect(db.commits, hasLength(1));
      final List<_Op> ops = db.commits.single;
      expect(ops.map((_Op o) => o.path), <String>[
        'guardian_relationships/r1/locations/guardian',
        'guardian_relationships/r2/locations/guardian',
      ]);
      for (final _Op op in ops) {
        expect(op.kind, 'set');
        expect(op.data!.keys.toSet(), <String>{'latitude', 'longitude', 'accuracy', 'recordedAt', 'updatedAt'});
        expect(op.data!['accuracy'], isNull);
      }
    });

    test('no recipients: nothing is written', () async {
      await expectLater(
        repo.shareGuardianLocation(const <String>[], _fix()),
        throwsA(isA<LocationException>().having((LocationException e) => e.failure, 'failure',
            LocationFailure.noRecipients)),
      );
      expect(db.commits, isEmpty);
    });

    test('no uid, email or relationship identity is ever written; paths hold no coordinates', () async {
      await repo.enableProtectedPersonSharing('r1');
      await repo.recordProtectedPersonLocation('r1', _fix());
      await repo.shareGuardianLocation(<String>['r1'], _fix());
      await repo.disableProtectedPersonSharing('r1');
      final List<_Op> all = <_Op>[...db.writes, ...db.commits.expand((List<_Op> c) => c)];
      for (final _Op op in all) {
        expect(op.path, matches(RegExp(r'^guardian_relationships/r1/locations/(protectedPerson|guardian)$')));
        for (final String key in op.data?.keys ?? const <String>[]) {
          expect(<String>['uid', 'guardianUid', 'protectedPersonUid', 'email', 'name'], isNot(contains(key)));
        }
      }
    });

    test('server refusals and outages map to honest failures', () async {
      Future<LocationFailure?> failureFor(Object error) async {
        db.error = error;
        try {
          await repo.recordProtectedPersonLocation('r1', _fix());
          return null;
        } on LocationException catch (e) {
          return e.failure;
        }
      }

      FirebaseException fe(String code) => FirebaseException(plugin: 'cloud_firestore', code: code);
      expect(await failureFor(fe('permission-denied')), LocationFailure.refused);
      expect(await failureFor(fe('not-found')), LocationFailure.refused);
      expect(await failureFor(fe('unavailable')), LocationFailure.network);
      expect(await failureFor(fe('deadline-exceeded')), LocationFailure.network);
      expect(await failureFor(fe('internal')), LocationFailure.writeFailed);
      expect(await failureFor(fe('unauthenticated')), LocationFailure.writeFailed);
    });

    test('a refusal claims no cause: not closure, not sharing off, not expiry', () {
      final String refused = LocationText.failure(LocationFailure.refused).toLowerCase();
      for (final String claim in <String>[
        'no longer', 'ended', 'closed', 'removed', 'turned off', 'expired', 'not allowed', 'connection',
      ]) {
        expect(refused, isNot(contains(claim)), reason: claim);
      }
      final String network = LocationText.failure(LocationFailure.network).toLowerCase();
      expect(network, contains('confirm'), reason: 'a timed-out write may still arrive');
      expect(network, isNot(contains('not sent')));
    });

    test('watchers listen with metadata changes, so confirmation is seen', () async {
      final StreamSubscription<ProtectedPersonLocationShare?> a = repo.watchProtectedPersonShare('r1').listen((_) {});
      final StreamSubscription<SharedLocation?> b = repo.watchGuardianLocation('r1').listen((_) {});
      await pumpEventQueue();
      expect(db.includeMetadataChanges[pp], isTrue);
      expect(db.includeMetadataChanges['guardian_relationships/r1/locations/guardian'], isTrue);
      await a.cancel();
      await b.cancel();
    });

    Map<String, dynamic> stored(DateTime at, {double lat = 1.0, bool confirmed = true}) => <String, dynamic>{
          'enabledAt': Timestamp.fromDate(_t),
          'latitude': lat,
          'longitude': 2.0,
          'recordedAt': Timestamp.fromDate(at),
          // Firestore shows a pending server timestamp as null.
          'updatedAt': confirmed ? Timestamp.fromDate(at.add(const Duration(seconds: 1))) : null,
        };

    test("a pending local write is never shown as stored; it is once the server confirms it", () async {
      final DateTime older = _t;
      final DateTime newer = _t.add(const Duration(minutes: 15));
      final List<ProtectedPersonLocationShare?> seen = <ProtectedPersonLocationShare?>[];
      final StreamSubscription<ProtectedPersonLocationShare?> sub =
          repo.watchProtectedPersonShare('r1').listen(seen.add);
      db.emit(pp, stored(older));
      db.emit(pp, stored(newer, lat: 9.0, confirmed: false), pending: true);
      db.emit(pp, stored(newer, lat: 9.0));
      await pumpEventQueue();

      expect(seen.map((ProtectedPersonLocationShare? s) => s!.latest!.recordedAt), <DateTime>[older, older, newer]);
      expect(seen[1]!.latest!.latitude, 1.0, reason: 'the pending coordinates are not shown either');
      expect(seen[1]!.enabledAt, _t, reason: 'still on while the update is pending');
      expect(seen[2]!.latest!.latitude, 9.0);
      expect(seen[2]!.latest!.receivedAt, isNotNull);
      await sub.cancel();
    });

    test('a pause is known at once, and confirmed only with the server\'s time', () async {
      final List<ProtectedPersonLocationShare?> seen = <ProtectedPersonLocationShare?>[];
      final StreamSubscription<ProtectedPersonLocationShare?> sub =
          repo.watchProtectedPersonShare('r1').listen(seen.add);
      final DateTime at = _t.add(const Duration(minutes: 3));
      db.emit(pp, stored(_t));
      db.emit(pp, <String, dynamic>{...stored(_t), 'pausedAt': null}, pending: true);
      db.emit(pp, <String, dynamic>{...stored(_t), 'pausedAt': Timestamp.fromDate(at)});
      db.emit(pp, stored(_t));
      await pumpEventQueue();
      expect(seen.map((ProtectedPersonLocationShare? s) => (s!.paused, s.pausing, s.pausedAt)),
          <(bool, bool, DateTime?)>[(false, false, null), (true, true, null), (true, false, at), (false, false, null)]);
      expect(seen.map((ProtectedPersonLocationShare? s) => s!.latest!.pausedAt), <DateTime?>[null, null, at, null]);
      expect(seen.map((ProtectedPersonLocationShare? s) => s!.latest!.recordedAt), everyElement(_t));
      await sub.cancel();
    });

    test('a pending write the server refuses rolls back; the confirmed location never changed', () async {
      final List<ProtectedPersonLocationShare?> seen = <ProtectedPersonLocationShare?>[];
      final StreamSubscription<ProtectedPersonLocationShare?> sub =
          repo.watchProtectedPersonShare('r1').listen(seen.add);
      db.emit(pp, stored(_t));
      db.emit(pp, stored(_t.add(const Duration(minutes: 15)), confirmed: false), pending: true);
      db.emit(pp, stored(_t)); // Firestore's rollback after the refusal
      await pumpEventQueue();
      expect(seen.map((ProtectedPersonLocationShare? s) => s!.latest!.recordedAt), everyElement(_t));
      await sub.cancel();
    });

    test('with only a pending write known (e.g. restarted offline), no location is claimed', () async {
      final List<ProtectedPersonLocationShare?> seen = <ProtectedPersonLocationShare?>[];
      final StreamSubscription<ProtectedPersonLocationShare?> sub =
          repo.watchProtectedPersonShare('r1').listen(seen.add);
      db.emit(pp, stored(_t, confirmed: false), pending: true);
      await pumpEventQueue();
      expect(seen.single, isNotNull, reason: 'sharing is still on');
      expect(seen.single!.latest, isNull);
      await sub.cancel();
    });

    test("the guardian's own pending share is not shown until the server confirms it", () async {
      const String g = 'guardian_relationships/r1/locations/guardian';
      final List<SharedLocation?> seen = <SharedLocation?>[];
      final StreamSubscription<SharedLocation?> sub = repo.watchGuardianLocation('r1').listen(seen.add);
      db.emit(g, null);
      db.emit(g, stored(_t, confirmed: false), pending: true);
      db.emit(g, stored(_t));
      await pumpEventQueue();
      expect(seen[0], isNull);
      expect(seen[1], isNull, reason: 'pending: nothing confirmed yet');
      expect(seen[2]!.recordedAt, _t);
      await sub.cancel();
    });

    testWidgets('a write that never reaches the server is a network failure, not success', (tester) async {
      db.hang = true;
      LocationFailure? failure;
      bool done = false;
      unawaited(repo.recordProtectedPersonLocation('r1', _fix()).then((_) => done = true,
          onError: (Object e) => failure = (e as LocationException).failure));
      await tester.pump(FirestoreLocationRepository.writeTimeout - const Duration(seconds: 1));
      expect(failure, isNull);
      await tester.pump(const Duration(seconds: 2));
      expect(failure, LocationFailure.network);
      expect(done, isFalse);
    });

    test('watching: no document means sharing off; consent-only means waiting', () async {
      final List<ProtectedPersonLocationShare?> seen = <ProtectedPersonLocationShare?>[];
      final StreamSubscription<ProtectedPersonLocationShare?> sub =
          repo.watchProtectedPersonShare('r1').listen(seen.add);
      db.emit(pp, null);
      db.emit(pp, <String, dynamic>{'enabledAt': Timestamp.fromDate(_t), 'updatedAt': Timestamp.fromDate(_t)});
      db.emit(pp, <String, dynamic>{
        'enabledAt': Timestamp.fromDate(_t),
        'latitude': 1.0,
        'longitude': 2.0,
        'recordedAt': Timestamp.fromDate(_t),
      });
      await pumpEventQueue();
      expect(seen[0], isNull);
      expect(seen[1]!.latest, isNull);
      expect(seen[2]!.latest!.latitude, 1.0);
      await sub.cancel();
    });

    test("watching the guardian's location: a malformed record is no location", () async {
      final List<SharedLocation?> seen = <SharedLocation?>[];
      final StreamSubscription<SharedLocation?> sub = repo.watchGuardianLocation('r1').listen(seen.add);
      db.emit('guardian_relationships/r1/locations/guardian', <String, dynamic>{'latitude': 1.0});
      db.emit('guardian_relationships/r1/locations/guardian', null);
      await pumpEventQueue();
      expect(seen, <SharedLocation?>[null, null]);
      await sub.cancel();
    });
  });

  group('ProtectedPersonLocationSharer: periodic, foreground, honest', () {
    late FakeLocationRepository repo;
    late FakeDeviceLocationSource source;
    late List<_Timer> timers;
    late ProtectedPersonLocationSharer sharer;

    setUp(() {
      repo = FakeLocationRepository(shares: <String, ProtectedPersonLocationShare?>{
        'r1': ProtectedPersonLocationShare(enabledAt: _t),
      });
      source = FakeDeviceLocationSource(fix: _fix());
      timers = <_Timer>[];
      sharer = ProtectedPersonLocationSharer(
        repository: repo,
        source: source,
        periodicTimer: (Duration d, void Function(Timer) cb) {
          final _Timer t = _Timer(d, cb);
          timers.add(t);
          return t;
        },
      );
    });
    tearDown(() => sharer.dispose());

    test('starting attempts once right away, then every 15 minutes', () async {
      sharer.start('r1');
      await pumpEventQueue();
      expect(timers.single.duration, const Duration(minutes: 15));
      expect(repo.recorded, hasLength(1));
      expect(sharer.activity.value.lastSentAt, _t);
      expect(sharer.activity.value.lastFailure, isNull);

      source.fix = _fix(at: _t.add(const Duration(minutes: 15)));
      timers.single.fire();
      await pumpEventQueue();
      expect(repo.recorded, hasLength(2));
      expect(sharer.activity.value.lastSentAt, _t.add(const Duration(minutes: 15)));
    });

    test('start is idempotent for the same relationship', () async {
      sharer.start('r1');
      sharer.start('r1');
      await pumpEventQueue();
      expect(timers, hasLength(1));
      expect(source.fixes, 1);
    });

    test('stopping cancels the timer; nothing more is attempted', () async {
      sharer.start('r1');
      await pumpEventQueue();
      sharer.stop();
      expect(timers.single.cancelled, isTrue);
      expect(sharer.isRunning, isFalse);
      await sharer.attempt();
      expect(source.fixes, 1);
    });

    test('a fix that arrives after stopping is dropped, not sent', () async {
      source.gate = Completer<void>();
      sharer.start('r1');
      await pumpEventQueue();
      sharer.stop();
      source.gate!.complete();
      await pumpEventQueue();
      expect(repo.recorded, isEmpty);
      expect(sharer.activity.value.lastSentAt, isNull);
      expect(sharer.activity.value.inProgress, isFalse);
    });

    test('attempts never overlap', () async {
      source.gate = Completer<void>();
      sharer.start('r1');
      await pumpEventQueue();
      expect(sharer.activity.value.inProgress, isTrue);
      timers.single.fire();
      await sharer.attempt();
      expect(source.fixes, 1);
      source.gate!.complete();
      await pumpEventQueue();
      expect(repo.recorded, hasLength(1));
    });

    test('permission withdrawn in settings: no prompt, no write, an honest failure', () async {
      source.access = LocationAccess.denied;
      sharer.start('r1');
      await pumpEventQueue();
      expect(source.requests, 0, reason: 'periodic attempts never prompt');
      expect(source.fixes, 0);
      expect(repo.recorded, isEmpty);
      expect(sharer.activity.value.lastFailure, LocationFailure.permissionDenied);
      expect(sharer.activity.value.lastSentAt, isNull);
    });

    test('services off, timeout and unavailable fixes are reported, not faked', () async {
      for (final (LocationAccess access, LocationFailure? fixFailure, LocationFailure expected)
          in <(LocationAccess, LocationFailure?, LocationFailure)>[
        (LocationAccess.servicesDisabled, null, LocationFailure.servicesDisabled),
        (LocationAccess.deniedForever, null, LocationFailure.permissionDeniedForever),
        (LocationAccess.granted, LocationFailure.timeout, LocationFailure.timeout),
        (LocationAccess.granted, LocationFailure.unavailable, LocationFailure.unavailable),
      ]) {
        source
          ..access = access
          ..fixFailure = fixFailure;
        await sharer.attempt();
        sharer.start('r1');
        await pumpEventQueue();
        expect(sharer.activity.value.lastFailure, expected);
        expect(repo.recorded, isEmpty);
        sharer.stop();
      }
    });

    test('a refused or failed write keeps the last real send time', () async {
      sharer.start('r1');
      await pumpEventQueue();
      final DateTime second = _t.add(const Duration(minutes: 15));
      repo.failWith = LocationFailure.refused;
      source.fix = _fix(at: second);
      timers.single.fire();
      await pumpEventQueue();
      expect(sharer.activity.value.lastFailure, LocationFailure.refused);
      expect(sharer.activity.value.lastSentAt, _t, reason: 'the earlier fix is the last one sent');
      expect(sharer.activity.value.unconfirmedFixAt, second);

      repo.failWith = LocationFailure.network;
      timers.single.fire();
      await pumpEventQueue();
      expect(sharer.activity.value.lastFailure, LocationFailure.network);
      expect(sharer.activity.value.lastSentAt, _t);

      repo.failWith = null;
      timers.single.fire();
      await pumpEventQueue();
      expect(sharer.activity.value.lastFailure, isNull);
      expect(sharer.activity.value.unconfirmedFixAt, isNull);
      expect(sharer.activity.value.lastSentAt, second);
    });

    test('the send time moves only when the server confirms, never while the write is pending', () async {
      repo.gate = Completer<void>();
      sharer.start('r1');
      await pumpEventQueue();
      expect(repo.calls, <String>['record:r1'], reason: 'the write is in flight');
      expect(sharer.activity.value.inProgress, isTrue);
      expect(sharer.activity.value.lastSentAt, isNull);

      repo.gate!.complete();
      await pumpEventQueue();
      expect(sharer.activity.value.inProgress, isFalse);
      expect(sharer.activity.value.lastSentAt, _t);
      expect(sharer.activity.value.lastFailure, isNull);
    });

    test('a transient network failure, then recovery on the next attempt', () async {
      repo.failWith = LocationFailure.network;
      sharer.start('r1');
      await pumpEventQueue();
      expect(sharer.activity.value.lastFailure, LocationFailure.network);
      expect(sharer.activity.value.lastSentAt, isNull);
      expect(sharer.activity.value.unconfirmedFixAt, _t);

      repo.failWith = null;
      source.fix = _fix(at: _t.add(const Duration(minutes: 15)));
      timers.single.fire();
      await pumpEventQueue();
      expect(sharer.activity.value.lastFailure, isNull);
      expect(sharer.activity.value.lastSentAt, _t.add(const Duration(minutes: 15)));
    });

    test('a failure before any write (no fix) leaves nothing unconfirmed', () async {
      source.fixFailure = LocationFailure.timeout;
      sharer.start('r1');
      await pumpEventQueue();
      expect(sharer.activity.value.lastFailure, LocationFailure.timeout);
      expect(sharer.activity.value.unconfirmedFixAt, isNull);
      expect(repo.calls, isEmpty);
    });

    test('after dispose, nothing runs', () async {
      sharer.dispose();
      sharer.start('r1');
      await pumpEventQueue();
      expect(timers, isEmpty);
      expect(source.fixes, 0);
      sharer = ProtectedPersonLocationSharer(repository: repo, source: source); // for tearDown
    });
  });

  group('GuardianLocationSharer: periodic, one fix for everyone', () {
    late FakeLocationRepository repo;
    late FakeDeviceLocationSource source;
    late List<_Timer> timers;
    late GuardianLocationSharer sharer;
    setUp(() {
      repo = FakeLocationRepository();
      source = FakeDeviceLocationSource(fix: _fix());
      timers = <_Timer>[];
      sharer = GuardianLocationSharer(
        repository: repo,
        source: source,
        periodicTimer: (Duration d, void Function(Timer) cb) {
          timers.add(_Timer(d, cb));
          return timers.last;
        },
      );
    });
    tearDown(() => sharer.dispose());

    test('one fix shared at once with everyone, then again every 15 minutes', () async {
      sharer.start(<String>['r1', 'r2']);
      sharer.start(<String>['r1', 'r2']);
      await pumpEventQueue();
      expect(timers.single.duration, const Duration(minutes: 15));
      expect(repo.guardianShares.single.$1, <String>['r1', 'r2']);
      expect(source.fixes, 1);
      expect(sharer.activity.value.lastSentAt, _t);
      timers.single.fire();
      await pumpEventQueue();
      expect(repo.guardianShares, hasLength(2));
    });

    test('someone new gets it right away, also while a fix is being obtained', () async {
      source.gate = Completer<void>();
      sharer.start(<String>['r1']);
      await pumpEventQueue();
      sharer.start(<String>['r1', 'r2']);
      source.gate!.complete();
      await pumpEventQueue();
      expect(repo.guardianShares.single.$1, <String>['r1', 'r2']);
      expect(timers.first.cancelled, isTrue);
    });

    test('stopping drops a fix that arrives later', () async {
      source.gate = Completer<void>();
      sharer.start(<String>['r1']);
      await pumpEventQueue();
      sharer.stop();
      source.gate!.complete();
      await pumpEventQueue();
      expect(repo.calls, isEmpty);
      expect(source.fixes, 1);
    });

    test('refused, permanently refused or services off: nothing is shared, nobody is asked', () async {
      for (final (LocationAccess access, LocationFailure expected) in <(LocationAccess, LocationFailure)>[
        (LocationAccess.denied, LocationFailure.permissionDenied),
        (LocationAccess.deniedForever, LocationFailure.permissionDeniedForever),
        (LocationAccess.servicesDisabled, LocationFailure.servicesDisabled),
      ]) {
        source.access = access;
        sharer.start(<String>['r1']);
        await pumpEventQueue();
        expect(sharer.activity.value.lastFailure, expected);
        sharer.stop();
      }
      expect(source.requests + source.fixes, 0);
      expect(repo.guardianShares, isEmpty);
    });

    test('no family: nothing is asked or shared, and what ran stops', () async {
      sharer.start(const <String>[]);
      await pumpEventQueue();
      expect(source.checks + source.requests + source.fixes, 0);
      sharer.start(<String>['r1']);
      await pumpEventQueue();
      sharer.start(const <String>[]);
      expect(sharer.isRunning, isFalse);
      expect(timers.single.cancelled, isTrue);
    });

    test('a failed write is a failure, not a share', () async {
      repo.failWith = LocationFailure.network;
      sharer.start(<String>['r1']);
      await pumpEventQueue();
      expect(sharer.activity.value.lastFailure, LocationFailure.network);
      expect(sharer.activity.value.lastSentAt, isNull);
      expect(repo.guardianShares, isEmpty);
    });
  });

  group('A guardian\'s switch, kept on this device', () {
    test('is off until chosen, survives a restart, and belongs to one account', () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      ProviderContainer start() {
        final ProviderContainer c = ProviderContainer();
        addTearDown(c.dispose);
        return c;
      }

      final ProviderContainer first = start();
      expect(await first.read(guardianSharingProvider('g1').future), isFalse);
      expect(await first.read(guardianSharingProvider('g1').notifier).set(true), isTrue);
      expect(first.read(guardianSharingProvider('g1')).value, isTrue);

      final ProviderContainer again = start();
      expect(await again.read(guardianSharingProvider('g1').future), isTrue);
      expect(await again.read(guardianSharingProvider('g2').future), isFalse);
      await again.read(guardianSharingProvider('g1').notifier).set(false);
      expect(await start().read(guardianSharingProvider('g1').future), isFalse);
    });

    test('storage failing: never on by mistake, and off at once anyway', () async {
      final FakeGuardianSharingStore store = FakeGuardianSharingStore(<String>{'g1'});
      final ProviderContainer c = ProviderContainer(
        overrides: [guardianSharingStoreProvider.overrideWithValue(store)],
      );
      addTearDown(c.dispose);
      expect(await c.read(guardianSharingProvider('g1').future), isTrue);
      store.failing = true;
      expect(await c.read(guardianSharingProvider('g1').notifier).set(false), isFalse);
      expect(c.read(guardianSharingProvider('g1')).value, isFalse);
      expect(await c.read(guardianSharingProvider('g1').notifier).set(true), isFalse);
      expect(c.read(guardianSharingProvider('g1')).value, isFalse);
      expect(await c.read(guardianSharingProvider('g2').future), isFalse);
    });
  });

  group('Privacy and platform guarantees (source scan)', () {
    final List<File> sources = Directory('lib/features/location')
        .listSync(recursive: true)
        .whereType<File>()
        .where((File f) => f.path.endsWith('.dart'))
        .toList();

    test('location code never logs (no print, debugPrint or developer.log)', () {
      expect(sources, isNotEmpty);
      for (final File f in sources) {
        final String code = f.readAsStringSync();
        for (final String banned in <String>['print(', 'debugPrint(', 'log(', 'dart:developer']) {
          expect(code.contains(banned), isFalse, reason: '${f.path} contains $banned');
        }
      }
    });

    test('location code makes no users/ or invitations/ reads', () {
      for (final File f in sources) {
        final String code = f.readAsStringSync();
        expect(code.contains("'users'"), isFalse, reason: f.path);
        expect(code.contains("'invitations'"), isFalse, reason: f.path);
      }
    });

    test('no background location is requested on any platform', () {
      final String android = File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
      expect(android, contains('android.permission.ACCESS_FINE_LOCATION'));
      expect(android, contains('android.permission.ACCESS_COARSE_LOCATION'));
      expect(android, isNot(contains('android.permission.ACCESS_BACKGROUND_LOCATION')));
      // The background alerts service exists, but not for location.
      expect(android, isNot(contains('android.permission.FOREGROUND_SERVICE_LOCATION')));
      final Iterable<String> serviceTypes = RegExp(r'android:foregroundServiceType="([^"]*)"')
          .allMatches(android)
          .map((RegExpMatch m) => m.group(1)!);
      expect(serviceTypes.where((String t) => t.contains('location')), isEmpty);
      for (final File f in Directory('android/app/src/main/kotlin')
          .listSync(recursive: true)
          .whereType<File>()) {
        final String code = f.readAsStringSync();
        for (final String api in <String>['android.location', 'gms.location', 'LocationManager']) {
          expect(code, isNot(contains(api)), reason: f.path);
        }
      }
      // geolocator's location foreground service is merged out: Guardian
      // can't keep obtaining locations once it leaves the foreground.
      expect(
        android,
        matches(RegExp(r'<service\s+android:name="com\.baseflow\.geolocator\.GeolocatorLocationService"'
            r'\s+tools:node="remove"\s*/>')),
      );

      final String ios = File('ios/Runner/Info.plist').readAsStringSync();
      expect(ios, contains('NSLocationWhenInUseUsageDescription'));
      expect(ios, isNot(contains('NSLocationAlwaysAndWhenInUseUsageDescription')));
      expect(ios, isNot(contains('<string>location</string>')), reason: 'no location background mode');

      for (final String f in <String>['macos/Runner/DebugProfile.entitlements', 'macos/Runner/Release.entitlements']) {
        expect(File(f).readAsStringSync(), contains('com.apple.security.personal-information.location'));
      }
    });

    test('the sharing interval is the policy, not a magic number in widgets', () {
      for (final File f in sources) {
        if (f.path.contains('models')) continue;
        expect(f.readAsStringSync().contains('Duration(minutes: 15)'), isFalse, reason: f.path);
      }
    });
  });
}
