// Phase 13: location sharing in the UI. The protected person's consent and
// the device's permission are shown separately and honestly; sharing runs
// only while Guardian is in the foreground; pausing keeps the last location and
// says so; a guardian's own location is never dated or called paused. Nothing
// here reads a users/{uid} profile.
import 'dart:async';
import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:go_router/go_router.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/services/firestore_user_service.dart';
import 'package:guardian/features/dashboard/presentation/pages/location_page.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/family_shell.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/presentation/family_locations_list.dart';
import 'package:guardian/features/location/presentation/guardian_location_section.dart';
import 'package:guardian/features/location/presentation/location_text.dart';
import 'package:guardian/features/location/presentation/person_map_preview.dart';
import 'package:guardian/features/location/presentation/protected_location_control.dart';

import 'support/family_app.dart' show connection;
import 'support/family_fakes.dart';
import 'support/location_fakes.dart';
import 'support/map_fakes.dart';
import 'support/protected_app.dart';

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
  FakeGuardianSharingStore? store,
}) {
  return ProviderScope(
    key: UniqueKey(),
    overrides: [
      ...locationOverrides(
        repository: repo,
        source: source,
        store: store,
        family: familyOverrides(guardians: <GuardianRelationship>[?myGuardian]),
      ),
      firestoreUserServiceProvider.overrideWithValue(users ?? _Users()),
      currentAppUserProvider.overrideWith((ref) async => _me),
      myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(myGuardian)),
      guardianRelationshipsProvider.overrideWith((ref) => Stream.value(protectedPeople)),
      FakeTiles().override,
    ],
    child: MaterialApp.router(
      theme: AppTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      routerConfig: GoRouter(routes: <RouteBase>[
        ShellRoute(
          builder: (_, _, Widget child) => FamilyShell(child: child),
          routes: <RouteBase>[GoRoute(path: '/', builder: (_, _) => home)],
        ),
      ]),
    ),
  );
}

/// The controls on their own, wherever a screen places them.
Widget _host(List<Widget> children) => Scaffold(
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children),
      ),
    );

const List<Widget> _sharing = <Widget>[ProtectedLocationControl(relationshipId: 'r1', who: 'Your guardian')];

void _size(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The location switch (battery sharing has its own).
Finder get _switch => find.descendant(of: find.byType(ProtectedLocationControl), matching: find.byType(Switch));
Finder get _switchTile =>
    find.ancestor(of: find.text('Location sharing'), matching: find.byType(SwitchListTile));

Future<void> _toggle(WidgetTester tester) async {
  await tester.ensureVisible(_switch);
  await tester.tap(_switch);
  await tester.pump();
  await tester.pump();
}

Finder get _shareTile => find.widgetWithText(SwitchListTile, 'Share my location');

Future<void> _tapShare(WidgetTester tester) async {
  final Finder toggle = find.descendant(of: _shareTile, matching: find.byType(Switch));
  await tester.ensureVisible(toggle);
  await tester.tap(toggle);
  await tester.pumpAndSettle();
}

const String _paused = 'Paused. Your guardian can still see your last location and when you paused.';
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
          _host(_sharing),
          repo: repo, source: source, users: users, myGuardian: _myGuardian(), textScale: textScale,
        );

    testWidgets('off by default: explained, nothing requested or sent', (tester) async {
      _size(tester, 390, 1400);
      source.access = LocationAccess.denied;
      final _Users users = _Users();
      await tester.pumpWidget(screen(users: users));
      await tester.pumpAndSettle();

      expect(find.text('Location sharing'), findsOneWidget);
      expect(find.text(ProtectedLocationControl.explanation('Your guardian')), findsOneWidget);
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
      expect(find.text(ProtectedLocationControl.explanation('Your guardian')), findsNothing);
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

      expect(find.text('On. Waiting for the first location update.'), findsOneWidget);
      expect(find.text('${LocationText.failure(LocationFailure.timeout)} Guardian will try again.'), findsOneWidget);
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

    testWidgets('turning off pauses: nothing more is sent, the location stays, and that is said', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      expect(repo.recorded, hasLength(1));

      await _toggle(tester);
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'pause:r1');
      expect(repo.shares['r1']!.latest!.recordedAt, source.fix!.recordedAt);
      expect(tester.widget<Switch>(_switch).value, isFalse);
      expect(find.text(_paused), findsOneWidget);
      expect(find.text(ProtectedLocationControl.explanation('Your guardian')), findsOneWidget);

      // A full interval later, and after coming back, nothing more is sent.
      await tester.pump(LocationSharingPolicy.interval * 2);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(repo.recorded, hasLength(1));
      expect(source.fixes, 1);

      // Turning it on again ends the pause and sends.
      await _toggle(tester);
      await tester.pumpAndSettle();
      expect(repo.calls.sublist(2), <String>['resume:r1', 'record:r1']);
      expect(find.text('On. Last sent just now.'), findsOneWidget);
      expect(find.text('Remove my last location'), findsNothing);
    });

    testWidgets('paused before a restart: nothing is sent, confirmed or not', (tester) async {
      _size(tester, 390, 1400);
      final ProtectedPersonLocationShare shared =
          ProtectedPersonLocationShare(enabledAt: DateTime(2026), latest: _at(const Duration(minutes: 5)));
      for (final DateTime? at in <DateTime?>[null, DateTime.now()]) {
        repo.shares['r1'] = FakeLocationRepository.pausedShare(shared, at: at);
        await tester.pumpWidget(screen());
        await tester.pumpAndSettle();
        await tester.pump(LocationSharingPolicy.interval * 2);
        expect(tester.widget<Switch>(_switch).value, isFalse);
        expect(find.text(_paused), at == null ? findsNothing : findsOneWidget);
        expect(find.textContaining('Pausing. Nothing more is sent'), at == null ? findsOneWidget : findsNothing);
      }
      expect(source.fixes, 0);
      expect(repo.calls, isEmpty);
    });

    testWidgets('"Remove my last location" deletes it', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = FakeLocationRepository.pausedShare(
          ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 5))), at: DateTime.now());
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();
      final Finder remove = find.widgetWithText(TextButton, 'Remove my last location');
      expect(tester.getSize(remove).height, greaterThanOrEqualTo(48));

      repo.failWith = LocationFailure.refused;
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(find.textContaining('Couldn\'t remove your location.'), findsOneWidget);
      expect(find.textContaining(_paused), findsOneWidget);

      repo.failWith = null;
      await tester.tap(remove);
      await tester.pumpAndSettle();
      expect(repo.calls.last, 'disable:r1');
      expect(repo.shares['r1'], isNull);
      expect(find.text(_off), findsOneWidget);
      expect(remove, findsNothing);
      expect(source.fixes, 0);
    });

    testWidgets('a failed pause says so, keeps the switch honest and offers removal', (tester) async {
      _size(tester, 390, 1400);
      repo.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      repo.failWith = LocationFailure.refused;
      await _toggle(tester);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(_switch).value, isTrue, reason: 'still stored, so still on');
      expect(find.textContaining('Couldn\'t pause'), findsOneWidget);
      expect(find.textContaining('Paused.'), findsNothing);
      expect(find.text('Remove my last location'), findsOneWidget);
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

      expect(find.text('On. Last sent 20 minutes ago.'), findsOneWidget);
      expect(find.text('${LocationText.failure(LocationFailure.refused)} Guardian will try again.'), findsOneWidget);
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
      expect(find.text('On. Waiting for the first location update.'), findsOneWidget);
      expect(find.text('${LocationText.failure(LocationFailure.network)} Guardian will try again.'), findsOneWidget);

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

    testWidgets("the guardian's shared location appears without its age, however old", (tester) async {
      _size(tester, 390, 1400);
      repo.guardianLocations['r1'] = _at(const Duration(hours: 5));
      await tester.pumpWidget(_app(
        _host(const <Widget>[GuardianMapPreview(relationshipId: 'r1', name: 'Arjun')]),
        repo: repo, source: source, myGuardian: _myGuardian(),
      ));
      await tester.pumpAndSettle();
      expect(find.text('A'), findsOneWidget);
      expect(find.bySemanticsLabel('Map. Arjun: ${LocationText.fromGuardian}'), findsOneWidget);
    });

    testWidgets('keyboard: Tab reaches the switch; Space toggles it; it is announced as a switch',
        (tester) async {
      _size(tester, 390, 1400);
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(screen());
      await tester.pumpAndSettle();

      final FocusNode? reached = await _tabTo(tester, _switchTile);
      expect(reached, isNotNull, reason: 'switch reachable by keyboard');
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(repo.calls.first, 'enable:r1');

      final SemanticsData data = tester.getSemantics(_switchTile).getSemanticsData();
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

  group('Guardian: "Your location"', () {
    late FakeGuardianSharingStore store;
    late FakeLocationRepository repo;
    late FakeDeviceLocationSource source;
    setUp(() {
      store = FakeGuardianSharingStore();
      repo = FakeLocationRepository();
      source = FakeDeviceLocationSource(fix: _deviceFix());
    });

    Widget home({List<GuardianRelationship>? people, double textScale = 1.0, _Users? users}) => _app(
          _host(const <Widget>[GuardianLocationSection()]),
          repo: repo, source: source, users: users, textScale: textScale, store: store,
          protectedPeople: people ?? <GuardianRelationship>[_protected('r1', 'Meera')],
        );

    testWidgets('a person\'s location reads no profile', (tester) async {
      _size(tester, 390, 1600);
      repo.shares['r1'] = ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 5)));
      final _Users users = _Users();
      await tester.pumpWidget(_app(
        _host(const <Widget>[PersonMapPreview(relationshipId: 'r1', name: 'Meera')]),
        repo: repo, source: source, users: users,
      ));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Map. Meera: Last location 5 minutes ago.'), findsOneWidget);
      expect(users.requested, isEmpty, reason: 'no profile is read for location');
    });

    testWidgets('"Your location" is hidden with no one to share with', (tester) async {
      _size(tester, 390, 1600);
      await tester.pumpWidget(home(people: const <GuardianRelationship>[]));
      await tester.pumpAndSettle();
      expect(find.byType(GuardianLocationSection), findsOneWidget);
      expect(find.text('Share my location'), findsNothing);
      expect(find.text('Your location'), findsNothing);
    });

    testWidgets('on: sent to everyone at once and then about every 15 minutes; said in full', (tester) async {
      _size(tester, 390, 1600);
      final List<GuardianRelationship> two = <GuardianRelationship>[_protected('r1', 'Meera'), _protected('r2', 'Kabir')];
      await tester.pumpWidget(home(people: two));
      await tester.pumpAndSettle();
      expect(find.text(GuardianLocationSection.explanation('the people you protect')), findsOneWidget);
      expect(find.text(GuardianLocationSection.whatTheySee), findsOneWidget);
      expect(GuardianLocationSection.whatTheySee, contains(LocationText.fromGuardian));
      expect(find.text('Off. Your location can\'t be seen.'), findsOneWidget);
      expect(find.text('Remove my location'), findsNothing);
      expect(source.fixes, 0, reason: 'nothing happens until they ask');

      await _tapShare(tester);
      expect(repo.guardianShares.single.$1, <String>['r1', 'r2']);
      expect(find.text('On. Last sent just now.'), findsOneWidget);
      expect(store.on, <String>{'me'});

      await tester.pump(LocationSharingPolicy.interval);
      expect(repo.guardianShares, hasLength(2));

      // Not in the background.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
      await tester.pump(LocationSharingPolicy.interval * 3);
      expect(repo.guardianShares, hasLength(2));
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(repo.guardianShares, hasLength(3));
    });

    testWidgets('off: the location stays as it was, and nothing stored tells them', (tester) async {
      _size(tester, 390, 1600);
      store.on.add('me');
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(repo.calls, <String>['share:r1'], reason: 'on before the restart, so on now');
      final SharedLocation before = repo.guardianLocations['r1']!;

      await _tapShare(tester);
      expect(store.on, isEmpty);
      await tester.pump(LocationSharingPolicy.interval * 2);
      expect(repo.calls, <String>['share:r1'], reason: 'nothing is written about stopping');
      expect(repo.guardianLocations['r1'], before);
      expect(find.textContaining('Off. Your location from'), findsOneWidget);
    });

    testWidgets('Remove my location: turned off first, then gone', (tester) async {
      _size(tester, 390, 1600);
      store.on.add('me');
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Turn off and remove my location'));
      await tester.pumpAndSettle();
      expect(repo.calls, <String>['share:r1', 'remove:r1']);
      expect(repo.guardianLocations['r1'], isNull);
      expect(store.on, isEmpty);
      expect(find.text('Off. Your location can\'t be seen.'), findsOneWidget);
      await tester.pump(LocationSharingPolicy.interval * 2);
      expect(repo.calls, hasLength(2));
    });

    testWidgets('removing is not called done before the server confirms it', (tester) async {
      _size(tester, 390, 1600);
      repo.guardianLocations['r1'] = _at(const Duration(minutes: 5));
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(find.text('Off. Your location from 5 minutes ago can still be seen.'), findsOneWidget);
      repo.failWith = LocationFailure.network;
      await tester.tap(find.text('Remove my location'));
      await tester.pumpAndSettle();
      // Firestore already shows it as gone on this device.
      repo.push(() => repo.guardianLocations['r1'] = null);
      await tester.pumpAndSettle();
      expect(find.textContaining('Removing. Your last location may still be seen'), findsOneWidget);
      expect(find.textContaining('can\'t be seen'), findsNothing);
      repo.settleLate!();
      await tester.pumpAndSettle();
      expect(find.text('Off. Your location can\'t be seen.'), findsOneWidget);
    });

    testWidgets('asks for permission when it can, then shares', (tester) async {
      _size(tester, 390, 1600);
      source.access = LocationAccess.denied;
      source.afterRequest = LocationAccess.granted;
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      expect(source.requests, 0);
      await _tapShare(tester);
      expect(source.requests, 1);
      expect(repo.guardianShares, hasLength(1));
    });

    testWidgets('permanently refused: still off, the reason, and settings', (tester) async {
      _size(tester, 390, 1600);
      source.access = LocationAccess.deniedForever;
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await _tapShare(tester);

      expect(repo.guardianShares, isEmpty);
      expect(store.on, isEmpty);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(find.text(LocationText.failure(LocationFailure.permissionDeniedForever)), findsOneWidget);
      await tester.ensureVisible(find.text('Open app settings'));
      await tester.tap(find.text('Open app settings'));
      await tester.pump();
      expect(source.appSettingsOpened, 1);
    });

    testWidgets('a failed or refused write is reported without a cause, never as sent', (tester) async {
      _size(tester, 390, 1600);
      for (final LocationFailure failure in <LocationFailure>[LocationFailure.network, LocationFailure.refused]) {
        store.on.clear();
        repo.failWith = failure;
        await tester.pumpWidget(home());
        await tester.pumpAndSettle();
        await _tapShare(tester);
        expect(find.text('${LocationText.failure(failure)} Guardian will try again.'), findsOneWidget);
        expect(find.text('On. Waiting for the first location.'), findsOneWidget);
        expect(find.textContaining('Last sent'), findsNothing);
        expect(find.textContaining('no longer'), findsNothing);
      }
    });

    testWidgets('"Last sent" and the pulse come only once the server confirms', (tester) async {
      _size(tester, 390, 1600);
      repo.gate = Completer<void>();
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await _tapShare(tester);
      Object? pulse() => tester.widget<SuccessPulse>(find.byType(SuccessPulse)).trigger;

      expect(repo.calls, <String>['share:r1'], reason: 'the write is in flight');
      expect(find.text('On. Waiting for the first location.'), findsOneWidget);
      expect(pulse(), isNull);

      repo.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.text('On. Last sent just now.'), findsOneWidget);
      expect(pulse(), isTrue);
    });

    testWidgets('a choice that can\'t be saved isn\'t claimed', (tester) async {
      _size(tester, 390, 1600);
      store.failing = true;
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();
      await _tapShare(tester);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(find.text('Couldn\'t turn this on. Try again.'), findsOneWidget);
      expect(repo.calls, isEmpty);
    });

    testWidgets('keyboard: Tab reaches "Share my location"; Space turns it on', (tester) async {
      _size(tester, 390, 1600);
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(home());
      await tester.pumpAndSettle();

      expect(await _tabTo(tester, _shareTile), isNotNull);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(repo.guardianShares, hasLength(1));
      final SemanticsData data = tester.getSemantics(_shareTile).getSemanticsData();
      expect(data.label, contains('Share my location'));
      expect(data.flagsCollection.isToggled, Tristate.isTrue);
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

      expect(find.text('Location sharing is off.'), findsOneWidget);
      expect(find.text('Location sharing is on. Waiting for the first location.'), findsOneWidget);
      expect(find.text('Last location 5 minutes ago.'), findsOneWidget);
      expect(find.text('Outdated: last location 2 hours ago.'), findsOneWidget);
      expect(find.textContaining('°'), findsNothing, reason: 'places are on the map, not in numbers');
      for (final String claim in <String>['Real-time', 'real-time', 'Live', 'live']) {
        expect(find.textContaining(claim), findsNothing, reason: claim);
      }
      expect(find.text(FamilyLocationsList.intro), findsOneWidget);
    });

    testWidgets('paused: when, and when the location is from; older versions\' data still reads', (tester) async {
      _size(tester, 390, 1400);
      final SharedLocation place = _at(const Duration(minutes: 5));
      final DateTime at = DateTime.now().subtract(const Duration(minutes: 2));
      final FakeLocationRepository repo = FakeLocationRepository(shares: <String, ProtectedPersonLocationShare?>{
        'r1': FakeLocationRepository.pausedShare(ProtectedPersonLocationShare(latest: place), at: at),
        'r2': FakeLocationRepository.pausedShare(null, at: at),
        'r3': ProtectedPersonLocationShare.fromMap(<String, dynamic>{'latitude': 1, 'longitude': 2}),
      });
      await tester.pumpWidget(_app(
        const LocationPage(),
        repo: repo,
        source: FakeDeviceLocationSource(),
        protectedPeople: <GuardianRelationship>[
          _protected('r1', 'Meera'), _protected('r2', 'Kabir'), _protected('r3', 'Asha'),
        ],
      ));
      await tester.pumpAndSettle();
      final DateTime now = DateTime.now();
      final String since = LocationText.pausedAt(at, now);
      expect(find.text('$since. Last location from ${LocationText.clock(place.recordedAt, now)}.'), findsOneWidget);
      expect(find.text('$since. No location was sent before that.'), findsOneWidget);
      expect(find.text('Location sharing is on. Waiting for the first location.'), findsOneWidget);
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

  group('Guardian Home: someone who paused', () {
    for (final int people in <int>[1, 2]) {
      for (final (Size size, double scale) in <(Size, double)>[
        (const Size(390, 1400), 1), (const Size(320, 568), 2),
      ]) {
        testWidgets('$people connected, ${size.width.toInt()}px ${scale}x: when, and from when', (tester) async {
          final ProtectedApp app = ProtectedApp(
            asGuardian: true,
            textScale: scale,
            connections: <GuardianRelationship>[
              connection('r1'), if (people == 2) connection('r2', protectedName: 'Dev'),
            ],
          );
          app.locations.shares['r1'] = FakeLocationRepository.pausedShare(
              ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 5))),
              at: DateTime.now().subtract(const Duration(minutes: 2)));
          await app.pump(tester, size: size);
          final String line = LocationText.lastLocation(app.locations.shares['r1']!.latest!, DateTime.now());
          expect(line, matches(RegExp(r'^Paused at .+\. Last location from .+\.$')));
          expect(find.descendant(of: find.byType(ProtectedPersonCard), matching: find.text(line)), findsOneWidget);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });

  group('Responsive and large text: no overflow, nothing cut', () {
    const List<(double, double, double)> sizes = <(double, double, double)>[
      (320, 640, 1.0), (320, 640, 1.6), (320, 640, 2.0), (390, 844, 1.6),
      (480, 900, 1.0), (1280, 800, 1.0), (1920, 1080, 1.0),
    ];

    for (final (double w, double h, double scale) in sizes) {
      testWidgets('${w.toInt()}px ${scale}x: sharing on and a failure', (tester) async {
        _size(tester, w, h);
        final FakeLocationRepository repo = FakeLocationRepository(shares: <String, ProtectedPersonLocationShare?>{
          'r1': ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 42))),
        }, guardianLocations: <String, SharedLocation?>{'r1': _at(const Duration(minutes: 3))});
        await tester.pumpWidget(_app(
          _host(_sharing),
          repo: repo,
          source: FakeDeviceLocationSource(fixFailure: LocationFailure.network),
          myGuardian: _myGuardian(),
          textScale: scale,
        ));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(_switch, findsOneWidget);
        repo.push(() => repo.shares['r1'] =
            FakeLocationRepository.pausedShare(repo.shares['r1'], at: DateTime.now()));
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('Remove my last location'));
        expect(tester.takeException(), isNull);
      });

      testWidgets('${w.toInt()}px ${scale}x: "Your location" error', (tester) async {
        _size(tester, w, h);
        final FakeLocationRepository repo = FakeLocationRepository(shares: <String, ProtectedPersonLocationShare?>{
          'r1': ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 42))),
        })..failWith = LocationFailure.refused;
        await tester.pumpWidget(_app(
          _host(const <Widget>[GuardianLocationSection()]),
          repo: repo,
          source: FakeDeviceLocationSource(),
          protectedPeople: <GuardianRelationship>[_protected('r1', 'Meera Raghunathan-Krishnamurthy')],
          textScale: scale,
        ));
        await tester.pumpAndSettle();
        await _tapShare(tester);
        expect(tester.takeException(), isNull);
        expect(find.textContaining(LocationText.failure(LocationFailure.refused)), findsOneWidget);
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
