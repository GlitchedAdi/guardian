// Phase 10: the app's Firestore writes have the exact shape the security rules
// allow (see firestore.rules and firestore_rules_test/). These tests pin the
// client side of that contract; the rules side is tested in the emulator.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/repositories/firebase_auth_repository.dart';
import 'package:guardian/features/auth/services/firebase_auth_service.dart';
import 'package:guardian/features/auth/services/firestore_user_service.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/services/relationship_service.dart';

// ── Auth fakes ───────────────────────────────────────────────────────────────

class _FakeUser implements User {
  _FakeUser(this.uid);

  @override
  final String uid;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeCredential implements UserCredential {
  _FakeCredential(this.user);

  @override
  final User? user;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeAuthService implements FirebaseAuthService {
  User? signedIn;

  @override
  User? get currentUser => signedIn;

  @override
  Future<UserCredential> signInWithEmailAndPassword({required AuthCredentials credentials}) async {
    signedIn = _FakeUser('uid-1');
    return _FakeCredential(signedIn);
  }

  @override
  Future<UserCredential> registerWithEmailAndPassword({
    required AuthRegistrationRequest request,
  }) async {
    signedIn = _FakeUser('uid-1');
    return _FakeCredential(signedIn);
  }

  @override
  Future<void> signOut() async => signedIn = null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records every write instead of touching Firestore.
class _RecordingUserService implements FirestoreUserService {
  _RecordingUserService(this.stored);

  AppUser? stored;
  final List<AppUser> upserts = <AppUser>[];
  final List<(String, bool)> onlineUpdates = <(String, bool)>[];

  @override
  Future<AppUser?> fetchUser(String uid) async => stored;

  @override
  Future<void> upsertUser({required AppUser user}) async => upserts.add(user);

  @override
  Future<void> updateOnlineStatus({required String uid, required bool isOnline}) async =>
      onlineUpdates.add((uid, isOnline));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final AppUser _admin = AppUser(
  uid: 'uid-1',
  name: 'Ada',
  email: 'ada@example.com',
  role: AuthRole.admin,
  createdAt: DateTime.utc(2026, 1, 1),
  isOnline: false,
);

// ── Firestore fakes (only the calls RelationshipService makes) ───────────────

class _Write {
  _Write(this.kind, this.path, this.data);
  final String kind;
  final String path;
  final Map<String, dynamic> data;
}

class _FakeFirestore implements FirebaseFirestore {
  final List<_Write> writes = <_Write>[];

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeCollection(this, collectionPath);

  int batches = 0;

  @override
  WriteBatch batch() => _FakeBatch(this);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Writes only what is committed, all at once.
class _FakeBatch implements WriteBatch {
  _FakeBatch(this._db);
  final _FakeFirestore _db;
  final List<_Write> _pending = <_Write>[];

  @override
  void update<T>(DocumentReference<T> document, T data) =>
      _pending.add(_Write('update', document.path, (data as Map<Object?, Object?>).cast<String, dynamic>()));

  @override
  void delete(DocumentReference<Object?> document) =>
      _pending.add(_Write('delete', document.path, const <String, dynamic>{}));

  @override
  Future<void> commit() async {
    _db.batches++;
    _db.writes.addAll(_pending);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Test-only fake of an annotated-@sealed Firestore type (no new dependency).
// ignore: subtype_of_sealed_class
class _FakeCollection implements CollectionReference<Map<String, dynamic>> {
  _FakeCollection(this._db, this.path);
  final _FakeFirestore _db;

  @override
  final String path;

  @override
  DocumentReference<Map<String, dynamic>> doc([String? documentPath]) =>
      _FakeDoc(_db, '$path/${documentPath ?? 'generated-id'}', documentPath ?? 'generated-id');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// Test-only fake of an annotated-@sealed Firestore type (no new dependency).
// ignore: subtype_of_sealed_class
class _FakeDoc implements DocumentReference<Map<String, dynamic>> {
  _FakeDoc(this._db, this.path, this.id);
  final _FakeFirestore _db;

  @override
  final String path;

  @override
  final String id;

  @override
  CollectionReference<Map<String, dynamic>> collection(String collectionPath) =>
      _FakeCollection(_db, '$path/$collectionPath');

  @override
  Future<void> set(Map<String, dynamic> data, [SetOptions? options]) async =>
      _db.writes.add(_Write('set', path, data));

  @override
  Future<void> update(Map<Object, Object?> data) async =>
      _db.writes.add(_Write('update', path, data.cast<String, dynamic>()));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

GuardianRelationship _invitation({RelationshipStatus status = RelationshipStatus.pending}) =>
    GuardianRelationship(
      id: '',
      guardianUid: 'alice',
      protectedPersonUid: 'bob',
      status: status,
      role: RelationshipRole.child,
      initiatedBy: 'alice',
      // Device-clock values the service must NOT send.
      createdAt: DateTime.utc(2020, 1, 1),
      acceptedAt: DateTime.utc(2020, 1, 2),
      updatedAt: DateTime.utc(2020, 1, 3),
    );

Matcher get _serverTime => equals(FieldValue.serverTimestamp());

void main() {
  group('Profile writes (users/{uid})', () {
    test('sign-in updates isOnline only; it never rewrites the profile (role '
        'stays untouched, even for an admin)', () async {
      final _RecordingUserService users = _RecordingUserService(_admin);
      final FirebaseAuthRepository repo =
          FirebaseAuthRepository(authService: _FakeAuthService(), userService: users);

      await repo.signInWithEmailAndPassword(
        const AuthCredentials(email: 'ada@example.com', password: 'secret'),
      );

      expect(users.upserts, isEmpty, reason: 'no full-document write on sign-in');
      expect(users.onlineUpdates, <(String, bool)>[('uid-1', true)]);
    });

    test('sign-in still fails honestly when there is no profile', () async {
      final _RecordingUserService users = _RecordingUserService(null);
      final FirebaseAuthRepository repo =
          FirebaseAuthRepository(authService: _FakeAuthService(), userService: users);

      await expectLater(
        repo.signInWithEmailAndPassword(
          const AuthCredentials(email: 'x@example.com', password: 'secret'),
        ),
        throwsA(isA<AuthFailure>()),
      );
      expect(users.upserts, isEmpty);
      expect(users.onlineUpdates, isEmpty);
    });

    test('registration creates an ordinary user profile with only AppUser fields',
        () async {
      final _RecordingUserService users = _RecordingUserService(null);
      final FirebaseAuthRepository repo =
          FirebaseAuthRepository(authService: _FakeAuthService(), userService: users);

      await repo.registerWithEmailAndPassword(
        const AuthRegistrationRequest(name: ' Riya ', email: ' riya@example.com ', password: 'secret'),
      );

      final AppUser created = users.upserts.single;
      expect(created.uid, 'uid-1');
      expect(created.role, AuthRole.user);
      expect(created.name, 'Riya');
      expect(created.email, 'riya@example.com');
      expect(created.toMap().keys.toSet(),
          <String>{'uid', 'name', 'email', 'role', 'createdAt', 'isOnline'});
    });

    test('logout updates isOnline only', () async {
      final _FakeAuthService auth = _FakeAuthService()..signedIn = _FakeUser('uid-1');
      final _RecordingUserService users = _RecordingUserService(_admin);

      await FirebaseAuthRepository(authService: auth, userService: users).logout();

      expect(users.upserts, isEmpty);
      expect(users.onlineUpdates, <(String, bool)>[('uid-1', false)]);
    });
  });

  group('Relationship writes (guardian_relationships/{id})', () {
    test('a new invitation is pending, with server-time createdAt/updatedAt and '
        'no acceptedAt', () async {
      final _FakeFirestore db = _FakeFirestore();
      await RelationshipService(db).createRelationship(_invitation());

      final _Write write = db.writes.single;
      expect(write.kind, 'set');
      expect(write.path, 'guardian_relationships/generated-id');
      expect(write.data['id'], 'generated-id');
      expect(write.data['status'], 'pending');
      expect(write.data['initiatedBy'], 'alice');
      expect(write.data['createdAt'], _serverTime);
      expect(write.data['updatedAt'], _serverTime);
      expect(write.data['acceptedAt'], isNull);
      // Only the existing schema's fields.
      expect(write.data.keys.toSet(), <String>{
        'id', 'guardianUid', 'protectedPersonUid', 'status', 'role',
        'initiatedBy', 'createdAt', 'acceptedAt', 'updatedAt',
      });
    });

    test('an (admin) accepted create gets a server-time acceptedAt, never the '
        'device value', () async {
      final _FakeFirestore db = _FakeFirestore();
      await RelationshipService(db)
          .createRelationship(_invitation(status: RelationshipStatus.accepted));
      expect(db.writes.single.data['acceptedAt'], _serverTime);
    });

    test('accepting writes status, server-time acceptedAt and updatedAt only', () async {
      final _FakeFirestore db = _FakeFirestore();
      await RelationshipService(db).updateRelationshipStatus('r1', RelationshipStatus.accepted);

      final _Write write = db.writes.single;
      expect(write.kind, 'update');
      expect(write.path, 'guardian_relationships/r1');
      expect(write.data, <String, dynamic>{
        'status': 'accepted',
        'updatedAt': FieldValue.serverTimestamp(),
        'acceptedAt': FieldValue.serverTimestamp(),
      });
    });

    for (final RelationshipStatus status in <RelationshipStatus>[
      RelationshipStatus.rejected,
      RelationshipStatus.cancelled,
      RelationshipStatus.removed,
    ]) {
      test('${status.value}: writes status and server-time updatedAt only', () async {
        final _FakeFirestore db = _FakeFirestore();
        await RelationshipService(db).updateRelationshipStatus('r1', status);
        expect(db.writes.single.data, <String, dynamic>{
          'status': status.value,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      });
    }
  });

  test('ending a connection closes it and deletes everything shared, in one batch', () async {
    final _FakeFirestore db = _FakeFirestore();
    await RelationshipService(db).endConnection('r1');

    expect(db.batches, 1);
    expect(db.writes.first.path, 'guardian_relationships/r1');
    expect(db.writes.first.data, <String, dynamic>{
      'status': 'removed',
      'updatedAt': FieldValue.serverTimestamp(),
    });
    expect(
      <String>[for (final _Write w in db.writes.skip(1)) '${w.kind} ${w.path}'],
      unorderedEquals(<String>[
        for (final String shared in <String>[
          'locations/protectedPerson', 'locations/guardian', 'battery/protectedPerson',
          'photos/request', 'photos/latest',
        ])
          'delete guardian_relationships/r1/$shared',
      ]),
    );
  });

  group('Phase 11: participant-owned identity writes', () {
    test("updateGuardianIdentity writes only the guardian's identity and server "
        'updatedAt', () async {
      final _FakeFirestore db = _FakeFirestore();
      await RelationshipService(db)
          .updateGuardianIdentity('r1', displayName: 'Alice', email: 'alice@example.com');

      final _Write write = db.writes.single;
      expect(write.kind, 'update');
      expect(write.path, 'guardian_relationships/r1');
      expect(write.data, <String, dynamic>{
        'guardianDisplayName': 'Alice',
        'guardianEmail': 'alice@example.com',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    test("updateProtectedPersonIdentity writes only the protected person's name "
        'and server updatedAt', () async {
      final _FakeFirestore db = _FakeFirestore();
      await RelationshipService(db).updateProtectedPersonIdentity('r1', displayName: 'Bob');

      expect(db.writes.single.data, <String, dynamic>{
        'protectedPersonDisplayName': 'Bob',
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });

    test("a guardian's invitation carries their own identity, never the protected "
        "person's", () async {
      final _FakeFirestore db = _FakeFirestore();
      await RelationshipService(db).createRelationship(GuardianRelationship(
        id: '',
        guardianUid: 'alice',
        protectedPersonUid: 'bob',
        status: RelationshipStatus.pending,
        role: RelationshipRole.child,
        initiatedBy: 'alice',
        createdAt: DateTime.utc(2020, 1, 1),
        updatedAt: DateTime.utc(2020, 1, 1),
        guardianDisplayName: 'Alice',
        guardianEmail: 'alice@example.com',
      ));

      final Map<String, dynamic> data = db.writes.single.data;
      expect(data['guardianDisplayName'], 'Alice');
      expect(data['guardianEmail'], 'alice@example.com');
      expect(data.containsKey('protectedPersonDisplayName'), isFalse);
      expect(data.keys.where((String k) => k.toLowerCase().contains('protectedpersonemail')),
          isEmpty);
      expect(data['createdAt'], _serverTime);
    });
  });

  group('Parsing stays compatible with old and new records', () {
    test('server timestamps parse; legacy records with missing fields still load', () {
      final GuardianRelationship fresh = GuardianRelationship.fromMap(<String, dynamic>{
        'guardianUid': 'alice',
        'protectedPersonUid': 'bob',
        'status': 'accepted',
        'role': 'child',
        'initiatedBy': 'alice',
        'createdAt': Timestamp.fromDate(DateTime.utc(2026, 3, 1)),
        'acceptedAt': Timestamp.fromDate(DateTime.utc(2026, 3, 2)),
        'updatedAt': Timestamp.fromDate(DateTime.utc(2026, 3, 2)),
      }, 'r1');
      expect(fresh.acceptedAt, DateTime.utc(2026, 3, 2).toLocal());

      // A pending local write (server timestamp not yet resolved) or a legacy
      // record missing fields: no crash, no invented dates.
      final GuardianRelationship legacy = GuardianRelationship.fromMap(<String, dynamic>{
        'guardianUid': 'alice',
        'protectedPersonUid': 'bob',
        'status': 'pending',
        'createdAt': null,
      }, 'r2');
      expect(legacy.id, 'r2');
      expect(legacy.acceptedAt, isNull);
      expect(legacy.status, RelationshipStatus.pending);
    });
  });
}
