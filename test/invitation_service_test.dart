// Phase 12: exactly what the invitation operations read and write. The rules
// side (who may do it) is proven in the emulator suite; this pins the client
// side: the code is never stored, writes have the allowed shapes, and no
// users/{uid} document is ever touched.
// ignore_for_file: subtype_of_sealed_class
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/services/invitation_code.dart';
import 'package:guardian/features/family/services/relationship_service.dart';

// ── A small recording Firestore (only what RelationshipService uses) ─────────

class _Op {
  _Op(this.kind, this.path, this.data);
  final String kind; // set | update
  final String path;
  final Map<String, dynamic> data;
}

class _Db implements FirebaseFirestore {
  /// Documents that exist, by path.
  final Map<String, Map<String, dynamic>> docs = <String, Map<String, dynamic>>{};

  /// Paths whose read is refused (like the rules would).
  final Set<String> deniedReads = <String>{};

  final List<String> reads = <String>[];
  final List<List<_Op>> commits = <List<_Op>>[];
  final List<_Op> directWrites = <_Op>[];
  FirebaseException? commitError;
  final List<FirebaseException?> updateErrors = <FirebaseException?>[];

  Iterable<_Op> get allOps => <_Op>[...commits.expand((List<_Op> c) => c), ...directWrites];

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
  DocumentReference<Map<String, dynamic>> doc([String? id]) =>
      _Doc(_db, '$path/${id ?? 'auto-rel'}', id ?? 'auto-rel');

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #where) {
      return _Query(_db, path, <String, Object?>{
        invocation.positionalArguments.first as String: invocation.namedArguments[#isEqualTo],
      });
    }
    return super.noSuchMethod(invocation);
  }
}

class _Query implements Query<Map<String, dynamic>> {
  _Query(this._db, this._collection, this._filters);
  final _Db _db;
  final String _collection;
  final Map<String, Object?> _filters;

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    _db.reads.add('query:$_collection:$_filters');
    final List<_QueryDoc> matches = <_QueryDoc>[
      for (final MapEntry<String, Map<String, dynamic>> e in _db.docs.entries)
        if (e.key.startsWith('$_collection/') &&
            _filters.entries.every((MapEntry<String, Object?> f) => e.value[f.key] == f.value))
          _QueryDoc(e.key.split('/').last, e.value),
    ];
    return _QuerySnap(matches);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    if (invocation.memberName == #where) {
      return _Query(_db, _collection, <String, Object?>{
        ..._filters,
        invocation.positionalArguments.first as String: invocation.namedArguments[#isEqualTo],
      });
    }
    return super.noSuchMethod(invocation);
  }
}

class _QuerySnap implements QuerySnapshot<Map<String, dynamic>> {
  _QuerySnap(this.docs);

  @override
  final List<QueryDocumentSnapshot<Map<String, dynamic>>> docs;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _QueryDoc implements QueryDocumentSnapshot<Map<String, dynamic>> {
  _QueryDoc(this.id, this._data);
  @override
  final String id;
  final Map<String, dynamic> _data;

  @override
  Map<String, dynamic> data() => _data;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Doc implements DocumentReference<Map<String, dynamic>> {
  _Doc(this._db, this.path, this.id);
  final _Db _db;

  @override
  final String path;

  @override
  final String id;

  @override
  Future<DocumentSnapshot<Map<String, dynamic>>> get([GetOptions? options]) async {
    _db.reads.add('get:$path');
    if (_db.deniedReads.contains(path) || !_db.docs.containsKey(path)) {
      // The rules refuse unknown and unusable invitations the same way.
      throw FirebaseException(plugin: 'cloud_firestore', code: 'permission-denied');
    }
    return _Snap(id, _db.docs[path]);
  }

  @override
  Future<void> update(Map<Object, Object?> data) async {
    final FirebaseException? error =
        _db.updateErrors.isEmpty ? null : _db.updateErrors.removeAt(0);
    _db.directWrites.add(_Op('update', path, data.cast<String, dynamic>()));
    if (error != null) throw error;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Snap implements DocumentSnapshot<Map<String, dynamic>> {
  _Snap(this.id, this._data);
  @override
  final String id;
  final Map<String, dynamic>? _data;

  @override
  Map<String, dynamic>? data() => _data;

  @override
  bool get exists => _data != null;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Batch implements WriteBatch {
  _Batch(this._db);
  final _Db _db;
  final List<_Op> _ops = <_Op>[];

  @override
  void set<T>(DocumentReference<T> document, T data, [SetOptions? options]) =>
      _ops.add(_Op('set', document.path, (data as Map<String, dynamic>)));

  @override
  void update<T>(DocumentReference<T> document, T data) =>
      _ops.add(_Op('update', document.path, (data as Map<Object?, Object?>).cast<String, dynamic>()));

  @override
  Future<void> commit() async {
    if (_db.commitError != null) throw _db.commitError!;
    _db.commits.add(_ops);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

// ── Fixtures ─────────────────────────────────────────────────────────────────

const String _code = 'K7Q2M9XW4DPV8RTZ3HNB';
final String _id = InvitationCode.idFor(_code);

void _seedInvitation(_Db db, {Object? claimedBy}) {
  db.docs['invitations/$_id'] = <String, dynamic>{
    'relationshipId': 'rel-1',
    'guardianUid': 'alice',
    'createdAt': Timestamp.now(),
    'claimedBy': claimedBy,
    'claimedAt': null,
  };
}

/// Every value written, flattened to strings, to prove the code never is.
Iterable<String> _writtenStrings(_Db db) => db.allOps.expand(
      (_Op op) => <String>[op.path, ...op.data.values.map((Object? v) => '$v')],
    );

void main() {
  group('createInvitation', () {
    test('one batch: an unbound pending relationship + invitations/{sha256(code)}', () async {
      final _Db db = _Db();
      final CreatedInvitation created = await RelationshipService(db).createInvitation(
        guardianUid: 'alice',
        role: RelationshipRole.child,
        guardianDisplayName: ' Alice ',
        guardianEmail: 'alice@example.com',
        code: _code,
      );

      expect(created.code, _code);
      expect(created.relationshipId, 'auto-rel');
      final List<_Op> ops = db.commits.single;
      expect(ops, hasLength(2));

      final _Op rel = ops.firstWhere((_Op o) => o.path.startsWith('guardian_relationships/'));
      expect(rel.kind, 'set');
      expect(rel.data, <String, dynamic>{
        'id': 'auto-rel',
        'guardianUid': 'alice',
        'protectedPersonUid': '',
        'status': 'pending',
        'role': 'child',
        'initiatedBy': 'alice',
        'createdAt': FieldValue.serverTimestamp(),
        'acceptedAt': null,
        'updatedAt': FieldValue.serverTimestamp(),
        'invitationId': _id,
        'guardianDisplayName': 'Alice',
        'guardianEmail': 'alice@example.com',
      });

      final _Op invitation = ops.firstWhere((_Op o) => o.path.startsWith('invitations/'));
      expect(invitation.path, 'invitations/$_id');
      expect(invitation.data, <String, dynamic>{
        'relationshipId': 'auto-rel',
        'guardianUid': 'alice',
        'createdAt': FieldValue.serverTimestamp(),
        'claimedBy': null,
        'claimedAt': null,
      });
    });

    test('the code itself is never written anywhere', () async {
      final _Db db = _Db();
      await RelationshipService(db).createInvitation(
        guardianUid: 'alice', role: RelationshipRole.other, code: _code,
      );
      expect(_writtenStrings(db).where((String s) => s.contains(_code)), isEmpty);
    });

    test('no protected-person identity; blank or over-long guardian identity is omitted',
        () async {
      final _Db db = _Db();
      await RelationshipService(db).createInvitation(
        guardianUid: 'alice',
        role: RelationshipRole.other,
        guardianDisplayName: '   ',
        guardianEmail: 'x' * 201,
        code: _code,
      );
      final Map<String, dynamic> rel = db.commits.single.first.data;
      for (final String key in <String>[
        'guardianDisplayName', 'guardianEmail', 'protectedPersonDisplayName', 'protectedPersonEmail',
      ]) {
        expect(rel.containsKey(key), isFalse, reason: key);
      }
    });

    test('a generated code is valid and fresh each time', () async {
      final _Db db = _Db();
      final RelationshipService service = RelationshipService(db);
      final CreatedInvitation a =
          await service.createInvitation(guardianUid: 'alice', role: RelationshipRole.other);
      final CreatedInvitation b =
          await service.createInvitation(guardianUid: 'alice', role: RelationshipRole.other);
      expect(InvitationCode.normalize(a.code), a.code);
      expect(a.code == b.code, isFalse);
    });
  });

  group('redeemInvitation', () {
    test('binds the redeemer in one batch: claim, bind, pair lock', () async {
      final _Db db = _Db();
      _seedInvitation(db);
      final String id = await RelationshipService(db)
          .redeemInvitation(code: 'k7q2-m9xw-4dpv-8rtz-3hnb', uid: 'bob');

      expect(id, 'rel-1');
      expect(db.reads.first, 'get:invitations/$_id', reason: 'found by the hash of the typed code');
      final List<_Op> ops = db.commits.single;
      expect(ops.map((_Op o) => '${o.kind} ${o.path}').toList(), <String>[
        'update invitations/$_id',
        'update guardian_relationships/rel-1',
        'set guardian_pairs/alice_bob',
      ]);
      expect(ops[0].data, <String, dynamic>{'claimedBy': 'bob', 'claimedAt': FieldValue.serverTimestamp()});
      expect(ops[1].data, <String, dynamic>{'protectedPersonUid': 'bob', 'updatedAt': FieldValue.serverTimestamp()});
      expect(ops[2].data, <String, dynamic>{'relationshipId': 'rel-1'});
    });

    test('an impossible code fails without any read', () async {
      final _Db db = _Db();
      await expectLater(
        RelationshipService(db).redeemInvitation(code: 'nope', uid: 'bob'),
        throwsA(isA<InvitationUnavailable>()),
      );
      expect(db.reads, isEmpty);
    });

    test('an unknown or unusable code fails the same way, with no write', () async {
      final _Db db = _Db();
      await expectLater(
        RelationshipService(db).redeemInvitation(code: _code, uid: 'bob'),
        throwsA(isA<InvitationUnavailable>()),
      );
      expect(db.allOps, isEmpty);
    });

    test('a refused claim (expired, raced, cancelled) is the same unavailable error',
        () async {
      final _Db db = _Db()..commitError = FirebaseException(plugin: 'x', code: 'permission-denied');
      _seedInvitation(db);
      await expectLater(
        RelationshipService(db).redeemInvitation(code: _code, uid: 'bob'),
        throwsA(isA<InvitationUnavailable>()),
      );
    });

    test('already redeemed by this person: carries on without writing again', () async {
      final _Db db = _Db();
      _seedInvitation(db, claimedBy: 'bob');
      expect(await RelationshipService(db).redeemInvitation(code: _code, uid: 'bob'), 'rel-1');
      expect(db.allOps, isEmpty);
    });

    test('already connected to this guardian (pending or accepted): no second binding',
        () async {
      for (final String status in <String>['pending', 'accepted']) {
        final _Db db = _Db();
        _seedInvitation(db);
        db.docs['guardian_relationships/old'] = <String, dynamic>{
          'guardianUid': 'alice', 'protectedPersonUid': 'bob', 'status': status,
          'guardianDisplayName': 'Alice Sharma', 'guardianEmail': 'alice@example.com',
        };
        // Describes the existing relationship, from this person's own copy.
        await expectLater(
          RelationshipService(db).redeemInvitation(code: _code, uid: 'bob'),
          throwsA(isA<AlreadyConnected>()
              .having((AlreadyConnected e) => e.relationshipId, 'relationshipId', 'old')
              .having((AlreadyConnected e) => e.status.value, 'status', status)
              .having((AlreadyConnected e) => e.guardianDisplayName, 'name', 'Alice Sharma')
              .having((AlreadyConnected e) => e.guardianEmail, 'email', 'alice@example.com')
              .having((AlreadyConnected e) => '$e', 'toString', isNot(contains('Alice')))),
          reason: status,
        );
        expect(db.allOps, isEmpty);
        // The check reads only this person's own relationships.
        expect(db.reads.last, contains('protectedPersonUid: bob'));
      }
    });

    test('both pending and accepted (older records): the accepted one is reported', () async {
      final _Db db = _Db();
      _seedInvitation(db);
      db.docs['guardian_relationships/a-pending'] = <String, dynamic>{
        'guardianUid': 'alice', 'protectedPersonUid': 'bob', 'status': 'pending',
      };
      db.docs['guardian_relationships/b-accepted'] = <String, dynamic>{
        'guardianUid': 'alice', 'protectedPersonUid': 'bob', 'status': 'accepted',
      };
      await expectLater(
        RelationshipService(db).redeemInvitation(code: _code, uid: 'bob'),
        throwsA(isA<AlreadyConnected>()
            .having((AlreadyConnected e) => e.relationshipId, 'relationshipId', 'b-accepted')
            .having((AlreadyConnected e) => e.isPending, 'isPending', isFalse)),
      );
      expect(db.allOps, isEmpty);
    });

    test('a closed earlier relationship does not block a new invitation', () async {
      final _Db db = _Db();
      _seedInvitation(db);
      db.docs['guardian_relationships/old'] = <String, dynamic>{
        'guardianUid': 'alice', 'protectedPersonUid': 'bob', 'status': 'rejected',
      };
      expect(await RelationshipService(db).redeemInvitation(code: _code, uid: 'bob'), 'rel-1');
    });
  });

  group('state machine (unchanged)', () {
    test('answer and cancel: status and server time only', () async {
      final _Db db = _Db();
      final RelationshipService service = RelationshipService(db);
      await service.updateRelationshipStatus('rel-1', RelationshipStatus.rejected);
      await service.updateRelationshipStatus('rel-2', RelationshipStatus.cancelled);
      await service.updateRelationshipStatus('rel-3', RelationshipStatus.accepted);

      final List<_Op> ops = db.directWrites;
      expect(ops.map((_Op o) => '${o.kind}:${o.path}'), <String>[
        'update:guardian_relationships/rel-1',
        'update:guardian_relationships/rel-2',
        'update:guardian_relationships/rel-3',
      ]);
      expect(ops[0].data.keys.toSet(), <String>{'status', 'updatedAt'});
      expect(ops[0].data['status'], 'rejected');
      expect(ops[1].data.keys.toSet(), <String>{'status', 'updatedAt'});
      expect(ops[1].data['status'], 'cancelled');
      expect(ops[2].data.keys.toSet(), <String>{'status', 'acceptedAt', 'updatedAt'});
      expect(ops[2].data['status'], 'accepted');
      expect(ops[2].data['acceptedAt'], isA<FieldValue>());
      for (final _Op op in ops) {
        expect(op.data['updatedAt'], isA<FieldValue>());
        expect(op.data.keys, isNot(contains('guardianUid')));
        expect(op.data.keys, isNot(contains('protectedPersonUid')));
      }
    });

    test('invitationId is read from a relationship but never written back', () {
      final GuardianRelationship r = GuardianRelationship.fromMap(<String, dynamic>{
        'guardianUid': 'alice', 'protectedPersonUid': '', 'status': 'pending',
        'invitationId': _id,
      }, 'rel-1');
      expect(r.invitationId, _id);
      expect(r.toMap().containsKey('invitationId'), isFalse);
      expect(GuardianRelationship.fromMap(<String, dynamic>{'invitationId': 7}, 'x').invitationId, isNull);
    });
  });

  group('acceptInvitation', () {
    test('accepts first (server acceptedAt), then shares only the own name', () async {
      final _Db db = _Db();
      final bool shared =
          await RelationshipService(db).acceptInvitation('rel-1', displayName: ' Bob ');

      expect(shared, isTrue);
      expect(db.directWrites.map((_Op o) => o.data).toList(), <Map<String, dynamic>>[
        <String, dynamic>{
          'status': 'accepted',
          'updatedAt': FieldValue.serverTimestamp(),
          'acceptedAt': FieldValue.serverTimestamp(),
        },
        <String, dynamic>{
          'protectedPersonDisplayName': 'Bob',
          'updatedAt': FieldValue.serverTimestamp(),
        },
      ]);
    });

    test('no usable name: accepted without sharing one', () async {
      final _Db db = _Db();
      expect(await RelationshipService(db).acceptInvitation('rel-1', displayName: '  '), isFalse);
      expect(db.directWrites.single.data['status'], 'accepted');
    });

    test('if sharing the name fails, the acceptance still stands', () async {
      final _Db db = _Db()
        ..updateErrors.addAll(<FirebaseException?>[
          null,
          FirebaseException(plugin: 'x', code: 'unavailable'),
        ]);
      expect(await RelationshipService(db).acceptInvitation('rel-1', displayName: 'Bob'), isFalse);
      expect(db.directWrites.first.data['status'], 'accepted');
    });
  });

  test('no invitation operation reads or writes any users/{uid} document', () async {
    final _Db db = _Db();
    _seedInvitation(db);
    final RelationshipService service = RelationshipService(db);
    await service.createInvitation(guardianUid: 'alice', role: RelationshipRole.child, code: _code);
    await service.redeemInvitation(code: _code, uid: 'bob');
    await service.acceptInvitation('rel-1', displayName: 'Bob');

    expect(db.reads.where((String r) => r.contains('users')), isEmpty);
    expect(db.allOps.where((_Op o) => o.path.startsWith('users/')), isEmpty);
  });
}
