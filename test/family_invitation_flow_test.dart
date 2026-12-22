// Phase 12: the family invitation flow, end to end through the real screens
// (repository faked; security is proven in the emulator rules suite).
import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import 'package:guardian/core/router/app_router.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/services/firestore_user_service.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/family_invitations_panel.dart';
import 'package:guardian/features/family/presentation/create_invitation_screen.dart';
import 'package:guardian/features/family/presentation/family_page.dart';
import 'package:guardian/features/family/presentation/invitation_redeem.dart';
import 'package:guardian/features/family/presentation/invitation_review_screen.dart';
import 'package:guardian/features/family/presentation/join_invitation_screen.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/family/repositories/relationship_repository.dart';
import 'package:guardian/features/family/services/code_scanner.dart';
import 'package:guardian/features/family/services/invitation_code.dart';
import 'package:guardian/features/protected/presentation/pages/protected_home_page.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';

import 'support/location_fakes.dart';

// ── Fixtures ─────────────────────────────────────────────────────────────────

const String _code = 'K7Q2M9XW4DPV8RTZ3HNB';

AppUser _user(String uid, String name) => AppUser(
      uid: uid,
      name: name,
      email: '$uid@example.com',
      role: AuthRole.user,
      createdAt: DateTime(2026, 1, 1),
      isOnline: true,
    );

final AppUser _alice = _user('alice', 'Alice Sharma');
final AppUser _bob = _user('bob', 'Bob Kumar');

GuardianRelationship _rel({
  String id = 'rel-1',
  String protectedPersonUid = 'bob',
  RelationshipStatus status = RelationshipStatus.pending,
  RelationshipRole role = RelationshipRole.child,
  DateTime? createdAt,
  String? guardianName = 'Alice Sharma',
  String? guardianEmail = 'alice@example.com',
  String? protectedName,
}) =>
    GuardianRelationship(
      id: id,
      guardianUid: 'alice',
      protectedPersonUid: protectedPersonUid,
      status: status,
      role: role,
      initiatedBy: 'alice',
      createdAt: createdAt ?? DateTime.now().subtract(const Duration(hours: 1)),
      acceptedAt: status == RelationshipStatus.accepted ? DateTime(2026, 10, 7) : null,
      updatedAt: DateTime(2026, 10, 7),
      guardianDisplayName: guardianName,
      guardianEmail: guardianEmail,
      protectedPersonDisplayName: protectedName,
    );

/// In-memory repository; every call is recorded.
class _Repo implements RelationshipRepository {
  final Map<String, GuardianRelationship> rels = <String, GuardianRelationship>{};
  final List<String> calls = <String>[];
  final StreamController<void> _changes = StreamController<void>.broadcast();

  Object? createError;
  Object Function(String code) redeem = (_) => 'rel-1';

  /// When set, the received-invitations stream fails with it.
  Object? pendingError;

  /// How many times this person's created invitations were queried.
  int createdWatches = 0;
  Completer<void>? hold;

  void put(GuardianRelationship r) {
    rels[r.id] = r;
    _changes.add(null);
  }

  Stream<T> _live<T>(T Function() read) async* {
    yield read();
    await for (final _ in _changes.stream) {
      yield read();
    }
  }

  List<GuardianRelationship> _where(bool Function(GuardianRelationship r) test) =>
      rels.values.where(test).toList();

  @override
  Future<CreatedInvitation> createInvitation({
    required String guardianUid,
    required RelationshipRole role,
    String? guardianDisplayName,
    String? guardianEmail,
  }) async {
    calls.add('create:$guardianUid:${role.value}:$guardianDisplayName:$guardianEmail');
    if (hold != null) await hold!.future;
    if (createError != null) throw createError!;
    return const CreatedInvitation(relationshipId: 'rel-new', code: _code);
  }

  @override
  Future<String> redeemInvitation({required String code, required String uid}) async {
    calls.add('redeem:$code:$uid');
    final Object result = redeem(code);
    if (result is Exception) throw result;
    return result as String;
  }

  @override
  Future<bool> acceptInvitation(String id, {String? displayName}) async {
    calls.add('accept:$id:$displayName');
    put(rels[id]!.copyWith(
      status: RelationshipStatus.accepted,
      acceptedAt: DateTime(2026, 10, 7),
      protectedPersonDisplayName: displayName,
    ));
    return true;
  }

  @override
  Future<void> updateRelationshipStatus(String id, RelationshipStatus status) async {
    calls.add('status:$id:${status.value}');
    put(rels[id]!.copyWith(status: status));
  }

  @override
  Stream<GuardianRelationship?> watchRelationship(String id) => _live(() => rels[id]);

  @override
  Stream<List<GuardianRelationship>> getRelationshipsForGuardian(String uid) => _live(() =>
      _where((r) => r.guardianUid == uid && r.status == RelationshipStatus.accepted));

  @override
  Stream<List<GuardianRelationship>> getRelationshipsForProtectedPerson(String uid) => _live(() =>
      _where((r) => r.protectedPersonUid == uid && r.status == RelationshipStatus.accepted));

  @override
  Stream<List<GuardianRelationship>> getPendingInvitations(String uid) {
    final Object? error = pendingError;
    if (error != null) return Stream<List<GuardianRelationship>>.error(error);
    return _live(() =>
        _where((r) => r.protectedPersonUid == uid && r.status == RelationshipStatus.pending));
  }

  @override
  Stream<List<GuardianRelationship>> getPendingInvitationsCreatedBy(String uid) {
    createdWatches++;
    return _live(() =>
        _where((r) => r.guardianUid == uid && r.status == RelationshipStatus.pending));
  }

  /// As the real service: protected person only with an accepted relationship.
  @override
  Future<UserExperience> resolveExperience(String uid) async =>
      rels.values.any((r) => r.protectedPersonUid == uid && r.status == RelationshipStatus.accepted)
          ? UserExperience.protectedPerson
          : UserExperience.guardian;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Any profile read is recorded; the flows must make none.
class _NoProfileReads implements FirestoreUserService {
  final List<String> requested = <String>[];

  @override
  Future<AppUser?> fetchUser(String uid) async {
    requested.add(uid);
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) {
    requested.add('${invocation.memberName}');
    return super.noSuchMethod(invocation);
  }
}

/// A device without a camera to scan with: the typing path these tests cover
/// (scanning is in invitation_qr_test.dart).
class _TypingOnly implements CodeScanner {
  @override
  bool get isSupported => false;
  @override
  CodeScannerSession open() => throw UnimplementedError();
}

/// Same route names as AppRouter.
GoRouter _router(String initialLocation) => GoRouter(
      initialLocation: initialLocation,
      routes: <RouteBase>[
        GoRoute(path: '/user', name: 'user', builder: (_, _) => const DashboardScreen()),
        GoRoute(path: '/protected', name: 'protected', builder: (_, _) => const ProtectedHomeScreen()),
        GoRoute(
          path: '/family/invite',
          name: 'family-invite',
          builder: (_, _) => CreateInvitationScreen(now: () => DateTime(2026, 10, 7)),
        ),
        GoRoute(path: '/family/join', name: 'family-join', builder: (_, _) => const JoinInvitationScreen()),
        GoRoute(
          path: '/family/invitation/:id',
          name: 'family-invitation',
          builder: (_, GoRouterState s) => InvitationReviewScreen(relationshipId: s.pathParameters['id']!),
        ),
      ],
    );

class _Harness {
  _Harness(this.repo, this.users);
  final _Repo repo;
  final _NoProfileReads users;
}

Future<_Harness> _pump(
  WidgetTester tester, {
  required AppUser me,
  String at = '/user',
  _Repo? repo,
  double width = 390,
  double height = 900,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final _Harness h = _Harness(repo ?? _Repo(), _NoProfileReads());
  // A fresh scope per pump: overrides (e.g. who is signed in) apply anew.
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [
      ...locationOverrides(),
      currentAppUserProvider.overrideWith((ref) async => me),
      relationshipRepositoryProvider.overrideWithValue(h.repo),
      firestoreUserServiceProvider.overrideWithValue(h.users),
      codeScannerProvider.overrideWithValue(_TypingOnly()),
    ],
    child: MaterialApp.router(
      theme: AppTheme.dark(),
      routerConfig: _router(at),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
    ),
  ));
  await tester.pumpAndSettle();
  return h;
}

Finder _button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
    );

Future<void> _tap(WidgetTester tester, String label) async {
  await tester.ensureVisible(find.text(label).last);
  await tester.pumpAndSettle();
  await tester.tap(find.text(label).last);
  await tester.pumpAndSettle();
}

const String _receivedText = 'wants to be your guardian. Nothing is shared unless you accept.';

/// From Home to the screen that creates a code.
Future<void> _openCreate(WidgetTester tester) async {
  await _tap(tester, 'Add family');
  await _tap(tester, 'Show my code');
}

void _expectFull(WidgetTester tester, Finder text) {
  expect(text, findsWidgets);
  final Finder painted = find.descendant(of: text, matching: find.byType(RichText));
  expect(painted, findsWidgets);
  for (final Element e in painted.evaluate()) {
    final RenderParagraph p = e.renderObject! as RenderParagraph;
    expect(p.didExceedMaxLines, isFalse);
  }
}

void main() {
  test('the routes exist in the app router, and no code appears in any URL', () {
    expect(AppRouter.router.namedLocation('family-invite'), '/family/invite');
    expect(AppRouter.router.namedLocation('family-join'), '/family/join');
    expect(AppRouter.router.namedLocation('family-scan'), '/family/scan');
    expect(
      AppRouter.router.namedLocation('family-invitation', pathParameters: <String, String>{'id': 'rel-1'}),
      '/family/invitation/rel-1',
    );
  });

  // ── Guardian ──────────────────────────────────────────────────────────────
  group('Guardian: create an invitation', () {
    testWidgets('Home offers one "Add family", which asks which way round', (tester) async {
      await _pump(tester, me: _alice);
      expect(_button('Add family'), findsOneWidget);
      await _tap(tester, 'Add family');
      expect(find.text('Show my code'), findsOneWidget);
      expect(find.text('Enter a code'), findsOneWidget);
    });

    testWidgets('creating shows the code once, formatted, with honest copy', (tester) async {
      final _Harness h = await _pump(tester, me: _alice);
      await _openCreate(tester);
      expect(find.text('Who are you adding?'), findsOneWidget);
      expect(find.textContaining(breakableEmail('Alice Sharma, alice@example.com')), findsOneWidget,
          reason: 'says what they will see before it is created');

      await _tap(tester, 'Child');

      expect(h.repo.calls, <String>['create:alice:child:Alice Sharma:alice@example.com']);
      expect(find.text('Let them scan this'), findsOneWidget);
      expect(find.text('K7Q2-M9XW-4DPV-\n8RTZ-3HNB'), findsOneWidget);
      expect(find.textContaining('Works once, until Oct 14, 2026'), findsOneWidget);
      expect(find.textContaining('is shown only here. Give it only to the person you mean'), findsOneWidget);
      for (final String dishonest in <String>['Invitation sent', 'Sent to', 'Delivered', 'notified']) {
        expect(find.textContaining(dishonest), findsNothing, reason: dishonest);
      }
    });

    testWidgets('the code is announced character by character and is selectable', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester, me: _alice, at: '/family/invite');
      await _tap(tester, 'Other');

      expect(find.bySemanticsLabel('Invitation code: K 7 Q 2, M 9 X W, 4 D P V, 8 R T Z, 3 H N B'),
          findsOneWidget);
      expect(find.byType(SelectableText), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Copy code puts the code on the clipboard and says so', (tester) async {
      final List<String> clipboard = <String>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform,
          (MethodCall call) async {
        if (call.method == 'Clipboard.setData') {
          clipboard.add((call.arguments as Map<Object?, Object?>)['text']! as String);
        }
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger
          .setMockMethodCallHandler(SystemChannels.platform, null));

      await _pump(tester, me: _alice, at: '/family/invite');
      await _tap(tester, 'Other');
      await _tap(tester, 'Copy code');

      expect(clipboard, <String>['K7Q2-M9XW-4DPV-8RTZ-3HNB']);
      expect(find.text('Copied'), findsOneWidget);
      // Ready to copy again a moment later.
      await tester.pump(const Duration(seconds: 2));
      await tester.pumpAndSettle();
      expect(find.text('Copied'), findsNothing);
    });

    testWidgets('a failure says so and shows no code', (tester) async {
      final _Repo repo = _Repo()..createError = Exception('offline');
      await _pump(tester, me: _alice, at: '/family/invite', repo: repo);
      await _tap(tester, 'Other');
      expect(find.textContaining('Couldn\'t create the code'), findsOneWidget);
      expect(find.text('Let them scan this'), findsNothing);
    });

    testWidgets('while creating, the action is inactive and shows progress', (tester) async {
      final _Repo repo = _Repo()..hold = Completer<void>();
      await _pump(tester, me: _alice, at: '/family/invite', repo: repo);
      await tester.ensureVisible(find.text('Parent'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Parent'));
      await tester.pump();
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(tester.widget<ButtonStyleButton>(_button('Parent')).onPressed, isNull);
      expect(tester.widget<ButtonStyleButton>(_button('Child')).onPressed, isNull,
          reason: 'one code, for one answer');
      repo.hold!.complete();
      await tester.pumpAndSettle();
    });

    testWidgets('Close returns to Home', (tester) async {
      await _pump(tester, me: _alice);
      await _openCreate(tester);
      await _tap(tester, 'Other');
      await _tap(tester, 'Close');
      expect(find.byType(DashboardScreen), findsOneWidget);
    });
  });

  group('Guardian: pending invitations on Home', () {
    testWidgets('an unused invitation shows when it expires, and can be cancelled',
        (tester) async {
      final _Repo repo = _Repo()..put(_rel(protectedPersonUid: ''));
      await _pump(tester, me: _alice, repo: repo);

      expect(find.textContaining('Code not used yet. Works until'), findsOneWidget);
      expect(find.text('Cancel invitation'), findsNothing, reason: 'one quiet line until opened');

      await _tap(tester, 'Waiting for your child to join');
      await _tap(tester, 'Cancel invitation');
      expect(repo.calls, <String>['status:rel-1:cancelled']);
      expect(find.text('Waiting for your child to join'), findsNothing);
    });

    testWidgets('a used code says it is waiting for their answer (no name yet)', (tester) async {
      final _Repo repo = _Repo()..put(_rel());
      await _pump(tester, me: _alice, repo: repo);
      expect(find.text('Waiting for your child to answer'), findsOneWidget);
      expect(find.textContaining('Bob'), findsNothing);
    });

    testWidgets('an expired, unused invitation says so (text and icon, not colour)',
        (tester) async {
      final _Repo repo = _Repo()
        ..put(_rel(protectedPersonUid: '', createdAt: DateTime.now().subtract(const Duration(days: 8))));
      await _pump(tester, me: _alice, repo: repo);
      expect(find.text('Invitation expired'), findsOneWidget);
      await _tap(tester, 'Invitation expired');
      await _tap(tester, 'Remove');
      expect(repo.calls, <String>['status:rel-1:cancelled']);
    });

    testWidgets('after acceptance, Home shows the protected person\'s own name', (tester) async {
      final _Repo repo = _Repo()
        ..put(_rel(status: RelationshipStatus.accepted, protectedName: 'Bob Kumar'));
      final _Harness h = await _pump(tester, me: _alice, repo: repo);
      expect(find.descendant(of: find.byType(ProtectedPersonCard), matching: find.text('Bob Kumar')),
          findsOneWidget);
      expect(find.textContaining('Waiting for'), findsNothing);
      expect(h.users.requested, isEmpty);
    });

    testWidgets('a legacy accepted relationship (no names) still shows as before', (tester) async {
      final _Repo repo = _Repo()
        ..put(_rel(status: RelationshipStatus.accepted, guardianName: null, guardianEmail: null));
      await _pump(tester, me: _alice, repo: repo);
      expect(find.descendant(of: find.byType(ProtectedPersonCard), matching: find.text('Child')),
          findsOneWidget);
    });
  });

  // ── Protected person ──────────────────────────────────────────────────────
  group('Invited person: redeem, review, answer', () {
    testWidgets('an unusable code gets one generic message', (tester) async {
      final _Repo repo = _Repo()..redeem = (_) => const InvitationUnavailable();
      final _Harness h = await _pump(tester, me: _bob, at: '/family/join', repo: repo);
      await tester.enterText(find.byType(TextField), 'WRONG');
      await _tap(tester, 'Continue');

      expect(h.repo.calls, <String>['redeem:WRONG:bob']);
      expect(find.text(InvitationMessages.unavailable), findsOneWidget);
      expect(find.textContaining('belongs to'), findsNothing);
    });

    testWidgets('an invitation from that guardian is already waiting: named, with Review invitation',
        (tester) async {
      final _Repo repo = _Repo()
        ..put(_rel(id: 'rel-old'))
        ..redeem = (_) => const AlreadyConnected(
              relationshipId: 'rel-old',
              status: RelationshipStatus.pending,
              guardianDisplayName: 'Alice Sharma',
              guardianEmail: 'alice@example.com',
            );
      final _Harness h = await _pump(tester, me: _bob, at: '/family/join', repo: repo);
      await tester.enterText(find.byType(TextField), _code);
      await _tap(tester, 'Continue');

      expect(find.text(InvitationMessages.pending('Alice Sharma')), findsOneWidget);
      expect(find.textContaining('Check Home'), findsNothing);
      expect(find.text('Open Guardian'), findsNothing);

      await _tap(tester, 'Review invitation');
      // The existing invitation's own review, unchanged: nothing new created.
      expect(find.text('wants to be your guardian.'), findsOneWidget);
      expect(find.text('Accept'), findsOneWidget);
      expect(h.repo.calls, <String>['redeem:$_code:bob']);
      expect(repo.rels.keys, <String>['rel-old']);
      expect(repo.rels['rel-old']!.status, RelationshipStatus.pending);
    });

    testWidgets('already connected to that guardian: named, and opens their Guardian', (tester) async {
      final _Repo repo = _Repo()
        ..put(_rel(id: 'rel-old', status: RelationshipStatus.accepted))
        ..redeem = (_) => const AlreadyConnected(
              relationshipId: 'rel-old',
              status: RelationshipStatus.accepted,
              guardianDisplayName: 'Alice Sharma',
            );
      final _Harness h = await _pump(tester, me: _bob, at: '/family/join', repo: repo);
      await tester.enterText(find.byType(TextField), _code);
      await _tap(tester, 'Continue');

      expect(find.text(InvitationMessages.connected('Alice Sharma')), findsOneWidget);
      expect(find.text('Review invitation'), findsNothing);
      await _tap(tester, 'Open Guardian');
      expect(find.byType(ProtectedHomeScreen), findsOneWidget);
      expect(h.repo.calls, <String>['redeem:$_code:bob']);
    });

    testWidgets('Open Guardian follows the resolved experience; it never assumes it', (tester) async {
      // The connection ended meanwhile: resolution says guardian, so Home.
      final _Repo repo = _Repo()
        ..redeem = (_) => const AlreadyConnected(
              relationshipId: 'rel-old',
              status: RelationshipStatus.accepted,
            );
      await _pump(tester, me: _bob, at: '/family/join', repo: repo);
      await tester.enterText(find.byType(TextField), _code);
      await _tap(tester, 'Continue');
      // No identity on the relationship (older record): a neutral name.
      expect(find.text(InvitationMessages.connected('this guardian')), findsOneWidget);
      await _tap(tester, 'Open Guardian');
      expect(find.byType(ProtectedHomeScreen), findsNothing);
      expect(find.byType(DashboardScreen), findsOneWidget);
    });

    testWidgets('their own code is recognised without trying to claim it', (tester) async {
      final String ownId = InvitationCode.idFor(_code);
      final _Repo repo = _Repo()
        ..put(_rel(id: 'mine', protectedPersonUid: '').copyWith(invitationId: ownId));
      final _Harness h = await _pump(tester, me: _alice, repo: repo);
      await _tap(tester, 'Add family');
      await _tap(tester, 'Enter a code');
      await tester.enterText(find.byType(TextField), 'k7q2-m9xw-4dpv-8rtz-3hnb');
      await _tap(tester, 'Continue');

      expect(find.text(InvitationMessages.own), findsOneWidget);
      expect(h.repo.calls.where((String c) => c.startsWith('redeem')), isEmpty);
      expect(repo.rels['mine']!.protectedPersonUid, '');
      // Another code still goes through the normal redeem.
      await tester.enterText(find.byType(TextField), 'ZZZZZZZZZZZZZZZZZZZZ');
      await _tap(tester, 'Continue');
      expect(h.repo.calls.where((String c) => c.startsWith('redeem')), hasLength(1));
    });

    testWidgets('own-code check starts no read of its own', (tester) async {
      final _Repo repo = _Repo()
        ..put(_rel(id: 'mine', protectedPersonUid: '').copyWith(invitationId: InvitationCode.idFor(_code)))
        ..redeem = (_) => const InvitationUnavailable();
      // Straight to the code screen: their invitations were never loaded.
      final _Harness h = await _pump(tester, me: _alice, at: '/family/join', repo: repo);
      await tester.enterText(find.byType(TextField), _code);
      await _tap(tester, 'Continue');
      expect(repo.createdWatches, 0);
      // Falls back to the normal path (the rules refuse a guardian's own code).
      expect(h.repo.calls, <String>['redeem:$_code:alice']);
      expect(find.text(InvitationMessages.unavailable), findsOneWidget);
    });

    testWidgets('a network failure is not presented as an invalid code', (tester) async {
      final _Repo repo = _Repo()..redeem = (_) => Exception('offline');
      await _pump(tester, me: _bob, at: '/family/join', repo: repo);
      await tester.enterText(find.byType(TextField), _code);
      await _tap(tester, 'Continue');
      expect(find.textContaining('Couldn\'t check the code'), findsOneWidget);
      expect(find.text(InvitationMessages.unavailable), findsNothing);
    });

    testWidgets('a valid code leads to the review, showing who invited (from the relationship)',
        (tester) async {
      final _Repo repo = _Repo()..put(_rel());
      final _Harness h = await _pump(tester, me: _bob, at: '/family/join', repo: repo);
      await tester.enterText(find.byType(TextField), 'k7q2-m9xw-4dpv-8rtz-3hnb');
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();

      expect(find.text('wants to be your guardian.'), findsOneWidget);
      expect(find.text('Alice Sharma'), findsOneWidget);
      expect(find.text(breakableEmail('alice@example.com')), findsOneWidget);
      expect(find.text('wants to be your guardian.'), findsOneWidget);
      // Phase 13: location only by choice, on either side; nothing else.
      expect(find.text(InvitationReviewScreen.locationStatement), findsOneWidget);
      expect(find.text(InvitationReviewScreen.notSharedStatement), findsOneWidget);
      expect(find.textContaining('doesn\'t share your location'), findsNothing);
      for (final String claim in <String>['automatic', 'continuous', 'live', 'always']) {
        expect(find.textContaining(claim), findsNothing, reason: claim);
      }
      expect(h.users.requested, isEmpty, reason: 'the guardian\'s profile is never read');
    });

    testWidgets('accept: shares only their own name, then opens the Protected Person home',
        (tester) async {
      final _Repo repo = _Repo()..put(_rel());
      final _Harness h = await _pump(tester, me: _bob, at: '/family/invitation/rel-1', repo: repo);
      await _tap(tester, 'Accept');

      expect(h.repo.calls, <String>['accept:rel-1:Bob Kumar']);
      expect(find.byType(ProtectedHomePage), findsOneWidget);
      expect(find.descendant(of: find.byType(ProtectedHomePage), matching: find.text('Alice Sharma')),
          findsOneWidget);
      expect(h.users.requested, isEmpty);
    });

    testWidgets('decline: rejected, nothing shared', (tester) async {
      final _Repo repo = _Repo()..put(_rel());
      final _Harness h = await _pump(tester, me: _bob, at: '/family/invitation/rel-1', repo: repo);
      await _tap(tester, 'Decline');

      expect(h.repo.calls, <String>['status:rel-1:rejected']);
      expect(find.text('You declined this invitation. Nothing was shared.'), findsOneWidget);
      expect(repo.rels['rel-1']!.protectedPersonDisplayName, isNull);
    });

    for (final (RelationshipStatus status, String message) in <(RelationshipStatus, String)>[
      (RelationshipStatus.cancelled, 'This invitation was cancelled by the person who sent it.'),
      (RelationshipStatus.rejected, 'You declined this invitation. Nothing was shared.'),
      (RelationshipStatus.removed, 'This connection has ended.'),
    ]) {
      testWidgets('${status.value}: no Accept is offered', (tester) async {
        final _Repo repo = _Repo()..put(_rel(status: status));
        await _pump(tester, me: _bob, at: '/family/invitation/rel-1', repo: repo);
        expect(find.text(message), findsOneWidget);
        expect(find.text('Accept'), findsNothing);
      });
    }

    testWidgets('already accepted: says so', (tester) async {
      final _Repo repo = _Repo()..put(_rel(status: RelationshipStatus.accepted));
      await _pump(tester, me: _bob, at: '/family/invitation/rel-1', repo: repo);
      expect(find.text('You\'re connected'), findsOneWidget);
      expect(find.text('Accept'), findsNothing);
    });

    testWidgets('missing, or bound to someone else: the same generic message', (tester) async {
      await _pump(tester, me: _bob, at: '/family/invitation/nope');
      expect(find.text(InvitationReviewScreen.unavailableMessage), findsOneWidget);

      final _Repo repo = _Repo()..put(_rel(protectedPersonUid: 'eve'));
      await _pump(tester, me: _bob, at: '/family/invitation/rel-1', repo: repo);
      expect(find.text(InvitationReviewScreen.unavailableMessage), findsOneWidget);
      expect(find.text('Alice Sharma'), findsNothing);
    });

    testWidgets('a received invitation appears on Home with a Review action', (tester) async {
      final _Repo repo = _Repo()..put(_rel());
      await _pump(tester, me: _bob, repo: repo);
      expect(find.text(_receivedText), findsOneWidget);
      await _tap(tester, 'Review invitation');
      expect(find.text('wants to be your guardian.'), findsOneWidget);
    });

    testWidgets('pending is never a protected person, on either side', (tester) async {
      final _Repo repo = _Repo()..put(_rel());
      // B: the invitation card, not a connection.
      await _pump(tester, me: _bob, repo: repo);
      expect(find.text(_receivedText), findsOneWidget);
      expect(find.byType(ProtectedPersonCard), findsNothing);
      expect(find.text('No one connected yet'), findsOneWidget);
      // A: still "Code used. Waiting for their answer.", not a protected person.
      await _pump(tester, me: _alice, repo: repo);
      expect(find.text('Waiting for your child to answer'), findsOneWidget);
      expect(find.byType(ProtectedPersonCard), findsNothing);
    });

    testWidgets('B accepts: A sees B, and B resolves to Protected Person', (tester) async {
      final _Repo repo = _Repo()..put(_rel());
      await _pump(tester, me: _bob, at: '/family/invitation/rel-1', repo: repo);
      await _tap(tester, 'Accept');
      expect(find.byType(ProtectedHomeScreen), findsOneWidget);
      final ProviderContainer bob =
          ProviderScope.containerOf(tester.element(find.byType(ProtectedHomeScreen)));
      expect(await bob.read(userExperienceProvider.future), UserExperience.protectedPerson);

      await _pump(tester, me: _alice, repo: repo);
      expect(find.descendant(of: find.byType(ProtectedPersonCard), matching: find.text('Bob Kumar')),
          findsOneWidget);
      expect(find.text('Waiting for your child to answer'), findsNothing);
    });

    testWidgets('received invitations that fail to load say so, with Try again', (tester) async {
      final _Repo repo = _Repo()..pendingError = Exception('offline');
      await _pump(tester, me: _bob, repo: repo);
      expect(find.text(FamilyInvitationsPanel.receivedErrorMessage), findsOneWidget);
      expect(find.text(_receivedText), findsNothing);

      repo
        ..pendingError = null
        ..put(_rel());
      await tester.ensureVisible(find.widgetWithText(TextButton, 'Try again'));
      await tester.tap(find.widgetWithText(TextButton, 'Try again'));
      await tester.pumpAndSettle();
      expect(find.text(FamilyInvitationsPanel.receivedErrorMessage), findsNothing);
      expect(find.text(_receivedText), findsOneWidget);
    });
  });

  // ── Accessibility ─────────────────────────────────────────────────────────
  group('Keyboard and screen readers', () {
    testWidgets('existing invitation: one named Review invitation button, reachable and usable by keyboard',
        (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final _Repo repo = _Repo()
        ..put(_rel(id: 'rel-old'))
        ..redeem = (_) => const AlreadyConnected(
              relationshipId: 'rel-old',
              status: RelationshipStatus.pending,
              guardianDisplayName: 'Alice Sharma',
            );
      await _pump(tester, me: _bob, at: '/family/join', repo: repo);
      await tester.enterText(find.byType(TextField), _code);
      await _tap(tester, 'Continue');

      expect(find.bySemanticsLabel('Review invitation'), findsOneWidget);
      expect(
        tester.getSemantics(_button('Review invitation')).getSemanticsData().flagsCollection.isButton,
        isTrue,
      );
      // The explanation is announced (live region), as text.
      expect(
        tester
            .getSemantics(find.text(InvitationMessages.pending('Alice Sharma')))
            .getSemanticsData()
            .flagsCollection
            .isLiveRegion,
        isTrue,
      );

      bool focused() => Focus.of(tester.element(find.text('Review invitation'))).hasFocus;
      for (int i = 0; i < 12 && !focused(); i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
      }
      expect(focused(), isTrue);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('wants to be your guardian.'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('Try again is a named button', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final _Repo repo = _Repo()..pendingError = Exception('offline');
      await _pump(tester, me: _bob, repo: repo);
      expect(find.bySemanticsLabel('Try again'), findsOneWidget);
      expect(
        tester
            .getSemantics(find.widgetWithText(TextButton, 'Try again'))
            .getSemanticsData()
            .flagsCollection
            .isButton,
        isTrue,
      );
      handle.dispose();
    });

    testWidgets('create: Tab reaches back and every type; Enter creates', (tester) async {
      final _Harness h = await _pump(tester, me: _alice, at: '/family/invite');
      final List<String> order = <String>[];
      for (int i = 0; i < 7; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        final BuildContext c = FocusManager.instance.primaryFocus!.context!;
        String? text;
        void find_(Element e) {
          if (text != null) return;
          if (e.widget is Text) text = (e.widget as Text).data;
          e.visitChildElements(find_);
        }
        (c as Element).visitChildElements(find_);
        order.add(text ?? c.findAncestorWidgetOfExactType<Tooltip>()?.message ?? '?');
      }
      expect(order, <String>['Back', 'Child', 'Parent', 'Spouse', 'Sibling', 'Friend', 'Other']);

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(h.repo.calls, <String>['create:alice:other:Alice Sharma:alice@example.com']);
      expect(find.text('Let them scan this'), findsOneWidget);
    });

    testWidgets('nothing is chosen for them: each type is a button', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester, me: _alice, at: '/family/invite');
      expect(tester.getSemantics(_button('Other')), isSemantics(isButton: true));
      expect(tester.getSemantics(_button('Child')), isSemantics(isButton: true));
      handle.dispose();
    });

    testWidgets('review: Accept and Decline are named buttons, reachable by Tab', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      final _Repo repo = _Repo()..put(_rel());
      await _pump(tester, me: _bob, at: '/family/invitation/rel-1', repo: repo);
      expect(tester.getSemantics(_button('Accept')), isSemantics(label: 'Accept', isButton: true));
      expect(tester.getSemantics(_button('Decline')), isSemantics(label: 'Decline', isButton: true));

      final List<FocusNode?> seen = <FocusNode?>[];
      for (int i = 0; i < 3; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        seen.add(FocusManager.instance.primaryFocus);
      }
      expect(seen[1], same(Focus.of(tester.element(find.text('Accept')))));
      expect(seen[2], same(Focus.of(tester.element(find.text('Decline')))));
      handle.dispose();
    });

    testWidgets('Android back from a family screen returns to Home', (tester) async {
      await _pump(tester, me: _alice);
      await _openCreate(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(DashboardScreen), findsOneWidget);
      expect(find.byType(CreateInvitationScreen), findsNothing);
    });

    testWidgets('targets are at least 48dp on Windows', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final _Repo repo = _Repo()..put(_rel(protectedPersonUid: ''));
      await _pump(tester, me: _alice, at: '/family/invite', repo: repo);
      for (final String label in <String>['Child', 'Other']) {
        expect(tester.getSize(find.ancestor(of: find.text(label), matching: find.byWidgetPredicate(
                (Widget w) => w is ButtonStyleButton)).first).height,
            greaterThanOrEqualTo(48), reason: label);
      }
      expect(tester.getSize(find.byType(BackButton)).height, greaterThanOrEqualTo(48));
      debugDefaultTargetPlatformOverride = null;
    });
  });

  // ── Responsive ────────────────────────────────────────────────────────────
  group('Responsive and large text: existing invitation, own code, load failure', () {
    const String longName = 'Anantharaman Venkatasubramanian-Krishnamoorthy';
    for (final (double w, double scale) in <(double, double)>[
      (320, 1.0), (320, 1.6), (320, 2.0), (390, 1.6), (1280, 1.0),
    ]) {
      testWidgets('${w.toInt()}px ${scale}x', (tester) async {
        for (final RelationshipStatus status in <RelationshipStatus>[
          RelationshipStatus.pending,
          RelationshipStatus.accepted,
        ]) {
          final _Repo repo = _Repo()
            ..redeem = (_) => AlreadyConnected(
                  relationshipId: 'rel-old',
                  status: status,
                  guardianDisplayName: longName,
                );
          await _pump(tester, me: _bob, at: '/family/join', repo: repo,
              width: w, height: 900, textScale: scale);
          await tester.enterText(find.byType(TextField), _code);
          await _tap(tester, 'Continue');
          expect(tester.takeException(), isNull);
          final String message = status == RelationshipStatus.pending
              ? InvitationMessages.pending(longName)
              : InvitationMessages.connected(longName);
          _expectFull(tester, find.text(message));
          final String action = status == RelationshipStatus.pending ? 'Review invitation' : 'Open Guardian';
          await tester.ensureVisible(find.text(action));
          await tester.pumpAndSettle();
          expect(find.text(action).hitTestable(), findsOneWidget);
        }

        final _Repo own = _Repo()
          ..put(_rel(id: 'mine', protectedPersonUid: '').copyWith(invitationId: InvitationCode.idFor(_code)));
        await _pump(tester, me: _alice, repo: own, width: w, height: 900, textScale: scale);
        await _tap(tester, 'Add family');
      await _tap(tester, 'Enter a code');
        await tester.enterText(find.byType(TextField), _code);
        await _tap(tester, 'Continue');
        expect(tester.takeException(), isNull);
        _expectFull(tester, find.text(InvitationMessages.own));

        final _Repo failing = _Repo()..pendingError = Exception('offline');
        await _pump(tester, me: _bob, repo: failing, width: w, height: 900, textScale: scale);
        expect(tester.takeException(), isNull);
        _expectFull(tester, find.text(FamilyInvitationsPanel.receivedErrorMessage));
        await tester.ensureVisible(find.widgetWithText(TextButton, 'Try again'));
        await tester.pumpAndSettle();
        expect(find.widgetWithText(TextButton, 'Try again').hitTestable(), findsOneWidget);
      });
    }
  });

  group('Responsive and large text', () {
    const String longName = 'Anantharaman Venkatasubramanian-Krishnamoorthy';
    const String longEmail = 'anantharaman.venkatasubramanian.krishnamoorthy@example.com';

    for (final (double w, double scale) in <(double, double)>[
      (320, 1.0), (320, 1.6), (320, 2.0), (390, 1.6), (480, 1.0), (1280, 1.0), (1920, 1.0),
    ]) {
      testWidgets('${w.toInt()}px ${scale}x: create, join and review lay out; long identity wraps',
          (tester) async {
        final _Repo repo = _Repo()
          ..put(_rel(guardianName: longName, guardianEmail: longEmail))
          ..put(_rel(id: 'mine', protectedPersonUid: ''));

        await _pump(tester, me: _alice, at: '/family/invite', repo: repo,
            width: w, height: 900, textScale: scale);
        expect(tester.takeException(), isNull);
        await _tap(tester, 'Other');
        expect(tester.takeException(), isNull);
        // The code is selectable text with no line limit.
        expect(tester.widget<SelectableText>(find.byType(SelectableText)).maxLines, isNull);

        await _pump(tester, me: _bob, at: '/family/join', repo: repo, width: w, height: 900, textScale: scale);
        expect(tester.takeException(), isNull);

        await _pump(tester, me: _bob, at: '/family/invitation/rel-1', repo: repo,
            width: w, height: 900, textScale: scale);
        expect(tester.takeException(), isNull);
        _expectFull(tester, find.text(longName));
        _expectFull(tester, find.text(breakableEmail(longEmail)));
        await tester.ensureVisible(find.text('Decline'));
        await tester.pumpAndSettle();
        expect(find.text('Decline').hitTestable(), findsOneWidget);

        await _pump(tester, me: _alice, repo: repo, width: w, height: 900, textScale: scale);
        expect(tester.takeException(), isNull);
      });
    }
  });
}
