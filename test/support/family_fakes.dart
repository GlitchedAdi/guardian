import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/misc.dart';
import 'package:guardian/features/alerts/alerts.dart';
import 'package:guardian/features/battery/battery.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/family/services/confirmed_write.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/messaging/messaging.dart';
import 'package:guardian/features/photos/photos.dart';

/// State with watchers, recorded calls, and an optional failure or gate.
mixin _Live {
  final StreamController<void> _changes = StreamController<void>.broadcast();
  final List<String> calls = <String>[];
  WriteFailure? failWith;
  Completer<void>? gate;

  Stream<T> live<T>(T Function() read) async* {
    yield read();
    yield* _changes.stream.map((_) => read());
  }

  Future<void> write(String call, void Function() apply) async {
    calls.add(call);
    if (gate != null) await gate!.future;
    if (failWith != null) throw WriteException(failWith!);
    push(apply);
  }

  /// Changes stored state as the other person's device would.
  void push(void Function() change) {
    change();
    _changes.add(null);
  }
}

class FakeMessages with _Live implements MessageRepository {
  FakeMessages([Map<String, List<FamilyMessage>>? threads]) : threads = threads ?? {};

  /// Newest first, as the server returns them.
  final Map<String, List<FamilyMessage>> threads;
  final Map<String, DateTime> lastRead = <String, DateTime>{};
  final List<int> limits = <int>[];

  @override
  Stream<List<FamilyMessage>> watch(String id, {required int limit}) {
    limits.add(limit);
    return live(() => (threads[id] ?? const <FamilyMessage>[]).take(limit).toList());
  }

  @override
  Future<void> send(String id, {required String senderUid, required String text}) =>
      write('send:$id:$text', () => receive(id, senderUid, text));

  void receive(String id, String from, String text, {DateTime? at}) {
    final List<FamilyMessage> thread = threads[id] ??= <FamilyMessage>[];
    thread.insert(
      0,
      FamilyMessage(id: 'm${thread.length}', senderUid: from, text: text, sentAt: at ?? DateTime.now()),
    );
  }

  @override
  Stream<DateTime?> watchLastRead(String id, String uid) => live(() => lastRead['$id/$uid']);

  @override
  Future<void> markRead(String id, String uid, DateTime upTo) =>
      write('read:$id:$uid', () => lastRead['$id/$uid'] = upTo);
}

class FakeAlerts with _Live implements AlertRepository {
  FakeAlerts([Map<String, List<FamilyAlert>>? alerts]) : alerts = alerts ?? {};

  final Map<String, List<FamilyAlert>> alerts;
  final List<DeviceLocation?> places = <DeviceLocation?>[];

  /// Refuses alerts with a location, as the rules do when its time is wrong.
  bool refusePlaces = false;

  @override
  Stream<List<FamilyAlert>> watch(String id) => live(() => List.of(alerts[id] ?? const <FamilyAlert>[]));

  @override
  Future<void> send(List<String> ids,
      {required String senderUid, required String message, DeviceLocation? place}) {
    places.add(place);
    if (refusePlaces && place != null) return Future<void>.error(const WriteException(WriteFailure.refused));
    return write('send:${ids.join(',')}:$message', () {
      for (final String id in ids) {
        (alerts[id] ??= <FamilyAlert>[]).insert(
          0,
          FamilyAlert(
            id: 'a${alerts[id]!.length}', relationshipId: id, senderUid: senderUid,
            message: message, createdAt: DateTime.now(),
          ),
        );
      }
    });
  }

  @override
  Future<void> acknowledge(FamilyAlert a) => write('ack:${a.id}', () {
        final List<FamilyAlert> list = alerts[a.relationshipId]!;
        list[list.indexWhere((FamilyAlert x) => x.id == a.id)] = FamilyAlert(
          id: a.id, relationshipId: a.relationshipId, senderUid: a.senderUid, message: a.message,
          createdAt: a.createdAt, acknowledgedAt: DateTime.now(), place: a.place,
        );
      });
}

class FakeBattery with _Live implements BatteryRepository {
  FakeBattery([Map<String, BatteryShare?>? shares]) : shares = shares ?? {};

  final Map<String, BatteryShare?> shares;

  /// What the queued write does once it reaches the server.
  void Function()? settleLate;

  @override
  Stream<BatteryShare?> watch(String id) => live(() => shares[id]);
  @override
  Future<void> enable(String id) => write('enable:$id', () => shares[id] = const BatteryShare());
  @override
  Future<void> disable(String id, {void Function()? onSettledLate}) {
    settleLate = onSettledLate;
    return write('disable:$id', () => shares[id] = null);
  }
  @override
  Future<void> record(String id, BatteryReading r) =>
      write('record:$id:${r.level}', () => shares[id] = BatteryShare(latest: r));
}

class FakeBatterySource implements BatterySource {
  FakeBatterySource([this.reading]);
  BatteryReading? reading;
  int reads = 0;

  @override
  Future<BatteryReading?> read() async {
    reads++;
    return reading;
  }
}

class FakePhotos with _Live implements PhotoRepository {
  final Map<String, PhotoRequest?> requests = <String, PhotoRequest?>{};
  final Map<String, SharedPhoto?> latest = <String, SharedPhoto?>{};

  @override
  Stream<PhotoRequest?> watchRequest(String id) => live(() => requests[id]);
  @override
  Stream<SharedPhoto?> watchLatest(String id) => live(() => latest[id]);
  @override
  Future<void> request(String id) => write('request:$id',
      () => requests[id] = PhotoRequest(status: PhotoRequestStatus.pending, requestedAt: DateTime.now()));
  @override
  Future<void> send(String id, SharedPhoto photo, {required bool answering}) =>
      write('send:$id:$answering', () {
        latest[id] = photo;
        if (answering) requests[id] = const PhotoRequest(status: PhotoRequestStatus.sent);
      });
  @override
  Future<void> decline(String id) =>
      write('decline:$id', () => requests[id] = const PhotoRequest(status: PhotoRequestStatus.declined));
  @override
  Future<void> removeLatest(String id) => write('remove:$id', () => latest[id] = null);
}

class FakePhotoSource implements PhotoSource {
  FakePhotoSource({this.photo, this.problem, this.hasCamera = true, this.lost});

  /// Given out once, as the platform does.
  SharedPhoto? lost;
  SharedPhoto? photo;
  PhotoProblem? problem;
  @override
  final bool hasCamera;

  @override
  Future<SharedPhoto?> take() async {
    if (problem != null) throw PhotoException(problem!);
    return photo;
  }

  @override
  Future<SharedPhoto?> recoverLost() async {
    final SharedPhoto? found = lost;
    lost = null;
    return found;
  }
}

/// A valid 1×1 image.
SharedPhoto tinyPhoto() => SharedPhoto(
      bytes: base64Decode(
          'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg=='),
      takenAt: DateTime.now(),
    );

/// Overrides that keep every family feature off the network and platform.
List<Override> familyOverrides({
  FakeMessages? messages,
  FakeAlerts? alerts,
  FakeBattery? battery,
  FakeBatterySource? batterySource,
  FakePhotos? photos,
  FakePhotoSource? photoSource,
  List<GuardianRelationship> guardians = const <GuardianRelationship>[],
}) =>
    <Override>[
      messageRepositoryProvider.overrideWithValue(messages ?? FakeMessages()),
      alertRepositoryProvider.overrideWithValue(alerts ?? FakeAlerts()),
      batteryRepositoryProvider.overrideWithValue(battery ?? FakeBattery()),
      batterySourceProvider.overrideWithValue(batterySource ?? FakeBatterySource()),
      photoRepositoryProvider.overrideWithValue(photos ?? FakePhotos()),
      photoSourceProvider.overrideWithValue(photoSource ?? FakePhotoSource()),
      myGuardiansProvider.overrideWith((ref) => Stream.value(guardians)),
    ];
