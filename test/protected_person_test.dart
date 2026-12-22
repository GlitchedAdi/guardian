import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/battery/battery.dart';
import 'package:guardian/features/dashboard/presentation/halo_shell.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_halo.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/connection_screen.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/family/services/confirmed_write.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/presentation/family_map.dart';
import 'package:guardian/features/location/presentation/location_text.dart';
import 'package:guardian/features/messaging/presentation/conversation_screen.dart';
import 'package:guardian/features/messaging/presentation/conversation_view.dart';
import 'package:guardian/features/photos/photos.dart';
import 'package:guardian/features/photos/presentation/shared_photo_view.dart';
import 'package:guardian/features/protected/presentation/pages/protected_alert_page.dart';
import 'package:guardian/features/protected/presentation/pages/protected_camera_page.dart';
import 'package:guardian/features/protected/presentation/pages/protected_home_page.dart';
import 'package:guardian/features/protected/presentation/pages/protected_location_page.dart';
import 'package:guardian/features/protected/presentation/pages/protected_messages_page.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';
import 'package:guardian/features/sharing/presentation/sharing_screen.dart';

import 'support/family_app.dart';
import 'support/family_fakes.dart';
import 'support/location_fakes.dart';
import 'support/map_fakes.dart';
import 'support/protected_app.dart';

final AppUser _me = AppUser(
  uid: 'me', name: 'Riya', email: 'riya@example.com', role: AuthRole.user,
  createdAt: DateTime(2026, 1, 1), isOnline: true,
);

/// The guardian's identity is their own projection on the relationship
/// (guardianDisplayName / guardianEmail), not their profile.
GuardianRelationship _rel({
  String initiatedBy = 'g1',
  RelationshipRole role = RelationshipRole.child,
  bool accepted = true,
  String? guardianName = 'Arjun',
  String? guardianEmail = 'arjun@example.com',
}) =>
    GuardianRelationship(
      id: 'r1', guardianUid: 'g1', protectedPersonUid: 'me',
      status: RelationshipStatus.accepted, role: role, initiatedBy: initiatedBy,
      createdAt: DateTime(2026, 3, 1),
      acceptedAt: accepted ? DateTime(2026, 3, 2) : null,
      updatedAt: DateTime(2026, 4, 9),
      guardianDisplayName: guardianName,
      guardianEmail: guardianEmail,
    );

/// The screen alone, with full control over the relationship.
Future<void> _pump(
  WidgetTester tester,
  Stream<GuardianRelationship?> relationship, {
  bool settle = true,
}) async {
  tester.view.physicalSize = const Size(390, 1000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      ...locationOverrides(),
      FakeTiles().override,
      currentAppUserProvider.overrideWith((ref) async => _me),
      myGuardianRelationshipProvider.overrideWith((ref) => relationship),
      guardianRelationshipsProvider.overrideWith((ref) => Stream.value(const <GuardianRelationship>[])),
      pendingInvitationsProvider.overrideWith((ref) => Stream.value(const <GuardianRelationship>[])),
      createdInvitationsProvider.overrideWith((ref) => Stream.value(const <GuardianRelationship>[])),
    ],
    child: MaterialApp(theme: AppTheme.dark(), home: const ProtectedHomeScreen()),
  ));
  if (settle) await tester.pumpAndSettle();
}

Finder _home(Finder what) => onPage(ProtectedHomePage, what);
Finder get _alertButton => _home(find.widgetWithText(GuardianButton, 'Send alert'));

Future<void> _openPerson(WidgetTester tester) async {
  await tester.tap(_home(find.text('Protected by')));
  await tester.pumpAndSettle();
}

HaloItem _page(WidgetTester tester) =>
    (tester.state(find.byType(HaloShell)) as HaloShellState).current;

SharedLocation _place(double latitude, double longitude, Duration age) => SharedLocation(
      latitude: latitude,
      longitude: longitude,
      accuracyMeters: 40,
      recordedAt: DateTime.now().subtract(age),
    );

/// Sharing is chosen in Settings only.
void _noSharingControls() {
  expect(onPage(ProtectedLocationPage, find.byType(Switch)), findsNothing);
  expect(onPage(ProtectedLocationPage, find.byWidgetPredicate((Widget w) => w is ButtonStyleButton)), findsNothing);
  expect(onPage(ProtectedLocationPage, find.textContaining('Choose')), findsNothing);
}

void main() {
  final List<GuardianRelationship> two = <GuardianRelationship>[
    connection('r1'),
    connection('r2', guardianName: 'Kavya'),
  ];

  group("Who protects you (the guardian's projection on the relationship)", () {
    testWidgets('home shows the name; opening the person adds the email and what to do', (tester) async {
      await _pump(tester, Stream.value(_rel()));
      expect(_home(find.text('Arjun')), findsOneWidget);
      expect(_home(find.text('arjun@example.com')), findsNothing);

      final double name = tester.getTopLeft(_home(find.text('Arjun'))).dy;
      await _openPerson(tester);
      expect(_home(find.text('arjun@example.com')), findsOneWidget);
      expect(_home(find.text('Send a photo')), findsOneWidget);
      expect(_home(find.text('Manage connection')), findsOneWidget);
      expect(_home(find.textContaining('Connected since')), findsNothing, reason: 'on the Connection page');
      expect(tester.getTopLeft(_home(find.text('Arjun'))).dy, name, reason: 'the card grows in place');

      await _openPerson(tester);
      expect(_home(find.text('arjun@example.com')), findsNothing);
    });

    testWidgets('no name: the real email is the identity, and is not repeated', (tester) async {
      await _pump(tester, Stream.value(_rel(guardianName: '  ')));
      await _openPerson(tester);
      expect(_home(find.text('arjun@example.com')), findsOneWidget);
      expect(_home(find.text('Your guardian')), findsNothing);
    });

    testWidgets('no identity on the relationship (older record): neutral "Your guardian", nothing '
        'invented, and no error', (tester) async {
      await _pump(tester, Stream.value(_rel(guardianName: null, guardianEmail: null)));
      await _openPerson(tester);
      expect(_home(find.text('Your guardian')), findsOneWidget);
      expect(_home(find.textContaining('@')), findsNothing);
      expect(find.text('Couldn\'t load your guardian'), findsNothing);
    });

    testWidgets('missing date: nothing is claimed', (tester) async {
      await _pump(tester, Stream.value(_rel(accepted: false)));
      await _openPerson(tester);
      expect(find.textContaining('Connected since'), findsNothing);
    });

    testWidgets('no metadata nobody acts on: role, status, who asked, last write', (tester) async {
      await _pump(tester, Stream.value(_rel()));
      await _openPerson(tester);
      for (final String noise in <String>['Child', 'Accepted', 'Request sent', 'Apr 9']) {
        expect(find.textContaining(noise), findsNothing, reason: noise);
      }
    });

    testWidgets('several guardians: each has their own card and message button', (tester) async {
      final ProtectedApp app = ProtectedApp(connections: two);
      app.messages.receive('r2', guardianUid, 'Call me');
      await app.pump(tester);
      expect(_home(find.text('Protected by')), findsOneWidget);
      expect(_home(find.text('Arjun')), findsOneWidget);
      expect(_home(find.text('Kavya')), findsOneWidget);
      expect(_home(find.text('Message')), findsOneWidget);

      await tester.tap(_home(find.text('Message (1 new)')));
      await tester.pumpAndSettle();
      expect(tester.widget<ConversationScreen>(find.byType(ConversationScreen)).relationshipId, 'r2');
    });
  });

  group('Home states', () {
    testWidgets('no guardian: how to get one, and nothing to alert or share', (tester) async {
      await _pump(tester, Stream.value(null));
      expect(_home(find.text('No guardian connected yet')), findsOneWidget);
      final Finder scan = _home(find.byWidgetPredicate(
          (Widget w) => w is GuardianButton && w.label.endsWith(' code')));
      expect(tester.getSize(scan).height, greaterThanOrEqualTo(64));
      expect(tester.getTopLeft(scan).dy, greaterThan(500), reason: 'under the thumb');
      expect(_alertButton, findsNothing);
      expect(_home(find.textContaining('Sharing')), findsNothing);
      expect(_home(find.text('I look out for someone')), findsOneWidget);
    });

    testWidgets('error: inline error, nothing claimed about the guardian', (tester) async {
      await _pump(tester, Stream<GuardianRelationship?>.error(Exception('offline')));
      expect(_home(find.text('Couldn\'t load your guardian')), findsOneWidget);
      expect(_home(find.text('No guardian connected yet')), findsNothing);
      expect(_alertButton, findsNothing);
    });

    testWidgets('loading: skeleton, nothing claimed yet', (tester) async {
      final StreamController<GuardianRelationship?> c = StreamController<GuardianRelationship?>();
      addTearDown(c.close);
      await _pump(tester, c.stream, settle: false);
      await tester.pump(const Duration(milliseconds: 500));
      expect(_home(find.bySemanticsLabel('Loading')), findsWidgets);
      expect(_home(find.text('No guardian connected yet')), findsNothing);
      expect(_alertButton, findsNothing);
    });

    testWidgets('another guardian can be added from here by scanning their code', (tester) async {
      await ProtectedApp().pump(tester);
      final Finder add = _home(find.byTooltip('Add another guardian'));
      expect(tester.getSize(add).shortestSide, greaterThanOrEqualTo(48));
      await tester.tap(add);
      await tester.pumpAndSettle();
      final Finder scan = find.textContaining(RegExp('^(Scan|Enter) a code'));
      expect(tester.getTopLeft(scan).dy, lessThan(tester.getTopLeft(find.text('Show my code')).dy));
    });

    testWidgets('someone who also protects others can cross over', (tester) async {
      await ProtectedApp(
        alsoProtects: GuardianRelationship(
          id: 'r9', guardianUid: protectedUid, protectedPersonUid: 'k', status: RelationshipStatus.accepted,
          role: RelationshipRole.parent, initiatedBy: protectedUid, createdAt: DateTime(2026),
          acceptedAt: DateTime(2026), updatedAt: DateTime(2026), protectedPersonDisplayName: 'Kabir',
        ),
      ).pump(tester);
      expect(_home(find.text('You protect Kabir')), findsOneWidget);
      await tester.tap(_home(find.text('Go to Guardian home')));
      await tester.pumpAndSettle();
      expect(find.byType(ProtectedHomeScreen), findsNothing);
    });
  });

  group('Home is for people, not settings', () {
    testWidgets('no switches, no list of what the guardian sees, no fake live state', (tester) async {
      final ProtectedApp app = ProtectedApp();
      app.locations.shares['r1'] = ProtectedPersonLocationShare(
          enabledAt: DateTime(2026), latest: _place(51.5, -0.13, const Duration(minutes: 6)));
      app.battery.shares['r1'] =
          BatteryShare(latest: BatteryReading(level: 64, charging: false, recordedAt: DateTime.now()));
      await app.pump(tester);

      expect(_home(find.byType(Switch)), findsNothing);
      expect(_home(find.textContaining('can see')), findsNothing);
      expect(_home(find.textContaining('%')), findsNothing);
      for (final String fake in <String>['Online', 'Offline', 'Live', 'Connected', 'Safe', 'Last seen', 'Just now']) {
        expect(find.text(fake), findsNothing, reason: '"$fake" must not appear');
      }
    });

    testWidgets('nothing shared: silent. Shared: one small eye, one tap from Sharing', (tester) async {
      final ProtectedApp app = ProtectedApp();
      await app.pump(tester);
      expect(_home(find.byIcon(Icons.visibility_outlined)), findsNothing);

      app.battery.push(() => app.battery.shares['r1'] = const BatteryShare());
      await tester.pumpAndSettle();
      expect(_home(find.byTooltip('Sharing battery')), findsOneWidget);
      app.locations.push(() => app.locations.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026)));
      await tester.pumpAndSettle();
      expect(_home(find.byTooltip('Sharing location and battery')), findsOneWidget);
      expect(_home(find.textContaining('Sharing')), findsNothing, reason: 'no row of its own');

      await tester.tap(_home(find.byTooltip('Sharing location and battery')));
      await tester.pumpAndSettle();
      expect(find.byType(SharingScreen), findsOneWidget);
    });

    testWidgets('a photo request is there only while there is one, and its card becomes the photo',
        (tester) async {
      final ProtectedApp app = ProtectedApp();
      app.photoSource = FakePhotoSource(photo: tinyPhoto());
      app.photos.latest['r1'] = tinyPhoto();
      await app.pump(tester);
      expect(_home(find.textContaining('asked for a photo')), findsNothing);
      expect(_home(find.textContaining('the photo you took')), findsNothing, reason: 'old, so not news');
      expect(_home(find.byTooltip('Sharing a photo')), findsOneWidget, reason: 'but still seen by Arjun');

      app.photos.push(() => app.photos.requests['r1'] =
          PhotoRequest(status: PhotoRequestStatus.pending, requestedAt: DateTime.now()));
      await tester.pumpAndSettle();
      expect(_home(find.text('Arjun asked for a photo.')), findsOneWidget);

      await tester.tap(_home(find.text('Take a photo')));
      await tester.pumpAndSettle();
      expect(app.photos.calls, isEmpty, reason: 'nothing is sent before they have seen it');
      expect(_home(find.text('This photo will be shared with Arjun.')), findsOneWidget);
      await tester.tap(_home(find.text('Send photo')));
      await tester.pumpAndSettle();
      expect(app.photos.calls, <String>['send:r1:true']);
      expect(_home(find.textContaining('Arjun can see the photo you took')), findsOneWidget);

      await FamilyApp.goTo(tester, 'Messages');
      await FamilyApp.goTo(tester, 'Home');
      expect(_home(find.textContaining('the photo you took')), findsNothing, reason: 'said once, then gone');
    });
  });

  group('Answering a photo request on home', () {
    testWidgets('the second guardian\'s request is there too, by name', (tester) async {
      final ProtectedApp app = ProtectedApp(connections: two);
      app.photos.requests['r2'] = const PhotoRequest(status: PhotoRequestStatus.pending);
      await app.pump(tester);
      expect(_home(find.text('Kavya asked for a photo.')), findsOneWidget);
      await tester.tapText(ProtectedHomePage, 'Not now');
      expect(app.photos.calls, <String>['decline:r2']);
      expect(_home(find.textContaining('asked for a photo')), findsNothing);
    });

    testWidgets('sent but not confirmed: says so, and only removing takes it back', (tester) async {
      final ProtectedApp app = ProtectedApp()..photoSource = FakePhotoSource(photo: tinyPhoto());
      app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending);
      await app.pump(tester);
      await tester.tapText(ProtectedHomePage, 'Take a photo');
      app.photos.failWith = WriteFailure.unconfirmed;
      await tester.tapText(ProtectedHomePage, 'Send photo');
      app.photos.push(() {
        app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.sent);
        app.photos.latest['r1'] =
            SharedPhoto(bytes: tinyPhoto().bytes, takenAt: DateTime.now(), pending: true);
      });
      await tester.pumpAndSettle();
      expect(_home(find.text('Don\'t send it')), findsNothing);
      expect(_home(find.textContaining('Not confirmed yet')), findsOneWidget);
      expect(tester.widget<SuccessPulse>(_home(find.byType(SuccessPulse)).first).trigger, isFalse);
      app.photos.failWith = null;
      await tester.tapText(ProtectedHomePage, 'Remove this photo');
      expect(app.photos.calls.last, 'remove:r1');
      expect(_home(find.textContaining('photo')), findsNothing);
    });

    testWidgets('a photo taken as the system closed Guardian comes back, once', (tester) async {
      final ProtectedApp app = ProtectedApp()..photoSource = FakePhotoSource(lost: tinyPhoto());
      app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending);
      await app.pump(tester);
      expect(_home(find.byType(SharedPhotoView)), findsOneWidget);
      expect(app.photos.calls, isEmpty);
      await tester.tapText(ProtectedHomePage, 'Don\'t send it');
      expect(_home(find.text('Take a photo')), findsOneWidget);
    });

    testWidgets('and on the Camera page when nobody asked', (tester) async {
      final ProtectedApp app = ProtectedApp()..photoSource = FakePhotoSource(lost: tinyPhoto());
      await app.pump(tester);
      expect(_home(find.byType(SharedPhotoView)), findsNothing);
      await FamilyApp.goTo(tester, 'Camera');
      expect(onPage(ProtectedCameraPage, find.text('This photo will be shared with Arjun.')), findsOneWidget);
      expect(app.photos.calls, isEmpty);
    });
  });

  group('The wheel', () {
    testWidgets('has the same destinations as the guardian\'s', (tester) async {
      await ProtectedApp().pump(tester);
      expect(tester.widget<HaloShell>(find.byType(HaloShell)).pages.keys, <HaloItem>[
        HaloItem.home, HaloItem.location, HaloItem.messages, HaloItem.camera, HaloItem.alert,
      ]);
      final Semantics button = tester.widget<Semantics>(find.byWidgetPredicate(
          (Widget w) => w is Semantics && w.properties.label == 'Guardian navigation'));
      expect(
        button.properties.customSemanticsActions!.keys.map((a) => a.label),
        containsAll(<String>['Go to Location', 'Go to Messages', 'Go to Camera', 'Go to Alert', 'Open Settings']),
      );
      for (final (String to, Type page) in <(String, Type)>[
        ('Location', ProtectedLocationPage),
        ('Messages', ProtectedMessagesPage),
        ('Camera', ProtectedCameraPage),
        ('Alert', ProtectedAlertPage),
      ]) {
        await FamilyApp.goTo(tester, to);
        expect(find.byType(page), findsOneWidget, reason: to);
        expect(tester.takeException(), isNull, reason: to);
      }
      await ProtectedApp.openSettings(tester);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('home\'s alert button and Message lead to those pages', (tester) async {
      await ProtectedApp().pump(tester);
      await tester.tap(_alertButton);
      await tester.pumpAndSettle();
      expect(_page(tester), HaloItem.alert);
      await FamilyApp.goTo(tester, 'Home');
      await tester.tap(_home(find.text('Message')));
      await tester.pumpAndSettle();
      expect(_page(tester), HaloItem.messages);
      expect(onPage(ProtectedMessagesPage, find.byType(ConversationView)), findsOneWidget);
    });

    for (final bool paused in <bool>[true, false]) {
      testWidgets('${paused ? 'paused: an alert takes no location' : 'sharing: an alert takes a location'} by itself',
          (tester) async {
        final ProtectedApp app = ProtectedApp();
        final ProtectedPersonLocationShare share =
            ProtectedPersonLocationShare(latest: _place(12.97, 77.59, const Duration(minutes: 6)));
        app.locations.shares['r1'] =
            paused ? FakeLocationRepository.pausedShare(share, at: DateTime.now()) : share;
        await app.pump(tester);
        await tester.tap(_alertButton);
        await tester.pumpAndSettle();
        final Finder include = onPage(ProtectedAlertPage, find.byType(SwitchListTile));
        expect(tester.widget<SwitchListTile>(include).value, !paused);
        final int before = app.device.fixes;
        await tester.tapText(ProtectedAlertPage, 'Send alert');
        expect(app.alerts.calls, hasLength(1));
        expect(app.device.fixes - before, paused ? 0 : 1);
      });
    }

    testWidgets('an alert goes to every guardian, and is only "sent" once confirmed', (tester) async {
      final ProtectedApp app = ProtectedApp(connections: two);
      app.alerts.gate = Completer<void>();
      await app.pump(tester);
      await tester.tap(_alertButton);
      await tester.pumpAndSettle();
      final Finder send = onPage(ProtectedAlertPage, find.text('Send alert'));
      await tester.ensureVisible(send);
      await tester.tap(send);
      await tester.pump(const Duration(milliseconds: 100));
      expect(app.alerts.calls, <String>['send:r1,r2:I need help']);
      expect(onPage(ProtectedAlertPage, find.text('Sending…')), findsWidgets);
      expect(onPage(ProtectedAlertPage, find.text('Sent')), findsNothing);
      app.alerts.gate!.complete();
      await tester.pump(const Duration(milliseconds: 600));
      expect(onPage(ProtectedAlertPage, find.text('Sent')), findsWidgets);
      await tester.pumpAndSettle();
    });
  });

  group('Location page', () {
    testWidgets('a map with where they shared from and what they can see of you, each with its age',
        (tester) async {
      final ProtectedApp app = ProtectedApp();
      app.locations.guardianLocations['r1'] = _place(51.5141, -0.1290, const Duration(minutes: 40));
      app.device.fix = DeviceLocation(
          latitude: 51.5101, longitude: -0.134, recordedAt: DateTime.now().subtract(const Duration(minutes: 6)));
      app.locations.shares['r1'] = ProtectedPersonLocationShare(
          enabledAt: DateTime(2026), latest: _place(51.5101, -0.134, const Duration(minutes: 6)));
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Location');
      final FamilyMap map = tester.widget(onPage(ProtectedLocationPage, find.byType(FamilyMap)));
      expect(map.people.map((MapPerson p) => p.name), <String>['Arjun', 'You']);
      expect(map.focusedId, isNull);
      expect(onPage(ProtectedLocationPage, find.text(LocationText.fromGuardian)), findsOneWidget);
      expect(onPage(ProtectedLocationPage, find.textContaining('40 minutes')), findsNothing, reason: 'not theirs to know');
      expect(onPage(ProtectedLocationPage, find.text('Arjun can see where you were 6 minutes ago.')), findsOneWidget);
      expect(onPage(ProtectedLocationPage, find.textContaining('51.5')), findsNothing, reason: 'no coordinates');
    });

    testWidgets('too far apart for one map: theirs is shown', (tester) async {
      final ProtectedApp app = ProtectedApp();
      app.locations.guardianLocations['r1'] = _place(51.5141, -0.1290, const Duration(minutes: 40));
      app.locations.shares['r1'] = ProtectedPersonLocationShare(
          enabledAt: DateTime(2026), latest: _place(12.97, 77.59, const Duration(minutes: 6)));
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Location');
      expect(tester.widget<FamilyMap>(onPage(ProtectedLocationPage, find.byType(FamilyMap))).focusedId, 'r1');
    });

    testWidgets('nothing shared: no map and no invented place', (tester) async {
      await ProtectedApp().pump(tester);
      await FamilyApp.goTo(tester, 'Location');
      expect(onPage(ProtectedLocationPage, find.byType(FamilyMap)), findsNothing);
      expect(onPage(ProtectedLocationPage, find.text('Hasn\'t shared their location.')), findsOneWidget);
      expect(onPage(ProtectedLocationPage, find.text('You\'re not sharing it with Arjun.')), findsOneWidget);
      _noSharingControls();
    });

    testWidgets('paused: says who still sees what, without a control', (tester) async {
      final ProtectedApp app = ProtectedApp(connections: two);
      final ProtectedPersonLocationShare share =
          ProtectedPersonLocationShare(latest: _place(12.97, 77.59, const Duration(minutes: 6)));
      app.locations.shares['r1'] = FakeLocationRepository.pausedShare(share, at: DateTime.now());
      app.locations.shares['r2'] = share;
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Location');
      expect(onPage(ProtectedLocationPage, find.textContaining(
          'Paused. Arjun can still see your last location and when you paused.')), findsOneWidget);
      expect(onPage(ProtectedLocationPage, find.textContaining('Kavya can see where you were')), findsOneWidget);
      _noSharingControls();
    });
  });

  group('Messages page', () {
    testWidgets('several guardians: who, the last message and how many are new', (tester) async {
      final ProtectedApp app = ProtectedApp(connections: two);
      app.messages.receive('r1', guardianUid, 'Are you home?');
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Messages');
      expect(onPage(ProtectedMessagesPage, find.text('Are you home?')), findsOneWidget);
      expect(onPage(ProtectedMessagesPage, find.text('1 new')), findsOneWidget);
      expect(onPage(ProtectedMessagesPage, find.text('No messages yet')), findsOneWidget);
      await tester.tapText(ProtectedMessagesPage, 'Kavya');
      expect(tester.widget<ConversationScreen>(find.byType(ConversationScreen)).relationshipId, 'r2');
    });
  });

  group('Camera page', () {
    testWidgets('a photo nobody asked for: seen first, then sent, then removable', (tester) async {
      final ProtectedApp app = ProtectedApp();
      app.photoSource = FakePhotoSource(photo: tinyPhoto());
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Camera');
      await tester.tapText(ProtectedCameraPage, 'Take a photo');
      expect(app.photos.calls, isEmpty);
      await tester.tapText(ProtectedCameraPage, 'Send photo');
      expect(app.photos.calls, <String>['send:r1:false']);
      expect(onPage(ProtectedCameraPage, find.textContaining('Arjun can see the photo you took')), findsOneWidget);
      await tester.tapText(ProtectedCameraPage, 'Remove this photo');
      expect(app.photos.calls.last, 'remove:r1');
    });

    testWidgets('camera refused: says so, with the way to allow it', (tester) async {
      final ProtectedApp app = ProtectedApp();
      app.photoSource = FakePhotoSource(problem: PhotoProblem.noPermission);
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Camera');
      await tester.tapText(ProtectedCameraPage, 'Take a photo');
      expect(onPage(ProtectedCameraPage, find.textContaining('isn\'t allowed to use the camera')), findsOneWidget);
      await tester.tapText(ProtectedCameraPage, 'Open settings');
      expect(app.device.appSettingsOpened, 1);
    });

    testWidgets('no camera on this device: no button that can\'t work', (tester) async {
      final ProtectedApp app = ProtectedApp();
      app.photoSource = FakePhotoSource(hasCamera: false);
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Camera');
      expect(onPage(ProtectedCameraPage, find.text('Take a photo')), findsNothing);
      expect(onPage(ProtectedCameraPage, find.textContaining('no camera Guardian can use')), findsOneWidget);
    });
  });

  group('Accessibility', () {
    testWidgets('the person reads as one item with an open/closed state', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester, Stream.value(_rel()));
      final SemanticsNode person = tester.getSemantics(_home(find.text('Arjun')));
      expect(person.label, contains('Protected by'));
      expect(person.label.indexOf('Protected by'), lessThan(person.label.indexOf('Arjun')));
      expect(person, isSemantics(isButton: true, hasExpandedState: true, isExpanded: false));
      handle.dispose();
    });

    testWidgets('everything on home is reachable by keyboard, in reading order', (tester) async {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);
      final ProtectedApp app = ProtectedApp();
      app.battery.shares['r1'] = const BatteryShare();
      await app.pump(tester);
      final List<double> tops = <double>[];
      for (int i = 0; i < 5; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        tops.add(FocusManager.instance.primaryFocus!.rect.top);
      }
      // Sharing, Add, the person, Message, Send alert.
      expect(tops, List<double>.of(tops)..sort());
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(_page(tester), HaloItem.alert);
    });

    testWidgets('48dp targets on Windows too', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      final ProtectedApp app = ProtectedApp();
      app.battery.shares['r1'] = const BatteryShare();
      await app.pump(tester);
      await _openPerson(tester);
      for (final Finder f in <Finder>[
        _alertButton,
        _home(find.widgetWithText(GuardianButton, 'Message')),
        _home(find.ancestor(of: find.text('Manage connection'), matching: find.byType(InkWell))).first,
        _home(find.byTooltip('Sharing battery')),
      ]) {
        expect(tester.getSize(f).height, greaterThanOrEqualTo(48), reason: '$f');
      }
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('"Manage connection" leads to that guardian', (tester) async {
      await ProtectedApp(connections: two).pump(tester);
      await tester.tap(_home(find.text('Kavya')));
      await tester.pumpAndSettle();
      await tester.tapText(ProtectedHomePage, 'Manage connection');
      expect(tester.widget<ConnectionScreen>(find.byType(ConnectionScreen)).relationshipId, 'r2');
    });
  });

  testWidgets('reduced motion: everything changes at once, with no errors', (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true, reduceMotion: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    final ProtectedApp app = ProtectedApp()..photoSource = FakePhotoSource(photo: tinyPhoto());
    await app.pump(tester, size: const Size(390, 1400));
    await tester.tap(_home(find.text('Protected by')));
    await tester.pump();
    await tester.pump();
    expect(_home(find.text('arjun@example.com')), findsOneWidget);
    app.photos.push(
        () => app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending));
    await tester.pumpAndSettle();
    await tester.tapText(ProtectedHomePage, 'Take a photo');
    await tester.tapText(ProtectedHomePage, 'Send photo');
    expect(_home(find.textContaining('Arjun can see the photo you took')), findsOneWidget);
    await ProtectedApp.openSettings(tester);
    expect(tester.takeException(), isNull);
  });

  group('Layout', () {
    for (final (String name, Size size, double scale) in <(String, Size, double)>[
      ('320x568, 1.6x', const Size(320, 568), 1.6),
      ('320x568, 2x', const Size(320, 568), 2),
      ('390x844, 2x', const Size(390, 844), 2),
      ('landscape', const Size(852, 393), 1),
      ('landscape, 2x', const Size(852, 393), 2),
      ('desktop', const Size(1280, 800), 1),
      ('wide desktop', const Size(1920, 1000), 1),
    ]) {
      testWidgets('$name: no overflow on any page, and the alert is in reach', (tester) async {
        final ProtectedApp app = ProtectedApp(textScale: scale);
        app.battery.shares['r1'] = const BatteryShare();
        app.locations.guardianLocations['r1'] = _place(51.5141, -0.1290, const Duration(minutes: 40));
        app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending);
        app.photos.latest['r1'] = tinyPhoto();
        await app.pump(tester, size: size);
        expect(tester.takeException(), isNull);
        await tester.ensureVisible(_alertButton);
        await tester.pumpAndSettle();
        final Rect alert = tester.getRect(_alertButton);
        expect(alert.width, lessThanOrEqualTo(640));
        expect(alert.right, lessThanOrEqualTo(size.width));
        expect(alert.bottom, lessThanOrEqualTo(size.height));
        await tester.ensureVisible(_home(find.text('Protected by')));
        await tester.pumpAndSettle();
        await _openPerson(tester);
        expect(_home(find.text('arjun@example.com')), findsOneWidget);
        expect(tester.takeException(), isNull);
        for (final String page in <String>['Location', 'Messages', 'Camera', 'Alert']) {
          await FamilyApp.goTo(tester, page);
          expect(tester.takeException(), isNull, reason: page);
        }
      });
    }

    testWidgets('portrait: the alert button stays under the thumb while home scrolls', (tester) async {
      await ProtectedApp(connections: <GuardianRelationship>[
        for (int i = 0; i < 6; i++) connection('r$i', guardianName: 'Guardian $i'),
      ]).pump(tester);
      final Rect before = tester.getRect(_alertButton);
      expect(before.top, greaterThan(844 / 2));
      await tester.drag(_home(find.text('Guardian 2')), const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.getRect(_alertButton), before);
    });

    testWidgets('landscape: the person and the alert are both visible without scrolling', (tester) async {
      await ProtectedApp().pump(tester, size: const Size(852, 393));
      expect(_alertButton.hitTestable(), findsOneWidget);
      expect(_home(find.text('Arjun')).hitTestable(), findsOneWidget);
      expect(_home(find.text('Message')).hitTestable(), findsOneWidget);
    });
  });
}
