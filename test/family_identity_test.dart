// Phase 11: family identity lives on the participant-only relationship
// document. Neither screen reads the other participant's users/{uid} profile.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/services/firestore_user_service.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/connection_screen.dart';
import 'package:guardian/features/family/presentation/family_page.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/protected/presentation/pages/protected_home_page.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';

import 'support/location_fakes.dart';

// ── Fixtures ─────────────────────────────────────────────────────────────────

final AppUser _me = AppUser(
  uid: 'me',
  name: 'Riya',
  email: 'riya@example.com',
  role: AuthRole.user,
  createdAt: DateTime(2026, 1, 1),
  isOnline: true,
);

/// Any profile read fails the test: identity must come from the relationship.
class _NoProfileReads implements FirestoreUserService {
  final List<String> requested = <String>[];

  @override
  Future<AppUser?> fetchUser(String uid) async {
    requested.add(uid);
    return AppUser(
      uid: uid,
      name: 'FROM PROFILE',
      email: 'from-profile@example.com',
      role: AuthRole.admin,
      createdAt: DateTime(2020, 1, 1),
      isOnline: true,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    requested.add('${invocation.memberName}');
    return super.noSuchMethod(invocation);
  }
}

Map<String, dynamic> _baseMap({String status = 'accepted'}) => <String, dynamic>{
      'id': 'r1',
      'guardianUid': 'g1',
      'protectedPersonUid': 'p1',
      'status': status,
      'role': 'child',
      'initiatedBy': 'g1',
      'createdAt': Timestamp.fromDate(DateTime.utc(2026, 3, 1)),
      'acceptedAt': status == 'accepted' ? Timestamp.fromDate(DateTime.utc(2026, 3, 2)) : null,
      'updatedAt': Timestamp.fromDate(DateTime.utc(2026, 3, 2)),
    };

GuardianRelationship _guardianSide({
  String? protectedName,
  RelationshipRole role = RelationshipRole.child,
  DateTime? acceptedAt,
}) =>
    GuardianRelationship(
      id: 'r1',
      guardianUid: 'me',
      protectedPersonUid: 'p1',
      status: RelationshipStatus.accepted,
      role: role,
      initiatedBy: 'me',
      createdAt: DateTime(2026, 3, 1),
      acceptedAt: acceptedAt ?? DateTime(2026, 3, 2),
      updatedAt: DateTime(2026, 4, 9),
      protectedPersonDisplayName: protectedName,
    );

GuardianRelationship _protectedSide({String? guardianName, String? guardianEmail}) =>
    GuardianRelationship(
      id: 'r1',
      guardianUid: 'g1',
      protectedPersonUid: 'me',
      status: RelationshipStatus.accepted,
      role: RelationshipRole.spouse,
      initiatedBy: 'g1',
      createdAt: DateTime(2026, 3, 1),
      acceptedAt: DateTime(2026, 3, 2),
      updatedAt: DateTime(2026, 4, 9),
      guardianDisplayName: guardianName,
      guardianEmail: guardianEmail,
    );

Widget _app(
  Widget home, {
  required _NoProfileReads users,
  List<GuardianRelationship> guardianSide = const <GuardianRelationship>[],
  GuardianRelationship? protectedSide,
  double textScale = 1.0,
}) =>
    ProviderScope(
      overrides: [
        ...locationOverrides(),
        firestoreUserServiceProvider.overrideWithValue(users),
        currentAppUserProvider.overrideWith((ref) async => _me),
        guardianRelationshipsProvider.overrideWith((ref) => Stream.value(guardianSide)),
        myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(protectedSide)),
        relationshipByIdProvider
            .overrideWith((ref, String id) => Stream.value(guardianSide.firstOrNull ?? protectedSide)),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    );

void _size(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// Shown in full: no line limit, no ellipsis.
void _expectFull(WidgetTester tester, Finder text) {
  expect(text, findsOneWidget);
  final Text widget = tester.widget<Text>(text);
  expect(widget.maxLines, isNull);
  expect(widget.overflow, isNot(TextOverflow.ellipsis));
  expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse);
}

/// On the protected home itself: the wheel keeps its other pages mounted too.
Finder _home(Finder f) => find.descendant(of: find.byType(ProtectedHomePage), matching: f);

/// Opens the card about [name], where the rest about them is.
Future<void> _open(WidgetTester tester, Finder name) async {
  await tester.ensureVisible(name);
  await tester.pumpAndSettle();
  await tester.tap(name);
  await tester.pumpAndSettle();
}

const String _longName = 'Anantharaman Venkatasubramanian-Krishnamoorthy';
const String _longEmail = 'anantharaman.venkatasubramanian.krishnamoorthy@example.com';

void main() {
  // ── Model ──────────────────────────────────────────────────────────────────
  group('GuardianRelationship identity fields', () {
    test('round-trip with all three identity fields', () {
      final GuardianRelationship r = GuardianRelationship.fromMap(<String, dynamic>{
        ..._baseMap(),
        'guardianDisplayName': 'Arjun',
        'guardianEmail': 'arjun@example.com',
        'protectedPersonDisplayName': 'Riya',
      }, 'r1');

      expect(r.guardianDisplayName, 'Arjun');
      expect(r.guardianEmail, 'arjun@example.com');
      expect(r.protectedPersonDisplayName, 'Riya');
      expect(GuardianRelationship.fromMap(r.toMap(), 'r1'), r);
    });

    test('none present: parses, and toMap writes no identity keys', () {
      final GuardianRelationship r = GuardianRelationship.fromMap(_baseMap(), 'r1');
      expect(r.guardianDisplayName, isNull);
      expect(r.guardianEmail, isNull);
      expect(r.protectedPersonDisplayName, isNull);
      expect(r.toMap().keys,
          isNot(anyOf(contains('guardianDisplayName'), contains('guardianEmail'),
              contains('protectedPersonDisplayName'))));
      expect(GuardianRelationship.fromMap(r.toMap(), 'r1'), r);
    });

    test('only the guardian identity present (a new invitation)', () {
      final GuardianRelationship r = GuardianRelationship.fromMap(<String, dynamic>{
        ..._baseMap(status: 'pending'),
        'guardianDisplayName': 'Arjun',
        'guardianEmail': 'arjun@example.com',
      }, 'r1');
      expect(r.guardianDisplayName, 'Arjun');
      expect(r.protectedPersonDisplayName, isNull);
      expect(r.toMap().containsKey('protectedPersonDisplayName'), isFalse,
          reason: 'an invitation never carries the protected person\'s identity');
    });

    test('guardian name absent, email present', () {
      final GuardianRelationship r = GuardianRelationship.fromMap(<String, dynamic>{
        ..._baseMap(),
        'guardianEmail': 'arjun@example.com',
      }, 'r1');
      expect(r.guardianDisplayName, isNull);
      expect(r.guardianEmail, 'arjun@example.com');
    });

    test('protected person name absent', () {
      final GuardianRelationship r = GuardianRelationship.fromMap(<String, dynamic>{
        ..._baseMap(),
        'guardianDisplayName': 'Arjun',
      }, 'r1');
      expect(r.protectedPersonDisplayName, isNull);
    });

    test('legacy accepted and pending relationships parse (device times, no id, '
        'no identity)', () {
      for (final String status in <String>['accepted', 'pending']) {
        final GuardianRelationship r = GuardianRelationship.fromMap(<String, dynamic>{
          'guardianUid': 'g1',
          'protectedPersonUid': 'p1',
          'status': status,
          'role': 'other',
          'initiatedBy': 'g1',
          'createdAt': Timestamp.fromDate(DateTime.utc(2025, 1, 1)),
        }, 'legacy');
        expect(r.id, 'legacy');
        expect(r.status.value, status);
        expect(r.guardianDisplayName, isNull);
        expect(r.guardianEmail, isNull);
        expect(r.protectedPersonDisplayName, isNull);
      }
    });

    test('malformed identity values are ignored, never thrown', () {
      final GuardianRelationship r = GuardianRelationship.fromMap(<String, dynamic>{
        ..._baseMap(),
        'guardianDisplayName': 42,
        'guardianEmail': <String>['x'],
        'protectedPersonDisplayName': true,
      }, 'r1');
      expect(r.guardianDisplayName, isNull);
      expect(r.guardianEmail, isNull);
      expect(r.protectedPersonDisplayName, isNull);
    });

    test('equality, hashCode and copyWith include the identity fields', () {
      final GuardianRelationship a = _protectedSide(guardianName: 'Arjun');
      final GuardianRelationship b = _protectedSide(guardianName: 'Arjun');
      expect(a, b);
      expect(a.hashCode, b.hashCode);
      expect(a == _protectedSide(guardianName: 'Someone else'), isFalse);

      final GuardianRelationship c = a.copyWith(
        guardianEmail: 'arjun@example.com',
        protectedPersonDisplayName: 'Riya',
      );
      expect(c.guardianDisplayName, 'Arjun');
      expect(c.guardianEmail, 'arjun@example.com');
      expect(c.protectedPersonDisplayName, 'Riya');
      expect(c == a, isFalse);
    });

    test('there is no protected-person email field', () {
      final Map<String, dynamic> map = _protectedSide(guardianName: 'A', guardianEmail: 'a@x.com')
          .copyWith(protectedPersonDisplayName: 'Riya')
          .toMap();
      expect(map.keys.where((String k) => k.toLowerCase().contains('protectedpersonemail')),
          isEmpty);
    });
  });

  // ── Protected Person: guardian identity from the relationship only ─────────
  group('Protected Person data source', () {
    testWidgets('guardian identity comes from the relationship; no profile is read',
        (tester) async {
      _size(tester, 390, 1000);
      final _NoProfileReads users = _NoProfileReads();
      await tester.pumpWidget(_app(
        const ProtectedHomeScreen(),
        users: users,
        protectedSide: _protectedSide(guardianName: 'Arjun', guardianEmail: 'arjun@example.com'),
      ));
      await tester.pumpAndSettle();

      expect(_home(find.text('Arjun')), findsOneWidget);
      await _open(tester, _home(find.text('Arjun')));
      expect(_home(find.text('arjun@example.com')), findsOneWidget);
      expect(find.text('FROM PROFILE'), findsNothing);
      expect(users.requested, isEmpty, reason: 'users/{uid} must never be read');
    });

    testWidgets('only an email shared: the email is the identity', (tester) async {
      _size(tester, 390, 1000);
      final _NoProfileReads users = _NoProfileReads();
      await tester.pumpWidget(_app(
        const ProtectedHomeScreen(),
        users: users,
        protectedSide: _protectedSide(guardianEmail: 'arjun@example.com'),
      ));
      await tester.pumpAndSettle();
      expect(_home(find.text('arjun@example.com')), findsOneWidget);
      expect(users.requested, isEmpty);
    });

    testWidgets('older relationship without identity: "Your guardian", no profile read',
        (tester) async {
      _size(tester, 390, 1000);
      final _NoProfileReads users = _NoProfileReads();
      await tester.pumpWidget(_app(
        const ProtectedHomeScreen(),
        users: users,
        protectedSide: _protectedSide(),
      ));
      await tester.pumpAndSettle();
      expect(_home(find.text('Your guardian')), findsOneWidget);
      expect(users.requested, isEmpty);
    });

    testWidgets('no other profile fields appear (role, online state, dates)', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_app(
        const ProtectedHomeScreen(),
        users: _NoProfileReads(),
        protectedSide: _protectedSide(guardianName: 'Arjun', guardianEmail: 'arjun@example.com'),
      ));
      await tester.pumpAndSettle();
      await _open(tester, _home(find.text('Arjun')));
      for (final String leak in <String>['Admin', 'admin', 'Online', 'Offline', 'Last seen', '2020']) {
        expect(find.textContaining(leak), findsNothing, reason: leak);
      }
    });

    for (final (double w, double scale) in <(double, double)>[
      (320, 1.0), (320, 1.6), (320, 2.0), (390, 1.6), (1280, 1.0),
    ]) {
      testWidgets('${w.toInt()}px ${scale}x: a long name and email wrap in full',
          (tester) async {
        _size(tester, w, 900);
        await tester.pumpWidget(_app(
          const ProtectedHomeScreen(),
          users: _NoProfileReads(),
          protectedSide: _protectedSide(guardianName: _longName, guardianEmail: _longEmail),
          textScale: scale,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectFull(tester, _home(find.text(_longName)));
        await _open(tester, _home(find.text(_longName)));
        expect(tester.takeException(), isNull);
        _expectFull(tester, _home(find.text(_longEmail)));
      });
    }
  });

  // ── Connection page: what the relationship is, and since when ─────────────
  group('Connection page', () {
    for (final (String what, GuardianRelationship r, String who, List<String> details)
        in <(String, GuardianRelationship, String, List<String>)>[
      ('a named child', _guardianSide(protectedName: 'Riya Sharma'), 'Riya Sharma',
          <String>['Your child', 'You\'ve looked out for them since Mar 2, 2026']),
      ('role "other"', _guardianSide(protectedName: 'Riya', role: RelationshipRole.other), 'Riya',
          <String>['You\'ve looked out for them since Mar 2, 2026']),
      ('no shared name', _guardianSide(), 'Child',
          <String>['You\'ve looked out for them since Mar 2, 2026']),
      ('a guardian', _protectedSide(guardianName: 'Arjun'), 'Arjun',
          <String>['Your guardian since Mar 2, 2026']),
      ('an older guardian without identity', _protectedSide(), 'Your guardian',
          <String>['Your guardian since Mar 2, 2026']),
    ]) {
      testWidgets(what, (tester) async {
        _size(tester, 390, 1000);
        final _NoProfileReads users = _NoProfileReads();
        final bool guards = r.guardianUid == 'me';
        await tester.pumpWidget(_app(
          const ConnectionScreen(relationshipId: 'r1'),
          users: users,
          guardianSide: <GuardianRelationship>[if (guards) r],
          protectedSide: guards ? null : r,
        ));
        await tester.pumpAndSettle();
        final PersonHeading heading = tester.widget(find.byType(PersonHeading));
        expect(heading.name, who);
        expect(heading.details, details);
        expect(find.text(details.last), findsOneWidget);
        expect(users.requested, isEmpty);
      });
    }
  });

  // ── Guardian Home: protected person's own display name ─────────────────────
  group('Guardian Home', () {
    Finder card() => find.byType(ProtectedPersonCard);

    testWidgets('the shared name is the "who", with what is known about them',
        (tester) async {
      _size(tester, 390, 1000);
      final _NoProfileReads users = _NoProfileReads();
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        users: users,
        guardianSide: <GuardianRelationship>[_guardianSide(protectedName: 'Riya Sharma')],
      ));
      await tester.pumpAndSettle();

      expect(find.descendant(of: card(), matching: find.text('Riya Sharma')), findsOneWidget);
      // The avatar shows the name's initial.
      expect(find.descendant(of: card(), matching: find.text('R')), findsOneWidget);
      // Phase 13: their location sharing is known (off), so it says so.
      expect(find.descendant(of: card(), matching: find.text(ProtectedPersonCard.sharingOffMessage)),
          findsOneWidget);
      expect(users.requested, isEmpty, reason: 'users/{protectedPersonUid} is never read');
    });

    testWidgets('a name with role "other": no invented relationship', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        users: _NoProfileReads(),
        guardianSide: <GuardianRelationship>[
          _guardianSide(protectedName: 'Riya', role: RelationshipRole.other),
        ],
      ));
      await tester.pumpAndSettle();
      expect(find.descendant(of: card(), matching: find.text('Riya')), findsOneWidget);
      await _open(tester, find.descendant(of: card(), matching: find.text('Riya')));
      expect(find.text('Protected person'), findsNothing);
    });

    testWidgets('no shared name: falls back to the relationship, exactly as before',
        (tester) async {
      _size(tester, 390, 1000);
      final _NoProfileReads users = _NoProfileReads();
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        users: users,
        guardianSide: <GuardianRelationship>[_guardianSide()],
      ));
      await tester.pumpAndSettle();
      expect(find.descendant(of: card(), matching: find.text('Child')), findsOneWidget);
      expect(users.requested, isEmpty);
    });

    testWidgets('a blank name is treated as absent', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        users: _NoProfileReads(),
        guardianSide: <GuardianRelationship>[_guardianSide(protectedName: '   ')],
      ));
      await tester.pumpAndSettle();
      expect(find.descendant(of: card(), matching: find.text('Child')), findsOneWidget);
    });

    testWidgets('no email for the protected person, and no fake safety data', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        users: _NoProfileReads(),
        guardianSide: <GuardianRelationship>[_guardianSide(protectedName: 'Riya Sharma')],
      ));
      await tester.pumpAndSettle();
      // Opened, so everything the card can say is on it.
      await _open(tester, find.descendant(of: card(), matching: find.text('Riya Sharma')));
      expect(find.descendant(of: card(), matching: find.textContaining('@')), findsNothing);
      for (final String fake in <String>['Online', 'Safe', 'Last seen', 'min ago', '%']) {
        expect(find.descendant(of: card(), matching: find.textContaining(fake)), findsNothing,
            reason: fake);
      }
      // updatedAt (Apr 9) is never shown as a safety update.
      expect(find.textContaining('Apr 9'), findsNothing);
    });

    testWidgets('read once by screen readers, in hierarchy order', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      _size(tester, 390, 1000);
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        users: _NoProfileReads(),
        guardianSide: <GuardianRelationship>[_guardianSide(protectedName: 'Riya Sharma')],
      ));
      await tester.pumpAndSettle();

      final String label = tester.getSemantics(find.descendant(of: card(), matching: find.text('Riya Sharma'))).label;
      final List<int> order = <String>[
        'Riya Sharma', ProtectedPersonCard.sharingOffMessage,
      ].map(label.indexOf).toList();
      expect(order.every((int i) => i >= 0), isTrue, reason: label);
      expect(order, List<int>.of(order)..sort(), reason: label);
      expect('Riya Sharma'.allMatches(label), hasLength(1), reason: 'announced once');
      handle.dispose();
    });

    for (final (double w, double scale) in <(double, double)>[
      (320, 1.0), (320, 1.6), (320, 2.0), (390, 1.6), (1280, 1.0), (1920, 1.0),
    ]) {
      testWidgets('${w.toInt()}px ${scale}x: a long name wraps in full', (tester) async {
        _size(tester, w, 1000);
        await tester.pumpWidget(_app(
          const DashboardScreen(),
          users: _NoProfileReads(),
          guardianSide: <GuardianRelationship>[_guardianSide(protectedName: _longName)],
          textScale: scale,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        _expectFull(tester, find.descendant(of: card(), matching: find.text(_longName)));
      });
    }
  });
}
