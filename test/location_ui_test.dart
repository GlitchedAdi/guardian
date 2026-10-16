// Phase 13: location sharing in the UI. The protected person's consent and
// the device's permission are shown separately and honestly; sharing runs
// only while Guardian is in the foreground; the guardian shares deliberately,
// once; every location carries its age and an outdated one says so. Nothing
// here reads a users/{uid} profile.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/services/firestore_user_service.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/pages/location_page.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/presentation/family_locations_list.dart';
import 'package:guardian/features/location/presentation/guardian_location_section.dart';
import 'package:guardian/features/location/presentation/location_text.dart';
import 'package:guardian/features/location/presentation/protected_location_control.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';

import 'support/location_fakes.dart';

final AppUser _me = AppUser(
  uid: 'me', name: 'Riya', email: 'riya@example.com', role: AuthRole.user,
  createdAt: DateTime(2026, 1, 1), isOnline: true,
);

/// Records any profile read; location must never cause one.
class _Users implements FirestoreUserService {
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

/// The protected person's side: their accepted relationship with a guardian.
GuardianRelationship _myGuardian() => GuardianRelationship(
      id: 'r1', guardianUid: 'g1', protectedPersonUid: 'me',
      status: RelationshipStatus.accepted, role: RelationshipRole.child, initiatedBy: 'g1',
      createdAt: DateTime(2026, 3, 1), acceptedAt: DateTime(2026, 3, 2),
      updatedAt: DateTime(2026, 4, 9), guardianDisplayName: 'Arjun',
    );

/// The guardian's side: people they protect.
GuardianRelationship _protected(String id, String name) => GuardianRelationship(
      id: id, guardianUid: 'me', protectedPersonUid: 'p_$id',
      status: RelationshipStatus.accepted, role: RelationshipRole.child, initiatedBy: 'me',
      createdAt: DateTime(2026, 3, 1), acceptedAt: DateTime(2026, 3, 2),
      updatedAt: DateTime(2026, 4, 9), protectedPersonDisplayName: name,
    );

SharedLocation _at(Duration ago, {double? accuracy = 15}) => SharedLocation(
      latitude: 12.9716, longitude: 77.5946, accuracyMeters: accuracy,
      recordedAt: DateTime.now().subtract(ago),
    );

DeviceLocation _deviceFix() => DeviceLocation(
      latitude: 12.9716, longitude: 77.5946, accuracyMeters: 15, recordedAt: DateTime.now(),
    );

Widget _app(
  Widget home, {
  required FakeLocationRepository repo,
  required FakeDeviceLocationSource source,
  _Users? users,
  GuardianRelationship? myGuardian,
  List<GuardianRelationship> protectedPeople = const <GuardianRelationship>[],
  double textScale = 1.0,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      ...locationOverrides(repository: repo, source: source),
      firestoreUserServiceProvider.overrideWithValue(users ?? _Users()),
      currentAppUserProvider.overrideWith((ref) async => _me),
      myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(myGuardian)),
      guardianRelationshipsProvider.overrideWith((ref) => Stream.value(protectedPeople)),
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
}

void _size(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

Finder get _switch => find.byType(Switch);

Future<void> _toggle(WidgetTester tester) async {
  await tester.ensureVisible(_switch);
  await tester.tap(_switch);
  await tester.pump();
  await tester.pump();
}

const String _off = 'Off. Your guardian can\'t see your location.';

void main() {
  group('Protected person: consent, permission and honest status', () {
    late FakeLocationRepository repo;
    late FakeDeviceLocationSource source;
    setUp(() {
      repo = FakeLocationRepository();
      source = FakeDeviceLocationSource(fix: _deviceFix());
    });

    Widget screen({double textScale = 1.0, _Users? users}) => _app(
          const ProtectedHomeScreen(),
          repo: repo, source: source, users: users, myGuardian: _myGuardian(), textScale: textScale,
        );

    testWidgets('off by default: explained, nothing requested or sent', (tester) async {
      _size(tester, 390, 1400);
      source.access = LocationAccess.denied;
      final _Users users = _Users();
      await tester.pumpWidget(screen(users: users));
      await tester.pumpAndSettle();

      expect(find.text('Location sharing'), findsOneWidget);
      expect(find.text(ProtectedLocationControl.explanation), findsOneWidget);
      expect(tester.widget<Switch>(_switch).value, isFalse);
      expect(find.text(_off), findsOneWidget);
      expect(source.requests, 0, reason: 'no permission prompt before they choose');
      expect(source.fixes, 0);
      expect(repo.calls, isEmpty);
      expect(users.requested, isEmpty);
    });

    testWidgets('turning on: permission, consent, then a real first send', (tester) async {
      _size(tester, 390, 1400);
      source.access = LocationAccess.denied;
      source.afterRequest = LocationAccess.granted;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      await _toggle(tester);
      await tester.pumpAndSettle();

      expect(source.requests, 1);
      expect(repo.calls, <String>['enable:r1', 'record:r1']);
      expect(tester.widget<Switch>(_switch).value, isTrue);
      expect(find.text('On. Last sent just now.'), findsOneWidget);
      // "What your guardian can see" follows the real state.
      expect(find.text('Shared'), findsOneWidget);
    });

    testWidgets('permission refused: consent is not stored; the reason is shown', (tester) async {
      _size(tester, 390, 1400);
      source.access = LocationAccess.denied;
      source.afterRequest = LocationAccess.denied;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      await _toggle(tester);
      await tester.pumpAndSettle();

      expect(repo.calls, isEmpty);
      expect(tester.widget<Switch>(_switch).value, isFalse);
      expect(find.textContaining(LocationText.failure(LocationFailure.permissionDenied)), findsOneWidget);
    });

    testWidgets('permanently refused: a way to settings, and nothing stored', (tester) async {
      _size(tester, 390, 1400);
      source.access = LocationAccess.deniedForever;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      await _toggle(tester);
      await tester.pumpAndSettle();
      expect(repo.calls, isEmpty);
      expect(find.textContaining(LocationText.failure(LocationFailure.permissionDeniedForever)),
          findsOneWidget);

      await tester.ensureVisible(find.text('Open app settings'));
      await tester.tap(find.text('Open app settings'));
      await tester.pump();
      expect(source.appSettingsOpened, 1);
    });

    testWidgets('on, but OS permission withdrawn: said plainly, nothing is sent', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026), latest: _at(const Duration(minutes: 50)));
      source.access = LocationAccess.denied;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      expect(tester.widget<Switch>(_switch).value, isTrue);
      expect(find.text('On, but location access is required for Guardian to receive your location.'),
          findsOneWidget);
      expect(find.text('Open app settings'), findsOneWidget);
      expect(source.requests, 0, reason: 'background attempts never prompt');
      expect(repo.recorded, isEmpty);
    });

    testWidgets('on, services off: said plainly, with location settings', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      source.access = LocationAccess.servicesDisabled;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      expect(find.textContaining('On, but location services are turned off'), findsOneWidget);
      await tester.ensureVisible(find.text('Open location settings'));
      await tester.tap(find.text('Open location settings'));
      await tester.pump();
      expect(source.locationSettingsOpened, 1);
    });

    testWidgets('on, no location yet: waiting, and why the attempt failed', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      source.fixFailure = LocationFailure.timeout;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      expect(
        find.text('On. Waiting for the first location update.\n'
            '${LocationText.failure(LocationFailure.timeout)} Guardian will try again.'),
        findsOneWidget,
      );
      expect(find.textContaining('Last sent'), findsNothing);
    });

    testWidgets('on, outdated: the age is stated, never "live"', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] =
          ProtectedPersonLocationShare(enabledAt: DateTime(2026), latest: _at(const Duration(minutes: 42)));
      source.fixFailure = LocationFailure.unavailable;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      expect(find.textContaining('On. Last location update was 42 minutes ago.'), findsOneWidget);
      expect(find.textContaining('live', findRichText: true), findsNothing);
    });

    testWidgets('turning off: stops sending and removes the stored location', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(repo.recorded, hasLength(1));

      await _toggle(tester);
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'disable:r1');
      expect(repo.shares['r1'], isNull);
      expect(find.text(_off), findsOneWidget);

      // A full interval later, nothing more is sent.
      await tester.pump(LocationSharingPolicy.interval * 2);
      expect(repo.recorded, hasLength(1));
      expect(source.fixes, 1);
    });

    testWidgets('a failed turn-off says so and keeps the switch honest', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      repo.failWith = LocationFailure.network;
      await _toggle(tester);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(_switch).value, isTrue, reason: 'still stored, so still on');
      expect(find.textContaining(LocationText.failure(LocationFailure.network)), findsOneWidget);
    });

    testWidgets('a write still in flight is not shown as sent; the confirmed time stays', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] =
          ProtectedPersonLocationShare(enabledAt: DateTime(2026), latest: _at(const Duration(minutes: 20)));
      repo.gate = Completer<void>();
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      expect(repo.calls, <String>['record:r1'], reason: 'the write was attempted');
      expect(find.text('On. Last sent 20 minutes ago.'), findsOneWidget);
      expect(find.textContaining('just now'), findsNothing);

      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('On. Last sent just now.'), findsOneWidget);
    });

    testWidgets('a refused write claims no cause and keeps the confirmed time', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] =
          ProtectedPersonLocationShare(enabledAt: DateTime(2026), latest: _at(const Duration(minutes: 20)));
      repo.failWith = LocationFailure.refused;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      expect(
        find.text('On. Last sent 20 minutes ago.\n'
            '${LocationText.failure(LocationFailure.refused)} Guardian will try again.'),
        findsOneWidget,
      );
      expect(tester.widget<Switch>(_switch).value, isTrue, reason: 'their choice is unchanged');
      for (final String claim in <String>['no longer', 'ended', 'turned off', 'expired']) {
        expect(find.textContaining(claim), findsNothing, reason: claim);
      }
    });

    testWidgets('a timed-out write that is confirmed later stops being reported as failed', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      repo.failWith = LocationFailure.network;
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(
        find.text('On. Waiting for the first location update.\n'
            '${LocationText.failure(LocationFailure.network)} Guardian will try again.'),
        findsOneWidget,
      );

      // The queued write reaches the server after all.
      repo.push(() => repo.shares['r1'] = ProtectedPersonLocationShare(
            enabledAt: DateTime(2026),
            latest: FakeLocationRepository.shared(source.fix!),
          ));
      await tester.pumpAndSettle();
      expect(find.text('On. Last sent just now.'), findsOneWidget);
      expect(find.textContaining(LocationText.failure(LocationFailure.network)), findsNothing);
    });

    testWidgets('sends about every 15 minutes only while Guardian is in the foreground',
        (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(source.fixes, 1, reason: 'one attempt right away');

      await tester.pump(LocationSharingPolicy.interval);
      expect(source.fixes, 2);

      // Leaves the foreground: nothing more is attempted.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      await tester.pump(LocationSharingPolicy.interval * 4);
      expect(source.fixes, 2);

      // Back: one attempt right away, then the interval again.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(source.fixes, 3);
      await tester.pump(LocationSharingPolicy.interval);
      expect(source.fixes, 4);
    });

    testWidgets("the guardian's shared location appears with its age", (tester) async {
      _size(tester, 390, 1400);
      repo.guardianLocations['r1'] = _at(const Duration(minutes: 5));
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(
        find.text('Shared their location 5 minutes ago: ${LocationText.place(_at(Duration.zero))}'),
        findsOneWidget,
      );
    });

    testWidgets('keyboard: Tab reaches the switch; Space toggles it; it is announced as a switch',
        (tester) async {
      _size(tester, 390, 1400);
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      final FocusNode? reached = await _tabTo(tester, find.byType(SwitchListTile));
      expect(reached, isNotNull, reason: 'switch reachable by keyboard');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(repo.calls.first, 'enable:r1');

      final SemanticsData data = tester.getSemantics(find.byType(SwitchListTile)).getSemanticsData();
      expect(data.label, contains('Location sharing'));
      expect(data.flagsCollection.isToggled, Tristate.isTrue);
      handle.dispose();
    });

    testWidgets('the status is a live region, in words', (tester) async {
      _size(tester, 390, 1400);
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      final SemanticsData data = tester.getSemantics(find.text(_off)).getSemanticsData();
      expect(data.flagsCollection.isLiveRegion, isTrue);
      handle.dispose();
    });
  });

  group('Guardian Home: each person, then "Your location"', () {
    late FakeLocationRepository repo;
    late FakeDeviceLocationSource source;
    setUp(() {
      repo = FakeLocationRepository();
      source = FakeDeviceLocationSource(fix: _deviceFix());
    });

    Widget home({List<GuardianRelationship>? people, double textScale = 1.0, _Users? users}) => _app(
          const DashboardScreen(),
          repo: repo, source: source, users: users, textScale: textScale,
          protectedPeople: people ?? <GuardianRelationship>[_protected('r1', 'Meera')],
        );

    testWidgets('sharing off / waiting are stated, not guessed', (tester) async {
      _size(tester, 390, 1600);
      repo.shares['r2'] = const ProtectedPersonLocationShare();
      await tester.pumpWidget(home(people: <GuardianRelationship>[
        _protected('r1', 'Meera'),
        _protected('r2', 'Kabir'),
      ]));
      await tester.pumpAndSettle();
      expect(find.text(ProtectedPersonCard.sharingOffMessage), findsOneWidget);
      expect(find.text(ProtectedPersonCard.waitingForLocationMessage), findsOneWidget);
    });

    testWidgets('a recent location: "Last update", its age and place', (tester) async {
      _size(tester, 390, 1600);
      final SharedLocation l = _at(const Duration(minutes: 5));
      repo.shares['r1'] = ProtectedPersonLocationShare(latest: l);
      final _Users users = _Users();
      await tester.pumpWidget(home(users: users));
      await tester.pumpAndSettle();
      expect(find.text('Last update'), findsOneWidget);
      expect(find.text('5 min ago'), findsOneWidget);
      expect(find.text(LocationText.place(l)), findsOneWidget);
      expect(find.text('Last seen'), findsNothing);
      expect(users.requested, isEmpty, reason: 'no profile is read for location');
    });

    testWidgets('an outdated location reads "Last seen" (text, not colour alone)', (tester) async {
      _size(tester, 390, 1600);
      repo.shares['r1'] = ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 42)));
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(find.text('Last seen'), findsOneWidget);
      expect(find.text('42 min ago'), findsOneWidget);
    });

    testWidgets('"Your location" is hidden with no one to share with', (tester) async {
      _size(tester, 390, 1600);
      await tester.pumpWidget(home(people: const <GuardianRelationship>[]));
      await tester.pumpAndSettle();
      expect(find.byType(GuardianLocationSection), findsOneWidget);
      expect(find.text('Share my location'), findsNothing);
      expect(find.text('Your location'), findsNothing);
    });

    testWidgets('Share my location: once, with every accepted relationship, then honest',
        (tester) async {
      _size(tester, 390, 1600);
      await tester.pumpWidget(home(people: <GuardianRelationship>[
        _protected('r1', 'Meera'),
        _protected('r2', 'Kabir'),
      ]));
      await tester.pumpAndSettle();
      expect(find.text(GuardianLocationSection.explanation), findsOneWidget);
      expect(find.text('You haven\'t shared your location.'), findsOneWidget);
      expect(source.fixes, 0, reason: 'nothing happens until they ask');

      await tester.ensureVisible(find.text('Share my location'));
      await tester.tap(find.text('Share my location'));
      await tester.pumpAndSettle();

      expect(repo.guardianShares, hasLength(1));
      expect(repo.guardianShares.single.$1, <String>['r1', 'r2']);
      expect(find.text('Location shared with 2 family members. It won\'t update unless you share again.'),
          findsOneWidget);
      expect(find.text('Last shared just now.'), findsOneWidget);

      // No repetition: time passing shares nothing more.
      await tester.pump(LocationSharingPolicy.interval * 4);
      expect(repo.guardianShares, hasLength(1));
      expect(source.fixes, 1);
    });

    testWidgets('asks for permission when it can, then shares', (tester) async {
      _size(tester, 390, 1600);
      source.access = LocationAccess.denied;
      source.afterRequest = LocationAccess.granted;
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Share my location'));
      await tester.tap(find.text('Share my location'));
      await tester.pumpAndSettle();
      expect(source.requests, 1);
      expect(find.textContaining('Location shared with 1 family member.'), findsOneWidget);
    });

    testWidgets('permanently refused: no share, the reason, and settings', (tester) async {
      _size(tester, 390, 1600);
      source.access = LocationAccess.deniedForever;
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Share my location'));
      await tester.tap(find.text('Share my location'));
      await tester.pumpAndSettle();

      expect(repo.guardianShares, isEmpty);
      expect(find.text(LocationText.failure(LocationFailure.permissionDeniedForever)), findsOneWidget);
      expect(find.textContaining('Location shared'), findsNothing);
      await tester.ensureVisible(find.text('Open app settings'));
      await tester.tap(find.text('Open app settings'));
      await tester.pump();
      expect(source.appSettingsOpened, 1);
    });

    testWidgets('a failed write is reported, never as shared', (tester) async {
      _size(tester, 390, 1600);
      repo.failWith = LocationFailure.network;
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Share my location'));
      await tester.tap(find.text('Share my location'));
      await tester.pumpAndSettle();
      expect(find.text(LocationText.failure(LocationFailure.network)), findsOneWidget);
      expect(find.textContaining('Location shared'), findsNothing);
      expect(find.text('You haven\'t shared your location.'), findsOneWidget);
    });

    testWidgets('"Last shared" and the notice appear only once the server confirms', (tester) async {
      _size(tester, 390, 1600);
      repo.gate = Completer<void>();
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Share my location'));
      await tester.tap(find.text('Share my location'));
      await tester.pump();
      await tester.pump();

      expect(repo.calls, <String>['share:r1'], reason: 'the write is in flight');
      expect(find.text('You haven\'t shared your location.'), findsOneWidget);
      expect(find.textContaining('Last shared'), findsNothing);
      expect(find.textContaining('Location shared'), findsNothing);

      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('Last shared just now.'), findsOneWidget);
      expect(find.textContaining('Location shared with 1 family member'), findsOneWidget);
    });

    testWidgets('a refused share claims no cause and is never shown as shared', (tester) async {
      _size(tester, 390, 1600);
      repo.failWith = LocationFailure.refused;
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Share my location'));
      await tester.tap(find.text('Share my location'));
      await tester.pumpAndSettle();
      expect(find.text(LocationText.failure(LocationFailure.refused)), findsOneWidget);
      expect(find.textContaining('Location shared'), findsNothing);
      expect(find.text('You haven\'t shared your location.'), findsOneWidget);
      expect(find.textContaining('no longer'), findsNothing);
    });

    testWidgets('keyboard: Tab reaches "Share my location"; Enter shares', (tester) async {
      _size(tester, 390, 1600);
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();

      final FocusNode? reached = await _tabTo(tester, find.widgetWithText(OutlinedButton, 'Share my location'));
      expect(reached, isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repo.guardianShares, hasLength(1));
      expect(
        tester
            .getSemantics(find.widgetWithText(OutlinedButton, 'Share my location'))
            .getSemanticsData()
            .flagsCollection
            .isButton,
        isTrue,
      );
      handle.dispose();
    });
  });

  group('Location destination: latest shared locations, never "real-time"', () {
    testWidgets('each person: off, waiting, recent, outdated', (tester) async {
      _size(tester, 390, 1400);
      final SharedLocation recent = _at(const Duration(minutes: 5));
      final FakeLocationRepository repo = FakeLocationRepository(shares: <String, ProtectedPersonLocationShare?>{
        'r2': const ProtectedPersonLocationShare(),
        'r3': ProtectedPersonLocationShare(latest: recent),
        'r4': ProtectedPersonLocationShare(latest: _at(const Duration(hours: 2))),
      });
      await tester.pumpWidget(_app(
        const LocationPage(),
        repo: repo,
        source: FakeDeviceLocationSource(),
        protectedPeople: <GuardianRelationship>[
          _protected('r1', 'Meera'),
          _protected('r2', 'Kabir'),
          _protected('r3', 'Asha'),
          _protected('r4', 'Dev'),
        ],
      ));
      await tester.pumpAndSettle();

      expect(find.text('Meera\nLocation sharing is off.'), findsOneWidget);
      expect(find.text('Kabir\nLocation sharing is on. Waiting for the first location.'), findsOneWidget);
      expect(find.text('Asha\nLast location 5 minutes ago.\n${LocationText.place(recent)}'), findsOneWidget);
      expect(find.textContaining('Dev\nOutdated: last location 2 hours ago.'), findsOneWidget);
      for (final String claim in <String>['Real-time', 'real-time', 'Live', 'live']) {
        expect(find.textContaining(claim), findsNothing, reason: claim);
      }
      expect(find.text(FamilyLocationsList.intro), findsOneWidget);
    });

    testWidgets('nobody connected: an honest empty state', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_app(
        const LocationPage(),
        repo: FakeLocationRepository(),
        source: FakeDeviceLocationSource(),
      ));
      await tester.pumpAndSettle();
      expect(find.text('No shared locations'), findsOneWidget);
    });
  });

  group('Responsive and large text: no overflow, nothing cut', () {
    const List<(double, double, double)> sizes = <(double, double, double)>[
      (320, 640, 1.0), (320, 640, 1.6), (320, 640, 2.0), (390, 844, 1.6),
      (480, 900, 1.0), (1280, 800, 1.0), (1920, 1080, 1.0),
    ];

    for (final (double w, double h, double scale) in sizes) {
      testWidgets('${w.toInt()}px ${scale}x: Protected Person with sharing on and a failure', (tester) async {
        _size(tester, w, h);
        final FakeLocationRepository repo = FakeLocationRepository(shares: <String, ProtectedPersonLocationShare?>{
          'r1': ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 42))),
        }, guardianLocations: <String, SharedLocation?>{'r1': _at(const Duration(minutes: 3))});
        await tester.pumpWidget(_app(
          const ProtectedHomeScreen(),
          repo: repo,
          source: FakeDeviceLocationSource(fixFailure: LocationFailure.network),
          myGuardian: _myGuardian(),
          textScale: scale,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_switch, findsOneWidget);
      });

      testWidgets('${w.toInt()}px ${scale}x: Home with a location and "Your location" error', (tester) async {
        _size(tester, w, h);
        final FakeLocationRepository repo = FakeLocationRepository(shares: <String, ProtectedPersonLocationShare?>{
          'r1': ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 42))),
        })..failWith = LocationFailure.refused;
        await tester.pumpWidget(_app(
          const DashboardScreen(),
          repo: repo,
          source: FakeDeviceLocationSource(),
          protectedPeople: <GuardianRelationship>[_protected('r1', 'Meera Raghunathan-Krishnamurthy')],
          textScale: scale,
        ));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Share my location'));
        await tester.tap(find.text('Share my location'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text(LocationText.failure(LocationFailure.refused)), findsOneWidget);
      });

      testWidgets('${w.toInt()}px ${scale}x: Location destination', (tester) async {
        _size(tester, w, h);
        await tester.pumpWidget(_app(
          const LocationPage(),
          repo: FakeLocationRepository(shares: <String, ProtectedPersonLocationShare?>{
            'r1': ProtectedPersonLocationShare(latest: _at(const Duration(hours: 3))),
          }),
          source: FakeDeviceLocationSource(),
          protectedPeople: <GuardianRelationship>[_protected('r1', 'Meera Raghunathan-Krishnamurthy')],
          textScale: scale,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  });
}

/// Tabs until [target] (or a descendant) holds focus; null if it never does.
Future<FocusNode?> _tabTo(WidgetTester tester, Finder target) async {
  for (int i = 0; i < 60; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final FocusNode? focused = FocusManager.instance.primaryFocus;
    final BuildContext? ctx = focused?.context;
    if (ctx == null) continue;
    final Element targetElement = tester.element(target);
    bool inside = false;
    (ctx as Element).visitAncestorElements((Element e) {
      if (e == targetElement) inside = true;
      return !inside;
    });
    if (inside || ctx == targetElement) return focused;
  }
  return null;
}
