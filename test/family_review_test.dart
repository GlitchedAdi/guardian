// Problems found in review, each pinned by the situation that showed it.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/features/alerts/alerts.dart';
import 'package:guardian/features/battery/battery.dart';
import 'package:guardian/features/battery/presentation/battery_control.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/services/confirmed_write.dart';
import 'package:guardian/features/family/services/relationship_service.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
import 'package:guardian/features/family/presentation/connection_screen.dart';
import 'package:guardian/features/location/presentation/protected_location_control.dart';
import 'package:guardian/features/photos/photos.dart';
import 'package:guardian/features/photos/presentation/shared_photo_view.dart';
import 'package:guardian/features/protected/presentation/pages/protected_home_page.dart';
import 'package:guardian/features/sharing/presentation/sharing_screen.dart';

import 'support/family_app.dart';
import 'support/location_fakes.dart';
import 'support/family_fakes.dart';
import 'support/map_fakes.dart';
import 'support/protected_app.dart';

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder _switchIn<T>() => find.descendant(of: find.byType(T), matching: find.byType(Switch));

/// On the protected home itself: the wheel keeps its other pages mounted too.
Finder _home(Finder f) => onPage(ProtectedHomePage, f);

FamilyAlert _alert(String from) => FamilyAlert(
      id: 'a', relationshipId: 'r1', senderUid: from, message: 'I need help',
      createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
    );

SharedLocation _at(Duration ago) =>
    SharedLocation(latitude: 1, longitude: 2, recordedAt: DateTime.now().subtract(ago));

void main() {
  for (final String at in <String>['/conversation/r1', '/family/connection/r1', '/alert']) {
    testWidgets('an incoming alert is seen on $at', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: at);
      await app.pump(tester);
      expect(find.text('I\'ve seen it'), findsNothing);
      app.alerts.push(() => app.alerts.alerts['r1'] = <FamilyAlert>[_alert(guardianUid)]);
      await tester.pumpAndSettle();
      expect(find.text('I\'ve seen it'), findsOneWidget);
      await _tap(tester, find.text('I\'ve seen it'));
      expect(app.alerts.calls, <String>['ack:a']);
    });
  }

  testWidgets('an alert arriving keeps what was being typed', (tester) async {
    final FamilyApp app = FamilyApp(at: '/conversation/r1');
    await app.pump(tester);
    await tester.enterText(find.byType(TextField), 'half a thought');
    app.alerts.push(() => app.alerts.alerts['r1'] = <FamilyAlert>[_alert(protectedUid)]);
    await tester.pumpAndSettle();
    expect(find.text('half a thought'), findsOneWidget);
  });

  testWidgets('ages keep counting on a screen nobody touches', (tester) async {
    final FamilyApp app = FamilyApp(extra: [FakeTiles().override]);
    app.locations.shares['r1'] = ProtectedPersonLocationShare(latest: _at(const Duration(minutes: 5)));
    await app.pump(tester);
    final Finder age = 
        find.descendant(of: find.byType(ProtectedPersonCard), matching: find.text('Last location 5 minutes ago.'));
    final Widget before = tester.widget(age);
    await tester.pump(const Duration(minutes: 1, seconds: 1));
    await tester.pump();
    expect(tester.widget(age), isNot(same(before)), reason: 'worked out again from the clock');
  });

  group('Several guardians', () {
    final List<GuardianRelationship> two = <GuardianRelationship>[
      connection('r1'), connection('r2', guardianName: 'Dev'),
    ];

    test('the first one stays first, whatever the ids', () {
      GuardianRelationship r(String id, int day) => GuardianRelationship(
            id: id, guardianUid: 'g', protectedPersonUid: 'p', status: RelationshipStatus.accepted,
            role: RelationshipRole.other, initiatedBy: 'g', createdAt: DateTime(2026),
            acceptedAt: DateTime(2026, 1, day), updatedAt: DateTime(2026),
          );
      final List<GuardianRelationship> list = <GuardianRelationship>[r('a', 9), r('z', 2), r('m', 5)]
        ..sort(RelationshipService.firstAcceptedFirst);
      expect(list.map((GuardianRelationship r) => r.id), <String>['z', 'm', 'a']);
    });

    testWidgets('sharing with the second is seen, and turned off from their connection', (tester) async {
      final ProtectedApp app = ProtectedApp(asGuardian: false, connections: two)
        ..batterySource.reading = BatteryReading(level: 50, charging: false, recordedAt: DateTime.now());
      app.battery.shares['r2'] = const BatteryShare();
      app.locations.shares['r2'] = const ProtectedPersonLocationShare();
      await app.pump(tester);
      expect(app.battery.calls, <String>['record:r2:50'], reason: 'sent to the one who may see it');
      expect(app.locations.calls, <String>['record:r2']);

      app.router.pushNamed('connection', pathParameters: <String, String>{'id': 'r2'});
      await tester.pumpAndSettle();
      expect(onPage(ConnectionScreen, find.text('Sharing location and battery')), findsOneWidget);
      expect(find.byType(Switch), findsNothing, reason: 'the switches are in one place');
      await _tap(tester, find.text('What you share with Dev'));
      expect(find.byType(SharingScreen), findsOneWidget);
      if (_switchIn<BatteryControl>().evaluate().isEmpty) {
        await _tap(tester, onPage(SharingScreen, find.text('Dev')));
      }
      await _tap(tester, _switchIn<BatteryControl>());
      await _tap(tester, _switchIn<ProtectedLocationControl>());
      expect(app.battery.calls.last, 'disable:r2');
      expect(app.locations.calls.last, 'pause:r2');
      expect(app.battery.shares['r1'], isNull);
    });

    testWidgets('a photo request from the second is shown, by name', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, connections: two);
      app.photos.requests['r2'] = const PhotoRequest(status: PhotoRequestStatus.pending);
      await app.pump(tester);
      expect(_home(find.text('Dev asked for a photo.')), findsOneWidget);
      await _tap(tester, _home(find.text('Not now')));
      expect(app.photos.calls, <String>['decline:r2']);
    });
  });

  group('Guardian and protected at once', () {
    testWidgets('each home leads to the other, and sharing goes on in both', (tester) async {
      final FamilyApp app = FamilyApp(
        asGuardian: false, alsoProtects: connection('r9', protectedName: 'Kabir'),
      )..batterySource.reading = BatteryReading(level: 50, charging: false, recordedAt: DateTime.now());
      app.battery.shares['r1'] = const BatteryShare();
      await app.pump(tester);
      expect(_home(find.text('You protect Kabir')), findsOneWidget);
      await _tap(tester, find.text('Go to Guardian home'));
      expect(find.byType(DashboardScreen), findsOneWidget);
      final int before = app.battery.calls.length;
      await tester.pump(LocationSharingPolicy.interval);
      expect(app.battery.calls.length, before + 1);
      await _tap(tester, find.text('Go to your guardian'));
      expect(_home(find.text('Protected by')), findsOneWidget);
    });

    testWidgets('nobody else sees those links', (tester) async {
      await FamilyApp().pump(tester);
      expect(find.text('Go to your guardian'), findsNothing);
      await tester.pumpWidget(const SizedBox());
      await FamilyApp(asGuardian: false).pump(tester);
      expect(find.text('Go to Guardian home'), findsNothing);
    });
  });

  group('Not confirmed is never reported as done', () {
    testWidgets('ending a connection', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/family/connection/r1');
      app.relationships.failWith = const WriteException(WriteFailure.unconfirmed);
      app.relationships.endsLocally = true;
      await app.pump(tester);
      await _tap(tester, find.widgetWithText(OutlinedButton, 'End connection'));
      await _tap(tester, find.widgetWithText(TextButton, 'End connection'));
      expect(find.textContaining('Couldn\'t confirm'), findsOneWidget);
      expect(find.textContaining('have been deleted'), findsNothing);
    });

    testWidgets('turning battery and location off', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      app.battery.shares['r1'] = const BatteryShare();
      app.locations.shares['r1'] = const ProtectedPersonLocationShare();
      await app.pump(tester);
      app.battery.failWith = WriteFailure.unconfirmed;
      app.locations.failWith = LocationFailure.network;
      await _tap(tester, _switchIn<BatteryControl>());
      await _tap(tester, _switchIn<ProtectedLocationControl>());
      // Firestore shows both here at once: battery deleted, location paused.
      app.battery.push(() => app.battery.shares['r1'] = null);
      app.locations.push(() => app.locations.shares['r1'] =
          FakeLocationRepository.pausedShare(app.locations.shares['r1']));
      await tester.pumpAndSettle();
      expect(find.textContaining('Turning off.'), findsOneWidget);
      expect(find.textContaining('Pausing.'), findsOneWidget);
      expect(find.textContaining('Paused'), findsNothing);
      expect(find.text('Turning off location and battery'), findsOneWidget, reason: 'the summary agrees');
      expect(find.textContaining('can\'t see your'), findsNothing);

      // The same on every other screen, not only where it was pressed.
      await _tap(tester, find.text('Manage or end connection'));
      expect(onPage(ConnectionScreen, find.text('Turning off location and battery')), findsOneWidget);
      app.router.pop();
      await tester.pumpAndSettle();

      app.battery.settleLate!();
      app.locations.push(() => app.locations.shares['r1'] =
          FakeLocationRepository.pausedShare(app.locations.shares['r1'], at: DateTime.now()));
      await tester.pumpAndSettle();
      expect(find.textContaining('Turning off'), findsNothing);
      expect(find.textContaining('can\'t see your'), findsOneWidget);
      expect(find.text('Location paused'), findsOneWidget);
    });

    testWidgets('a photo: it can only be taken back by removing it', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false)..photoSource = FakePhotoSource(photo: tinyPhoto());
      app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending);
      await app.pump(tester);
      await _tap(tester, _home(find.text('Take a photo')));
      app.photos.failWith = WriteFailure.unconfirmed;
      await _tap(tester, _home(find.text('Send photo')));
      app.photos.push(() {
        app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.sent);
        app.photos.latest['r1'] =
            SharedPhoto(bytes: tinyPhoto().bytes, takenAt: DateTime.now(), pending: true);
      });
      await tester.pumpAndSettle();
      expect(find.text('Don\'t send it'), findsNothing);
      expect(_home(find.textContaining('Not confirmed yet')), findsOneWidget);
      expect(_home(find.text('Remove this photo')), findsOneWidget);
    });
  });

  test('a stored photo keeps whether it is confirmed', () {
    final Map<String, dynamic> map = <String, dynamic>{
      'image': Blob(tinyPhoto().bytes), 'takenAt': Timestamp.now(),
    };
    expect(SharedPhoto.fromMap(map, pending: true)!.pending, isTrue);
    expect(SharedPhoto.fromMap(map)!.pending, isFalse);
  });

  test('a write that finishes after the time limit says so', () async {
    final Completer<void> server = Completer<void>();
    int late = 0;
    await runZoned(
      () => expectLater(
        confirmedWrite(() => server.future, onSettledLate: () => late++),
        throwsA(isA<WriteException>()),
      ),
      zoneSpecification: ZoneSpecification(
        createTimer: (Zone self, ZoneDelegate parent, Zone zone, Duration d, void Function() f) =>
            parent.createTimer(zone, Duration.zero, f),
      ),
    );
    expect(late, 0);
    server.complete();
    await pumpEventQueue();
    expect(late, 1);
  });

  group('An alert to very many people', () {
    final List<String> ids = <String>[for (int i = 0; i < 25; i++) 'c$i'];

    test('goes out in batches the rules accept, none waiting for another', () async {
      final List<int> sizes = <int>[];
      final Completer<void> stuck = Completer<void>();
      final Future<void> all = sendInBatches(ids, (List<String> b) {
        sizes.add(b.length);
        return stuck.future;
      });
      expect(sizes, <int>[10, 10, 5], reason: 'all queued although none has finished');
      stuck.complete();
      await all;
    });

    test('says exactly who is missing', () async {
      await expectLater(
        sendInBatches(ids, (List<String> b) async {
          if (b.contains('c20')) throw const WriteException(WriteFailure.unconfirmed);
        }),
        throwsA(isA<AlertPartlySent>()
            .having((AlertPartlySent e) => e.missing, 'missing', ids.skip(20).toSet())),
      );
    });

    test('refused everywhere is refused, so it can be tried without a location', () async {
      await expectLater(
        sendInBatches(ids, (_) async => throw const WriteException(WriteFailure.refused)),
        throwsA(isA<WriteException>()
            .having((WriteException e) => e.failure, 'failure', WriteFailure.refused)),
      );
    });
  });

  testWidgets('a message arriving while the last one is being marked is marked too', (tester) async {
    final FamilyApp app = FamilyApp(at: '/conversation/r1');
    final DateTime start = DateTime.now().subtract(const Duration(minutes: 9));
    app.messages.receive('r1', protectedUid, 'one', at: start);
    app.messages.gate = Completer<void>();
    await app.pump(tester);
    expect(app.messages.calls, hasLength(1));
    app.messages.push(() => app.messages.receive('r1', protectedUid, 'two', at: DateTime.now()));
    await tester.pumpAndSettle();
    app.messages.gate!.complete();
    app.messages.gate = null;
    await tester.pumpAndSettle();
    expect(app.messages.calls, hasLength(2));
  });

  testWidgets('a marker that can\'t be stored isn\'t retried forever', (tester) async {
    final FamilyApp app = FamilyApp(at: '/conversation/r1');
    app.messages
      ..receive('r1', protectedUid, 'one')
      ..failWith = WriteFailure.refused;
    await app.pump(tester);
    await tester.pumpAndSettle();
    expect(app.messages.calls, hasLength(1));
  });

  testWidgets('a photo taken as the system closed Guardian comes back, once', (tester) async {
    final FamilyApp app = FamilyApp(asGuardian: false)..photoSource = FakePhotoSource(lost: tinyPhoto());
    app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending);
    await app.pump(tester);
    expect(_home(find.byType(SharedPhotoView)), findsOneWidget);
    expect(app.photos.calls, isEmpty);
    await _tap(tester, _home(find.text('Don\'t send it')));
    expect(_home(find.text('Take a photo')), findsOneWidget);
  });

  testWidgets('a refused location never stops an alert', (tester) async {
    final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert');
    app.locations.shares['r1'] = const ProtectedPersonLocationShare();
    app.alerts.refusePlaces = true;
    await app.pump(tester);
    await _tap(tester, find.text('Send alert'));
    expect(app.alerts.places, <Matcher>[isNotNull, isNull]);
    expect(find.textContaining('Alert sent, without your location'), findsOneWidget);
  });

  testWidgets('location that is on but empty is not called "Not shared"', (tester) async {
    final FamilyApp app = FamilyApp();
    app.locations.shares['r1'] = const ProtectedPersonLocationShare();
    app.battery.shares['r1'] =
        BatteryShare(latest: BatteryReading(level: 50, charging: false, recordedAt: DateTime.now()));
    await app.pump(tester);
    final Finder card = find.byType(ProtectedPersonCard);
    expect(find.descendant(of: card, matching: find.text(ProtectedPersonCard.waitingForLocationMessage)),
        findsOneWidget);
    expect(find.textContaining('not shared'), findsNothing);
    expect(find.text(ProtectedPersonCard.locationOffMessage), findsNothing);
  });

  testWidgets('a removed photo is not "No photo sent yet"', (tester) async {
    final FamilyApp app = FamilyApp();
    app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.sent);
    await app.pump(tester);
    await FamilyApp.goTo(tester, 'Camera');
    expect(find.text('There\'s no photo to see right now.'), findsOneWidget);
  });
}
