// A device's token must never outlive the person it was registered for.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/features/push/push.dart';

class _Settings implements NotificationSettings {
  _Settings(this.authorizationStatus);
  @override
  final AuthorizationStatus authorizationStatus;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Messaging implements FirebaseMessaging {
  int tokens = 1;
  bool offline = false;
  AuthorizationStatus status = AuthorizationStatus.authorized;

  @override
  Future<String?> getToken({String? vapidKey, String? serviceWorkerScriptPath}) async => 'token-$tokens';

  @override
  Future<void> deleteToken() async {
    if (offline) throw StateError('offline');
    tokens++;
  }

  @override
  Future<NotificationSettings> getNotificationSettings() async => _Settings(status);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #requestPermission
          ? Future<NotificationSettings>.value(_Settings(status))
          : super.noSuchMethod(invocation);
}

class _Db implements FirebaseFirestore {
  /// path -> token
  final Map<String, Object?> docs = <String, Object?>{};

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _Collection(this, path);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _Collection implements CollectionReference<Map<String, dynamic>> {
  _Collection(this.db, this.path);
  final _Db db;
  @override
  final String path;
  @override
  DocumentReference<Map<String, dynamic>> doc([String? id]) => _Doc(db, '$path/$id');
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this.db, this.path);
  final _Db db;
  @override
  final String path;
  @override
  CollectionReference<Map<String, dynamic>> collection(String name) => _Collection(db, '$path/$name');
  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async =>
      _Snapshot(db.docs.containsKey(path));
  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async => db.docs[path] = data['token'];
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ignore: subtype_of_sealed_class
class _Snapshot implements DocumentSnapshot<Map<String, dynamic>> {
  _Snapshot(this.exists);
  @override
  final bool exists;
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late _Messaging messaging;
  late _Db db;
  PushRegistration start() => PushRegistration(db, () => messaging);
  List<Object?> tokensOf(String uid) =>
      <Object?>[for (final e in db.docs.entries) if (e.key.startsWith('users/$uid/')) e.value];
  setUp(() {
    messaging = _Messaging();
    db = _Db();
  });

  test('registering settles on one token, also on the next start', () async {
    final PushRegistration first = start();
    expect(await first.refresh('ann'), PushState.on);
    final int settled = messaging.tokens;
    await first.refresh('ann');
    await start().refresh('ann');
    expect(messaging.tokens, settled, reason: 'no endless resetting');
    expect(tokensOf('ann'), <String>['token-$settled']);
  });

  test('signing out offline: the next person never gets the same token', () async {
    await start().refresh('ann');
    final List<Object?> anns = tokensOf('ann');
    messaging.offline = true;
    await expectLater(start().reset(), throwsStateError);
    messaging.offline = false;
    expect(await start().refresh('bob'), PushState.on);
    expect(tokensOf('bob').single, isNot(anns.single));
  });

  test('while the old token can\'t be reset, the next person isn\'t registered on it', () async {
    await start().refresh('ann');
    messaging.offline = true;
    await expectLater(start().refresh('bob'), throwsStateError);
    expect(tokensOf('bob'), isEmpty);
  });

  test('without permission nothing is registered, and asking says it\'s blocked', () async {
    messaging.status = AuthorizationStatus.denied;
    expect(await start().refresh('ann'), PushState.off);
    expect(await start().enable('ann'), PushState.blocked);
    expect(db.docs, isEmpty);
  });
}
