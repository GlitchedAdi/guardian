// Phase 14C: role resolution and routing. The start route comes only from a
// resolved role: Protected Person exactly when the user is the protected
// person of an accepted relationship, otherwise Guardian. Slow or failed
// resolution is shown as such (Try again / Sign out) and is never treated as
// Guardian; a late success still navigates; signing out is never blocked.
// ignore_for_file: subtype_of_sealed_class
import 'dart:async';
import 'dart:collection';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/presentation/login_screen.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/repositories/auth_repository.dart';
import 'package:guardian/features/auth/repositories/firebase_auth_repository.dart';
import 'package:guardian/features/auth/services/firebase_auth_service.dart';
import 'package:guardian/features/auth/services/firestore_user_service.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/join_invitation_screen.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/family/repositories/relationship_repository.dart';
import 'package:guardian/features/family/services/relationship_service.dart';
import 'package:guardian/features/splash/presentation/splash_screen.dart';

// ── Fakes ────────────────────────────────────────────────────────────────────

final AppUser _me = AppUser(
  uid: 'me', name: 'Riya', email: 'riya@example.com', role: AuthRole.user,
  createdAt: DateTime(2026, 1, 1), isOnline: true,
);

class _Auth implements AuthRepository {
  /// What resolveInitialRoute does; a signed-in ordinary user by default.
  Future<AuthRouteTarget> Function() initialRoute = () async => AuthRouteTarget.user;

  /// What logout does; succeeds by default.
  Future<void> Function() onLogout = () async {};
  int logouts = 0;

  @override
  Future<AuthRouteTarget> resolveInitialRoute() => initialRoute();

  @override
  Future<void> logout() {
    logouts++;
    return onLogout();
  }

  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) async {}

  @override
  Stream<User?> authStateChanges() => const Stream<User?>.empty();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Each resolveExperience call takes the next scripted outcome.
class _Relationships implements RelationshipRepository {
  final Queue<Future<UserExperience> Function()> outcomes = Queue<Future<UserExperience> Function()>();
  int resolves = 0;

  void answer(UserExperience e) => outcomes.add(() async => e);
  void fail([Object error = const ExperienceUnresolved('test')]) => outcomes.add(() async => throw error);
  Completer<UserExperience> pending() {
    final Completer<UserExperience> c = Completer<UserExperience>();
    outcomes.add(() => c.future);
    return c;
  }

  @override
  Future<UserExperience> resolveExperience(String uid) {
    resolves++;
    return outcomes.removeFirst()();
  }

  /// "Open Guardian" appears when the code belongs to an accepted connection.
  @override
  Future<String> redeemInvitation({required String code, required String uid}) async =>
      throw const AlreadyConnected(relationshipId: 'rel-1', status: RelationshipStatus.accepted);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const String _guardianHome = 'GUARDIAN HOME';
const String _protectedHome = 'PROTECTED HOME';
const String _login = 'LOGIN';

GoRouter _router(String at, {Widget? login}) => GoRouter(
      initialLocation: at,
      routes: <RouteBase>[
        GoRoute(path: '/', name: 'splash', builder: (_, _) => const SplashScreen()),
        GoRoute(path: '/login', name: 'login', builder: (_, _) => login ?? const Text(_login)),
        GoRoute(path: '/user', name: 'user', builder: (_, _) => const Text(_guardianHome)),
        GoRoute(path: '/protected', name: 'protected', builder: (_, _) => const Text(_protectedHome)),
        GoRoute(path: '/admin', name: 'admin', builder: (_, _) => const Text('ADMIN')),
        GoRoute(path: '/family/join', name: 'family-join', builder: (_, _) => const JoinInvitationScreen()),
      ],
    );

class _Harness {
  _Harness(this.auth, this.relationships);
  final _Auth auth;
  final _Relationships relationships;
}

/// [autoRetry]: Riverpod's default automatic retry; off for deterministic
/// failures. [me]: the signed-in profile (null = none found).
Future<_Harness> _pump(
  WidgetTester tester, {
  String at = '/',
  _Auth? auth,
  _Relationships? relationships,
  AppUser? me,
  bool noProfile = false,
  bool autoRetry = false,
  Widget? login,
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final _Harness h = _Harness(auth ?? _Auth(), relationships ?? _Relationships());
  await tester.pumpWidget(ProviderScope(
    retry: autoRetry ? null : (_, _) => null,
    overrides: [
      authRepositoryProvider.overrideWithValue(h.auth),
      currentAppUserProvider.overrideWith((ref) async => noProfile ? null : (me ?? _me)),
      relationshipRepositoryProvider.overrideWithValue(h.relationships),
    ],
    child: MaterialApp.router(
      theme: AppTheme.dark(),
      routerConfig: _router(at, login: login),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ),
  ));
  return h;
}

/// The splash's branding pause, then resolution starts.
Future<void> _pastBranding(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 3));
  await tester.pump();
  await tester.pump();
}

/// The splash animates while resolving, so pump time rather than settle.
Future<void> _wait(WidgetTester tester, Duration d) async {
  await tester.pump(d);
  await tester.pump();
}

Finder _button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
    );

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(_button(label));
  await tester.tap(_button(label));
  await tester.pump();
  await tester.pump();
}

void _expectNoHome() {
  expect(find.text(_guardianHome), findsNothing, reason: 'never a Guardian fallback');
  expect(find.text(_protectedHome), findsNothing);
}

// ── Firestore query fake for RelationshipService.resolveExperience ───────────

class _Db implements FirebaseFirestore {
  _Db({required this.docs, required this.fromCache});
  final int docs;
  final bool fromCache;
  final List<(String, Object?)> filters = <(String, Object?)>[];

  @override
  CollectionReference<Map<String, dynamic>> collection(String path) => _Query(this) as dynamic;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Query implements CollectionReference<Map<String, dynamic>> {
  _Query(this._db);
  final _Db _db;

  @override
  Query<Map<String, dynamic>> where(Object field, {Object? isEqualTo, Object? isNotEqualTo,
      Object? isLessThan, Object? isLessThanOrEqualTo, Object? isGreaterThan,
      Object? isGreaterThanOrEqualTo, Object? arrayContains, Iterable<Object?>? arrayContainsAny,
      Iterable<Object?>? whereIn, Iterable<Object?>? whereNotIn, bool? isNull}) {
    _db.filters.add((field as String, isEqualTo));
    return this;
  }

  @override
  Future<QuerySnapshot<Map<String, dynamic>>> get([GetOptions? options]) async => _Snapshot(_db);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Snapshot implements QuerySnapshot<Map<String, dynamic>> {
  _Snapshot(this._db);
  final _Db _db;

  @override
  List<QueryDocumentSnapshot<Map<String, dynamic>>> get docs =>
      List<QueryDocumentSnapshot<Map<String, dynamic>>>.generate(_db.docs, (_) => _Doc());

  @override
  SnapshotMetadata get metadata => _Meta(_db.fromCache);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Doc implements QueryDocumentSnapshot<Map<String, dynamic>> {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Meta implements SnapshotMetadata {
  _Meta(this.isFromCache);

  @override
  final bool isFromCache;

  @override
  bool get hasPendingWrites => false;
}

// ── Sign-out fakes (FirebaseAuthRepository.logout) ───────────────────────────

class _FakeUser implements User {
  @override
  String get uid => 'me';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _AuthService implements FirebaseAuthService {
  User? user = _FakeUser();
  int signOuts = 0;

  @override
  User? get currentUser => user;

  @override
  Future<void> signOut() async {
    signOuts++;
    user = null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Presence implements FirestoreUserService {
  _Presence(this.update);
  final Future<void> Function() update;

  @override
  Future<void> updateOnlineStatus({required String uid, required bool isOnline}) => update();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('Start route: resolved by relationship direction', () {
    testWidgets('Guardian: not the protected person of any accepted relationship', (tester) async {
      final _Harness h = await _pump(tester);
      h.relationships.answer(UserExperience.guardian);
      await _pastBranding(tester);
      await tester.pumpAndSettle();
      expect(find.text(_guardianHome), findsOneWidget);
      expect(h.relationships.resolves, 1);
    });

    testWidgets('Protected Person: the protected person of an accepted relationship', (tester) async {
      final _Harness h = await _pump(tester);
      h.relationships.answer(UserExperience.protectedPerson);
      await _pastBranding(tester);
      await tester.pumpAndSettle();
      expect(find.text(_protectedHome), findsOneWidget);
    });

    testWidgets('signed out and admin routes are unchanged (no relationship lookup)', (tester) async {
      final _Harness out = await _pump(tester, auth: _Auth()..initialRoute = () async => AuthRouteTarget.login);
      await _pastBranding(tester);
      await tester.pumpAndSettle();
      expect(find.text(_login), findsOneWidget);
      expect(out.relationships.resolves, 0);

      final _Harness admin = await _pump(tester, auth: _Auth()..initialRoute = () async => AuthRouteTarget.admin);
      await _pastBranding(tester);
      await tester.pumpAndSettle();
      expect(find.text('ADMIN'), findsOneWidget);
      expect(admin.relationships.resolves, 0);
    });
  });

  group('Slow resolution', () {
    testWidgets('says so after a while, offers both actions, and never assumes Guardian', (tester) async {
      final _Harness h = await _pump(tester);
      final Completer<UserExperience> late = h.relationships.pending();
      await _pastBranding(tester);
      expect(find.text(SplashScreen.slowMessage), findsNothing);
      _expectNoHome();

      await _wait(tester, routeResolutionSlowAfter);
      expect(find.text(SplashScreen.slowMessage), findsOneWidget);
      expect(_button('Try again'), findsOneWidget);
      expect(_button('Sign out'), findsOneWidget);

      await _wait(tester, const Duration(minutes: 2));
      _expectNoHome();

      // It becomes available: the right home, without any action.
      late.complete(UserExperience.protectedPerson);
      await tester.pumpAndSettle();
      expect(find.text(_protectedHome), findsOneWidget);
      expect(h.relationships.resolves, 1);
    });
  });

  group('Resolution failure', () {
    testWidgets('a failed relationship read is an explicit state, not Guardian', (tester) async {
      final _Harness h = await _pump(tester);
      h.relationships.fail(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'));
      await _pastBranding(tester);
      expect(find.text(SplashScreen.failedMessage), findsOneWidget);
      expect(_button('Try again'), findsOneWidget);
      expect(_button('Sign out'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing, reason: 'nothing is in progress');
      await _wait(tester, const Duration(minutes: 2));
      _expectNoHome();
    });

    testWidgets('a failed profile or role read is unresolved too', (tester) async {
      final _Harness h = await _pump(
        tester,
        auth: _Auth()..initialRoute = () async => throw const AuthFailure('User profile not found.'),
      );
      await _pastBranding(tester);
      expect(find.text(SplashScreen.failedMessage), findsOneWidget);
      expect(h.relationships.resolves, 0);
      _expectNoHome();
    });

    testWidgets('no profile is not evidence of being a Guardian', (tester) async {
      final _Harness h = await _pump(tester, noProfile: true);
      await _pastBranding(tester);
      expect(find.text(SplashScreen.failedMessage), findsOneWidget);
      expect(h.relationships.resolves, 0);
      _expectNoHome();
    });

    testWidgets('Try again resolves afresh and recovers', (tester) async {
      final _Harness h = await _pump(tester);
      h.relationships
        ..fail()
        ..answer(UserExperience.protectedPerson);
      await _pastBranding(tester);
      expect(find.text(SplashScreen.failedMessage), findsOneWidget);

      await _tap(tester, 'Try again');
      await tester.pumpAndSettle();
      expect(find.text(_protectedHome), findsOneWidget);
      expect(h.relationships.resolves, 2);
    });

    testWidgets('Try again that fails again stays explicit (no loop, no fallback)', (tester) async {
      final _Harness h = await _pump(tester);
      h.relationships
        ..fail()
        ..fail();
      await _pastBranding(tester);
      await _tap(tester, 'Try again');
      await _wait(tester, const Duration(seconds: 1));
      expect(find.text(SplashScreen.failedMessage), findsOneWidget);
      expect(h.relationships.resolves, 2, reason: 'one resolution per request, no redirect loop');
      _expectNoHome();
    });

    testWidgets("Riverpod's automatic retry recovers from a transient failure", (tester) async {
      final _Harness h = await _pump(tester, autoRetry: true);
      h.relationships
        ..fail(FirebaseException(plugin: 'cloud_firestore', code: 'unavailable'))
        ..answer(UserExperience.protectedPerson);
      await _pastBranding(tester);
      _expectNoHome();
      await _wait(tester, const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text(_protectedHome), findsOneWidget);
      expect(h.relationships.resolves, 2);
    });
  });

  group('Sign out while unresolved', () {
    testWidgets('while resolution is pending: signs out, and a late result is ignored', (tester) async {
      final _Harness h = await _pump(tester);
      final Completer<UserExperience> late = h.relationships.pending();
      await _pastBranding(tester);
      await _wait(tester, routeResolutionSlowAfter);

      await _tap(tester, 'Sign out');
      await tester.pumpAndSettle();
      expect(h.auth.logouts, 1);
      expect(find.text(_login), findsOneWidget);

      late.complete(UserExperience.guardian);
      await tester.pumpAndSettle();
      expect(find.text(_login), findsOneWidget);
      _expectNoHome();
    });

    testWidgets('after a failure: signs out to Login', (tester) async {
      final _Harness h = await _pump(tester);
      h.relationships.fail();
      await _pastBranding(tester);
      await _tap(tester, 'Sign out');
      await tester.pumpAndSettle();
      expect(h.auth.logouts, 1);
      expect(find.text(_login), findsOneWidget);
    });

    testWidgets('a failed sign-out says so; both actions stay available', (tester) async {
      final _Auth auth = _Auth()..onLogout = () async => throw const AuthFailure('offline');
      final _Harness h = await _pump(tester, auth: auth);
      h.relationships
        ..fail()
        ..answer(UserExperience.guardian);
      await _pastBranding(tester);
      await _tap(tester, 'Sign out');
      await tester.pump();
      expect(find.text(SplashScreen.signOutFailedMessage), findsOneWidget);
      expect(find.text(_login), findsNothing);
      _expectNoHome();

      await _tap(tester, 'Try again');
      await tester.pumpAndSettle();
      expect(find.text(_guardianHome), findsOneWidget, reason: 'a resolved Guardian, not a fallback');
    });

    testWidgets('signing out marks presence best-effort: a hung or failed write never blocks it',
        (tester) async {
      for (final Future<void> Function() presence in <Future<void> Function()>[
        () => Completer<void>().future, // offline: the write never completes
        () async => throw const AuthFailure('permission-denied'),
      ]) {
        final _AuthService auth = _AuthService();
        bool done = false;
        unawaited(FirebaseAuthRepository(authService: auth, userService: _Presence(presence))
            .logout()
            .then((_) => done = true));
        await tester.pump(FirebaseAuthRepository.presenceTimeout + const Duration(milliseconds: 1));
        expect(done, isTrue);
        expect(auth.signOuts, 1);
        expect(auth.currentUser, isNull);
      }
    });
  });

  group('Other routes that resolve the role', () {
    testWidgets('after sign-in, an unresolved role goes to the start screen, not Guardian', (tester) async {
      final _Harness h = await _pump(tester, at: '/login', login: const LoginScreen());
      h.relationships.fail();
      await tester.pumpAndSettle();
      await tester.tap(_button('Login'));
      await tester.pump();
      await tester.pump();
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      _expectNoHome();
      // The start screen then shows the explicit state (and its timers end).
      h.relationships.fail();
      await _pastBranding(tester);
      expect(find.text(SplashScreen.failedMessage), findsOneWidget);
      _expectNoHome();
    });

    testWidgets('after sign-in, a slow role resolution goes to the start screen', (tester) async {
      final _Harness h = await _pump(tester, at: '/login', login: const LoginScreen());
      h.relationships.pending();
      await tester.pumpAndSettle();
      await tester.tap(_button('Login'));
      await tester.pump();
      await tester.pump(routeResolutionSlowAfter);
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      _expectNoHome();
      await _pastBranding(tester);
      _expectNoHome();
    });

    testWidgets('after sign-in, a resolved role navigates exactly as before', (tester) async {
      final _Harness h = await _pump(tester, at: '/login', login: const LoginScreen());
      h.relationships.answer(UserExperience.protectedPerson);
      await tester.pumpAndSettle();
      await tester.tap(_button('Login'));
      await tester.pumpAndSettle();
      expect(find.text(_protectedHome), findsOneWidget);
    });

    testWidgets('"Open Guardian" with an unresolved role goes to the start screen', (tester) async {
      final _Harness h = await _pump(tester, at: '/family/join');
      h.relationships.fail();
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'K7Q2M9XW4DPV8RTZ3HNB');
      await _tap(tester, 'Continue');
      await tester.pumpAndSettle();
      await _tap(tester, 'Open Guardian');
      await tester.pump();
      expect(find.byType(SplashScreen), findsOneWidget);
      _expectNoHome();
      h.relationships.fail();
      await _pastBranding(tester);
      expect(find.text(SplashScreen.failedMessage), findsOneWidget);
    });
  });

  group('Providers: no default destination', () {
    ProviderContainer container(_Relationships relationships, {AppUser? me, bool noProfile = false}) {
      final ProviderContainer c = ProviderContainer(
        retry: (_, _) => null,
        overrides: [
          authRepositoryProvider.overrideWithValue(_Auth()),
          currentAppUserProvider.overrideWith((ref) async => noProfile ? null : (me ?? _me)),
          relationshipRepositoryProvider.overrideWithValue(relationships),
        ],
      );
      addTearDown(c.dispose);
      return c;
    }

    test('the route follows the experience', () async {
      for (final (UserExperience e, AuthRouteTarget t) in <(UserExperience, AuthRouteTarget)>[
        (UserExperience.guardian, AuthRouteTarget.user),
        (UserExperience.protectedPerson, AuthRouteTarget.protectedPerson),
      ]) {
        final ProviderContainer c = container(_Relationships()..answer(e));
        final ProviderSubscription<Future<AuthRouteTarget>> s =
            c.listen(initialAppRouteProvider.future, (_, _) {});
        expect(await s.read(), t);
      }
    });

    test('a failed read fails the route; it never becomes Guardian', () async {
      final ProviderContainer c = container(_Relationships()..fail(StateError('read failed')));
      final ProviderSubscription<Future<AuthRouteTarget>> s =
          c.listen(initialAppRouteProvider.future, (_, _) {});
      await expectLater(s.read(), throwsA(isA<StateError>()));
      await expectLater(c.read(userExperienceProvider.future), throwsA(isA<StateError>()));
    });

    test('no profile: unresolved, not Guardian', () async {
      final ProviderContainer c = container(_Relationships(), noProfile: true);
      await expectLater(c.read(userExperienceProvider.future), throwsA(isA<ExperienceUnresolved>()));
    });
  });

  group('RelationshipService.resolveExperience: accepted relationship direction', () {
    test('asks only for accepted relationships where they are the protected person', () async {
      final _Db db = _Db(docs: 1, fromCache: false);
      expect(await RelationshipService(db).resolveExperience('me'), UserExperience.protectedPerson);
      expect(db.filters, <(String, Object?)>[('protectedPersonUid', 'me'), ('status', 'accepted')]);
    });

    test('none, confirmed by the server: Guardian', () async {
      expect(await RelationshipService(_Db(docs: 0, fromCache: false)).resolveExperience('me'),
          UserExperience.guardian);
    });

    test('none, but only the local cache answered (offline): unresolved', () async {
      await expectLater(RelationshipService(_Db(docs: 0, fromCache: true)).resolveExperience('me'),
          throwsA(isA<ExperienceUnresolved>()));
    });

    test('an accepted relationship in the cache is still evidence of Protected Person', () async {
      expect(await RelationshipService(_Db(docs: 1, fromCache: true)).resolveExperience('me'),
          UserExperience.protectedPerson);
    });
  });

  group('The unresolved state fits', () {
    for (final (double w, double h, double scale) in <(double, double, double)>[
      (320, 640, 1.0), (320, 640, 2.0), (390, 844, 1.6), (1280, 800, 1.0),
    ]) {
      testWidgets('${w.toInt()}px ${scale}x: failed state, no overflow', (tester) async {
        final _Harness harness = await _pump(tester, size: Size(w, h), textScale: scale);
        harness.relationships.fail();
        await _pastBranding(tester);
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        expect(find.text(SplashScreen.failedMessage), findsOneWidget);
        await tester.ensureVisible(_button('Sign out'));
        expect(_button('Sign out').hitTestable(), findsOneWidget);
      });
    }
  });
}
