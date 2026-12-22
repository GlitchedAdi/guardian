import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/alerts/alerts.dart';
import 'package:guardian/features/alerts/presentation/alert_composer.dart';
import 'package:guardian/features/alerts/presentation/alert_place.dart';
import 'package:guardian/features/alerts/presentation/incoming_alert_banner.dart';
import 'package:guardian/features/battery/battery.dart';
import 'package:guardian/features/dashboard/presentation/pages/activity_page.dart';
import 'package:guardian/features/dashboard/presentation/pages/home_page.dart';
import 'package:guardian/features/dashboard/presentation/pages/profile_page.dart';
import 'package:guardian/features/dashboard/presentation/pages/sos_page.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_floating_button.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/services/confirmed_write.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/presentation/family_map.dart';
import 'package:guardian/features/location/presentation/open_in_maps_button.dart';
import 'package:guardian/features/messaging/messaging.dart';
import 'package:guardian/features/messaging/presentation/conversation_screen.dart';
import 'package:guardian/features/photos/photos.dart';
import 'package:guardian/features/photos/presentation/shared_photo_view.dart';
import 'package:guardian/features/protected/presentation/pages/protected_alert_page.dart';
import 'package:guardian/features/protected/presentation/pages/protected_home_page.dart';
import 'package:guardian/features/sharing/presentation/sharing_screen.dart';

import 'support/family_app.dart';
import 'support/family_fakes.dart';
import 'support/map_fakes.dart';

Finder _on<T>(Finder f) => find.descendant(of: find.byType(T), matching: f);
Finder _button(String label) => find.ancestor(
      of: find.text(label),
      matching: find.byWidgetPredicate((Widget w) => w is ButtonStyleButton),
    );
bool _enabled(WidgetTester t, String label) => t.widget<ButtonStyleButton>(_button(label)).enabled;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

FamilyAlert _alert(String id, {String from = protectedUid, String message = 'I need help', Duration age = const Duration(minutes: 2), SharedLocation? place, String rel = 'r1'}) =>
    FamilyAlert(
      id: id, relationshipId: rel, senderUid: from, message: message,
      createdAt: DateTime.now().subtract(age), place: place,
    );

void main() {
  group('Messages', () {
    testWidgets('sends, clears the field and shows the message', (tester) async {
      final FamilyApp app = FamilyApp(at: '/conversation/r1');
      await app.pump(tester);
      expect(find.text('Meera'), findsOneWidget);
      expect(tester.widget<IconButton>(find.widgetWithIcon(IconButton, Icons.send_rounded)).onPressed, isNull);

      await tester.enterText(find.byType(TextField), '  On my way  ');
      await tester.pump();
      await _tap(tester, find.byTooltip('Send'));
      expect(app.messages.calls, contains('send:r1:On my way'));
      expect(find.text('On my way'), findsOneWidget);
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
    });

    testWidgets('a ready Send stands out, and the keyboard leaves no gap under the field', (tester) async {
      await FamilyApp().pump(tester);
      await FamilyApp.goTo(tester, 'Messages');
      expect(_on<MessagesPage>(find.text('Message Meera')), findsOneWidget);
      final Finder field = _on<MessagesPage>(find.byType(TextField));
      tester.view.viewInsets = FakeViewPadding(bottom: 300 * tester.view.devicePixelRatio);
      await tester.enterText(field, 'Hi');
      await tester.pumpAndSettle();
      expect(tester.getRect(_on<MessagesPage>(find.byTooltip('Send'))).bottom, closeTo(844 - 300 - AppSpacing.sm, 1));
      final Finder icon = _on<MessagesPage>(find.byIcon(Icons.send_rounded));
      expect(IconTheme.of(tester.element(icon)).color, AppColors.onPrimary);
    });

    testWidgets('whitespace is never sent; Enter sends; Shift+Enter does not', (tester) async {
      final FamilyApp app = FamilyApp(at: '/conversation/r1');
      await app.pump(tester);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      expect(app.messages.calls, isEmpty);
      await tester.enterText(find.byType(TextField), 'Hello');
      await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
      expect(app.messages.calls, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(app.messages.calls, <String>['send:r1:Hello']);
    });

    testWidgets('a refused message comes back to the field, keeping newer typing', (tester) async {
      final FamilyApp app = FamilyApp(at: '/conversation/r1');
      app.messages
        ..failWith = WriteFailure.refused
        ..gate = Completer<void>();
      await app.pump(tester);
      await tester.enterText(find.byType(TextField), 'first');
      await tester.pump();
      await tester.tap(find.byTooltip('Send'));
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'second');
      app.messages.gate!.complete();
      await tester.pumpAndSettle();
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, 'first\nsecond');
      expect(find.textContaining('wasn\'t sent'), findsOneWidget);
    });

    testWidgets('offline: stays in the thread as sending, not as a failure', (tester) async {
      final FamilyApp app = FamilyApp(at: '/conversation/r1');
      app.messages.threads['r1'] = <FamilyMessage>[
        const FamilyMessage(id: 'm', senderUid: guardianUid, text: 'Hi', pending: true),
      ];
      app.messages.failWith = WriteFailure.unconfirmed;
      await app.pump(tester);
      expect(find.text('Sending…'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'again');
      await tester.pump();
      await _tap(tester, find.byTooltip('Send'));
      expect(find.textContaining('wasn\'t sent'), findsNothing);
    });

    testWidgets('a hidden Messages page never marks anything read; opening it does', (tester) async {
      final FamilyApp app = FamilyApp();
      app.messages.receive('r1', protectedUid, 'Are you home?');
      await app.pump(tester);
      expect(_on<HomePage>(find.text('Message (1 new)')), findsOneWidget);
      expect(app.messages.calls, isEmpty, reason: 'not seen yet');

      await FamilyApp.goTo(tester, 'Messages');
      expect(app.messages.calls, <String>['read:r1:$guardianUid']);
      await FamilyApp.goTo(tester, 'Home');
      expect(_on<HomePage>(find.text('Message')), findsOneWidget);
      app.messages.push(() => app.messages.receive('r1', protectedUid, 'Hello?',
          at: DateTime.now().add(const Duration(seconds: 5))));
      await tester.pumpAndSettle();
      expect(app.messages.calls, hasLength(1), reason: 'back on Home, so unread again');
      expect(_on<HomePage>(find.text('Message (1 new)')), findsOneWidget);
    });

    testWidgets('keyboard Tab never lands on a hidden page', (tester) async {
      await FamilyApp().pump(tester);
      for (int i = 0; i < 40; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pump();
        final BuildContext? at = FocusManager.instance.primaryFocus?.context;
        for (final Type hidden in <Type>[MessagesPage, AlertPage, CameraPage]) {
          bool inside = false;
          at?.visitAncestorElements((Element e) => !(inside = e.widget.runtimeType == hidden));
          expect(inside, isFalse, reason: 'Tab #$i on $hidden');
        }
      }
    });

    testWidgets('several people: a list, unread in words, opening the right one', (tester) async {
      final FamilyApp app = FamilyApp(connections: <GuardianRelationship>[
        connection('r1'), connection('r2', protectedName: 'Dev'),
      ]);
      app.messages
        ..receive('r2', protectedUid, 'one')
        ..receive('r2', protectedUid, 'two');
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Messages');
      expect(_on<MessagesPage>(find.text('2 new')), findsOneWidget);
      await _tap(tester, _on<MessagesPage>(find.text('Dev')));
      expect(find.text('one'), findsOneWidget);
      expect(app.messages.calls, <String>['read:r2:$guardianUid']);
    });

    testWidgets('stress: 1000 messages page in 50 at a time', (tester) async {
      final FamilyApp app = FamilyApp(at: '/conversation/r1');
      final DateTime start = DateTime.now().subtract(const Duration(days: 20));
      for (int i = 0; i < 1000; i++) {
        app.messages.receive('r1', i.isEven ? guardianUid : protectedUid, 'message $i ${'x' * (i % 180)}',
            at: start.add(Duration(minutes: 20 * i)));
      }
      await app.pump(tester);
      expect(app.messages.limits, everyElement(messagePageSize));
      for (int page = 0; page < 3; page++) {
        await tester.scrollUntilVisible(find.text('Show earlier messages'), 1500,
            scrollable: find.descendant(of: find.byType(ListView), matching: find.byType(Scrollable)).first,
            maxScrolls: 200);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Show earlier messages'));
        await tester.pumpAndSettle();
      }
      expect(app.messages.limits.last, 200);
      expect(tester.takeException(), isNull);
    });

    testWidgets('an ended connection shows no conversation', (tester) async {
      await FamilyApp(at: '/conversation/r1', connections: <GuardianRelationship>[
        connection('r1', status: RelationshipStatus.removed),
      ]).pump(tester);
      expect(find.text('This conversation isn\'t available'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
    });
  });

  group('Alerts', () {
    testWidgets('protected person: ready to send in one press, no location by default', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert');
      await app.pump(tester);
      await _tap(tester, _button('Send alert'));
      expect(app.alerts.calls, <String>['send:r1:I need help']);
      expect(app.alerts.places, <DeviceLocation?>[null]);
      expect(app.device.requests, 0);
      expect(find.text('Sent'), findsOneWidget);
      expect(find.textContaining('To Arjun at '), findsOneWidget);
      expect(find.text('Not seen yet.'), findsOneWidget);
    });

    testWidgets('reaches every guardian', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert', connections: <GuardianRelationship>[
        connection('r1'), connection('r2', guardianName: 'Kavya'),
      ]);
      await app.pump(tester);
      await _tap(tester, _button('Send alert'));
      expect(app.alerts.calls, <String>['send:r1,r2:I need help']);
    });

    testWidgets('location starts included only for someone already sharing it', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert');
      app.locations.shares['r1'] = const ProtectedPersonLocationShare();
      await app.pump(tester);
      await _tap(tester, _button('Send alert'));
      expect(app.alerts.places.single, isNotNull);
    });

    testWidgets('a location that never arrives cannot hold an alert back', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert');
      app.locations.shares['r1'] = const ProtectedPersonLocationShare();
      app.device.gate = Completer<void>();
      await app.pump(tester);
      await tester.ensureVisible(_button('Send alert'));
      await tester.tap(_button('Send alert'));
      await tester.pump();
      expect(find.text('Finding your location…'), findsOneWidget);
      expect(app.alerts.calls, isEmpty);
      await tester.pump(AlertComposer.locationLimit);
      await tester.pumpAndSettle();
      expect(app.alerts.calls, hasLength(1));
      expect(find.textContaining('without your location'), findsOneWidget);
    });

    testWidgets('success is felt only once the server has it, and says so', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert');
      app.alerts.gate = Completer<void>();
      await app.pump(tester);
      GuardianButton send() => tester.widget<GuardianButton>(find.byType(GuardianButton));
      expect(send().size, GuardianButtonSize.large);

      await tester.ensureVisible(_button('Send alert'));
      await tester.tap(_button('Send alert'));
      await tester.pump();
      expect(send().isLoading, isTrue, reason: 'answers the press at once');
      expect(find.text('Sent'), findsNothing);

      app.alerts.gate!.complete();
      await tester.pumpAndSettle();
      expect(find.byType(GuardianButton), findsNothing, reason: 'the button became the result');
      expect(find.text('Sent'), findsOneWidget);

      await tester.pump(const Duration(minutes: 1));
      expect(find.text('Sent'), findsOneWidget, reason: 'it stays until another is wanted');
      await _tap(tester, find.text('Send another'));
      expect(find.text('Sent'), findsNothing);
      expect(_enabled(tester, 'Send alert'), isTrue, reason: 'still one press for a protected person');
      expect(app.alerts.calls, hasLength(1));
    });

    testWidgets('sent becomes seen only when they say so, person by person', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert', connections: <GuardianRelationship>[
        connection('r1'), connection('r2', guardianName: 'Kavya'),
      ]);
      // An older one with the same words says nothing about this one.
      app.alerts.alerts['r1'] = <FamilyAlert>[
        FamilyAlert(id: 'old', relationshipId: 'r1', senderUid: protectedUid, message: 'I need help',
            createdAt: DateTime.now().subtract(const Duration(days: 1)), acknowledgedAt: DateTime.now()),
      ];
      await app.pump(tester);
      await _tap(tester, _button('Send alert'));
      expect(find.text('Not seen yet.'), findsOneWidget);
      await app.alerts.acknowledge(app.alerts.alerts['r1']!.first);
      await tester.pumpAndSettle();
      expect(find.textContaining('Not seen yet by Kavya.'), findsOneWidget);
      expect(find.text('Seen'), findsNothing);
      await app.alerts.acknowledge(app.alerts.alerts['r2']!.first);
      await tester.pumpAndSettle();
      expect(find.text('Seen'), findsOneWidget);
    });

    for (final (double w, double h, double scale) in <(double, double, double)>[
      (393, 852, 1), (320, 568, 2), (852, 393, 1), (568, 320, 1), (1280, 720, 1),
    ]) {
      testWidgets('${w.toInt()}x${h.toInt()} at ${scale}x: Send and what became of it are clear of '
          'the docked button', (tester) async {
        for (final bool guardian in <bool>[true, false]) {
          final FamilyApp app = FamilyApp(asGuardian: guardian, textScale: scale);
          app.alerts.failWith = WriteFailure.unconfirmed;
          await app.pump(tester, size: Size(w, h));
          await FamilyApp.goTo(tester, 'Alert');
          final Finder page = find.byType(guardian ? AlertPage : ProtectedAlertPage);
          Finder on(Finder f) => find.descendant(of: page, matching: f);
          final Rect docked = tester.getRect(find.byType(GuardianFloatingButton));
          final Finder send = on(find.byType(GuardianButton));
          void clear(Finder f) {
            final Rect at = tester.getRect(f);
            expect(at.overlaps(docked), isFalse, reason: '$f');
            expect(at.top, greaterThanOrEqualTo(0));
            expect(at.bottom, lessThanOrEqualTo(h));
          }

          clear(send);
          expect(on(find.text(guardian ? 'Call me now' : 'I need help')).hitTestable(), findsOneWidget,
              reason: 'the first choice is in view too');
          if (guardian) await tester.tap(on(find.text('Call me now')));
          await tester.pumpAndSettle();
          await tester.tap(send);
          await tester.pumpAndSettle();
          clear(send);
          expect(on(find.textContaining('call them')).hitTestable(at: Alignment.topLeft), findsOneWidget);
          if (scale == 1 && w > 568) clear(on(find.textContaining('call them')));
          app.alerts.failWith = null;
          await tester.tap(send);
          await tester.pumpAndSettle();
          clear(on(find.text('Not seen yet.')));
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('one message at a time: writing replaces the choice, and back', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert');
      await app.pump(tester);
      await tester.enterText(find.byType(TextField), 'My car broke down');
      await tester.pump();
      await _tap(tester, _button('Send alert'));
      expect(app.alerts.calls.last, 'send:r1:My car broke down');

      await _tap(tester, find.text('Please come and get me'));
      expect(tester.widget<TextField>(find.byType(TextField)).controller!.text, isEmpty);
      expect(find.text('Sent'), findsNothing, reason: 'that was the last one');
      await _tap(tester, _button('Send alert'));
      expect(app.alerts.calls.last, 'send:r1:Please come and get me');
    });

    testWidgets('never claims success it does not have', (tester) async {
      for (final WriteFailure failure in WriteFailure.values) {
        final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert');
        app.alerts.failWith = failure;
        await app.pump(tester);
        await _tap(tester, _button('Send alert'));
        expect(find.text('Sent'), findsNothing);
        expect(find.textContaining('call them'), findsOneWidget, reason: '$failure');
        expect(_enabled(tester, 'Send alert'), isTrue, reason: 'can try again');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('pressing repeatedly sends once', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/alert');
      app.alerts.gate = Completer<void>();
      await app.pump(tester);
      await tester.ensureVisible(_button('Send alert'));
      for (int i = 0; i < 10; i++) {
        await tester.tap(find.byWidgetPredicate((w) => w is FilledButton), warnIfMissed: false);
        await tester.pump();
      }
      app.alerts.gate!.complete();
      await tester.pumpAndSettle();
      expect(app.alerts.calls, hasLength(1));
    });

    testWidgets('empty or too long cannot be sent', (tester) async {
      await FamilyApp(asGuardian: false, at: '/alert').pump(tester);
      await tester.enterText(find.byType(TextField), '  ');
      await tester.pump();
      expect(_enabled(tester, 'Send alert'), isFalse);
      await tester.enterText(find.byType(TextField), 'x' * 503);
      await tester.pump();
      expect(_enabled(tester, 'Send alert'), isFalse);
      expect(find.textContaining('by 3 characters'), findsOneWidget);
    });

    testWidgets('guardian: with several people, only the chosen ones get it', (tester) async {
      final FamilyApp app = FamilyApp(connections: <GuardianRelationship>[
        connection('r1'), connection('r2', protectedName: 'Dev'),
      ]);
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Alert');
      expect(_enabled(tester, 'Send alert'), isFalse, reason: 'nothing written yet');
      await _tap(tester, _on<AlertPage>(find.text('Call me now')));
      await _tap(tester, _on<AlertPage>(find.text('Meera')));
      await _tap(tester, _button('Send alert'));
      expect(app.alerts.calls, <String>['send:r2:Call me now']);
      await _tap(tester, find.text('Send another'));
      expect(_enabled(tester, 'Send alert'), isFalse, reason: 'the last message isn\'t chosen again');
      // The first is the choice; the alert just sent is listed below.
      await _tap(tester, _on<AlertPage>(find.text('Call me now')).first);
      await _tap(tester, _on<AlertPage>(find.text('Dev')));
      expect(_enabled(tester, 'Send alert'), isFalse, reason: 'no one chosen');
    });

    testWidgets('an incoming alert shows on any page until it is acknowledged', (tester) async {
      final FamilyApp app = FamilyApp();
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Location');
      expect(find.textContaining('Alert from'), findsNothing);
      app.alerts.push(() => app.alerts.alerts['r1'] = <FamilyAlert>[_alert('a1')]);
      await tester.pumpAndSettle();
      expect(find.text('Alert from\nMeera\n2 minutes ago'), findsOneWidget);
      expect(find.text('Needs help'), findsOneWidget);

      await _tap(tester, _button('I\'ve seen it'));
      expect(app.alerts.calls, <String>['ack:a1']);
      expect(find.textContaining('Alert from'), findsNothing);
      expect(find.text('Needs help'), findsNothing);
      await FamilyApp.goTo(tester, 'Home');
      await _tap(tester, _on<HomePage>(find.text('Meera')));
      expect(
        _on<HomePage>(find.text('Meera sent the alert “I need help” 2 minutes ago. You saw it.')),
        findsOneWidget,
      );
    });

    testWidgets('own alerts never come back as incoming; a failed answer keeps it', (tester) async {
      final FamilyApp app = FamilyApp();
      app.alerts.alerts['r1'] = <FamilyAlert>[_alert('mine', from: guardianUid)];
      await app.pump(tester);
      expect(find.textContaining('Alert from'), findsNothing);
      app.alerts.push(() => app.alerts.alerts['r1']!.add(_alert('a1')));
      app.alerts.failWith = WriteFailure.refused;
      await tester.pumpAndSettle();
      await _tap(tester, _button('I\'ve seen it'));
      expect(find.textContaining('Couldn\'t tell them'), findsOneWidget);
      expect(_enabled(tester, 'I\'ve seen it'), isTrue);
    });

    testWidgets('its place opens in Maps only when pressed', (tester) async {
      final List<Uri> opened = <Uri>[];
      final FamilyApp app = FamilyApp(extra: [
        FakeTiles().override,
        linkOpenerProvider.overrideWithValue((Uri u) async {
          opened.add(u);
          return false;
        }),
      ]);
      app.alerts.alerts['r1'] = <FamilyAlert>[
        _alert('a', place: SharedLocation(latitude: -12.5, longitude: 77.25, recordedAt: DateTime.now())),
      ];
      await app.pump(tester);
      final FamilyMap map = tester.widget(_on<IncomingAlertBanner>(find.byType(FamilyMap)));
      expect(map.people.single.place.latitude, -12.5);
      await tester.tap(_on<IncomingAlertBanner>(find.byType(FamilyMap)));
      await tester.pumpAndSettle();
      expect(find.text('They were here just now.'), findsOneWidget);
      expect(opened, isEmpty);
      await _tap(tester, find.text('Open in Maps'));
      expect(opened.single.queryParameters['query'], '-12.5,77.25');
      expect(find.text('Couldn\'t open Maps on this device.'), findsOneWidget);
    });

    testWidgets('its place can still be opened after it was answered', (tester) async {
      final FamilyApp app = FamilyApp(extra: [FakeTiles().override]);
      app.alerts.alerts['r1'] = <FamilyAlert>[
        _alert('a', place: SharedLocation(
            latitude: -12.5, longitude: 77.25,
            recordedAt: DateTime.now().subtract(const Duration(minutes: 20)))),
      ];
      await app.pump(tester);
      expect(find.text('Their location is from 20 minutes ago.'), findsOneWidget);
      await _tap(tester, _button('I\'ve seen it'));
      await FamilyApp.goTo(tester, 'Alert');
      await _tap(tester, _on<AlertPage>(find.text('See where they were')));
      expect(find.text('They were here 20 minutes ago.'), findsOneWidget);
      expect(tester.widget<FamilyMap>(find.byType(FamilyMap)).people.single.place.longitude, 77.25);
    });

    testWidgets('a new alert comes in front of the map of the last one', (tester) async {
      final FamilyApp app = FamilyApp(extra: [FakeTiles().override]);
      final SharedLocation place = SharedLocation(latitude: 1, longitude: 2, recordedAt: DateTime.now());
      app.alerts.alerts['r1'] = <FamilyAlert>[_alert('a', place: place)];
      await app.pump(tester);
      await tester.tap(_on<IncomingAlertBanner>(find.byType(FamilyMap)));
      await tester.pumpAndSettle();
      expect(find.byType(AlertPlaceScreen), findsOneWidget);
      app.alerts.push(() => app.alerts.alerts['r1']!.insert(0, _alert('b', message: 'Hurry', age: Duration.zero)));
      await tester.pumpAndSettle();
      expect(find.byType(AlertPlaceScreen), findsNothing);
      expect(find.text('Hurry'), findsOneWidget);
    });

    testWidgets('Back closes its map, then sets the alert aside, and only then acts on the page', (tester) async {
      final FamilyApp app = FamilyApp(extra: [FakeTiles().override]);
      await app.pump(tester);
      unawaited(app.router.push('/conversation/r1'));
      await tester.pumpAndSettle();
      app.alerts.push(() => app.alerts.alerts['r1'] = <FamilyAlert>[
            _alert('a', place: SharedLocation(latitude: 1, longitude: 2, recordedAt: DateTime.now())),
          ]);
      await tester.pumpAndSettle();
      final Finder seen = find.text('I\'ve seen it');
      Future<void> back() async {
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
      }

      await tester.tap(_on<IncomingAlertBanner>(find.byType(FamilyMap)));
      await tester.pumpAndSettle();
      await back();
      expect(find.byType(AlertPlaceScreen), findsNothing);
      expect(seen, findsOneWidget);
      await back();
      expect(seen, findsNothing);
      expect(find.byType(ConversationScreen), findsOneWidget);
      expect(app.alerts.calls, isEmpty);
      await back();
      expect(find.byType(ConversationScreen), findsNothing);
    });

    testWidgets('stress: 200 alerts with the longest text at 2x still leave room to act', (tester) async {
      final FamilyApp app = FamilyApp(textScale: 2);
      app.alerts.alerts['r1'] = <FamilyAlert>[
        for (int i = 0; i < 200; i++) _alert('a$i', message: 'word ' * 100, age: Duration(minutes: i)),
      ];
      await app.pump(tester, size: const Size(320, 640));
      expect(tester.takeException(), isNull);
      expect(tester.getSize(find.byType(IncomingAlertBanner)).height, lessThan(320));
      expect(_enabled(tester, 'I\'ve seen it'), isTrue);
    });
  });

  group('Battery', () {
    BatteryReading reading(int level, {Duration age = Duration.zero, bool charging = false}) =>
        BatteryReading(level: level, charging: charging, recordedAt: DateTime.now().subtract(age));

    testWidgets('off until chosen; then sent now and every 15 minutes; off stops it', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false);
      app.batterySource.reading = reading(64);
      await app.pump(tester);
      unawaited(Navigator.of(tester.element(find.byType(ProtectedHomePage)))
          .push(MaterialPageRoute<void>(builder: (_) => const SharingScreen())));
      await tester.pumpAndSettle();
      expect(app.batterySource.reads, 0);
      final Finder toggle = find.descendant(
        of: find.ancestor(of: find.text('Battery sharing'), matching: find.byType(SwitchListTile)),
        matching: find.byType(Switch),
      );
      await _tap(tester, toggle);
      expect(app.battery.calls, <String>['enable:r1', 'record:r1:64']);
      expect(find.text('On. Last sent just now: 64%.'), findsOneWidget);
      app.batterySource.reading = reading(60);
      await tester.pump(LocationSharingPolicy.interval);
      expect(app.battery.calls.last, 'record:r1:60');

      await _tap(tester, toggle);
      expect(app.battery.calls.last, 'disable:r1');
      final int before = app.battery.calls.length;
      await tester.pump(LocationSharingPolicy.interval * 4);
      expect(app.battery.calls, hasLength(before), reason: 'nothing after off');
    });

    testWidgets('stops while the app is in the background', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false);
      app.battery.shares['r1'] = const BatteryShare();
      app.batterySource.reading = reading(50);
      await app.pump(tester);
      final int before = app.batterySource.reads;
      expect(before, 1);
      for (final AppLifecycleState s in <AppLifecycleState>[AppLifecycleState.inactive, AppLifecycleState.hidden]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pump(LocationSharingPolicy.interval * 3);
      expect(app.batterySource.reads, before);
      for (final AppLifecycleState s in <AppLifecycleState>[AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await tester.pumpAndSettle();
      expect(app.batterySource.reads, before + 1);
    });

    testWidgets('guardian sees level, charging, and the age of an old reading', (tester) async {
      final FamilyApp app = FamilyApp();
      app.battery.shares['r1'] = BatteryShare(latest: reading(64, charging: true));
      await app.pump(tester);
      expect(find.text('64%, charging, just now'), findsOneWidget);
      app.battery.push(() => app.battery.shares['r1'] = BatteryShare(latest: reading(9, age: const Duration(hours: 3))));
      await tester.pumpAndSettle();
      expect(find.text('9%, 3 hours ago'), findsOneWidget);
    });

    test('malformed readings are never shown', () {
      for (final Object? level in <Object?>[-1, 101, 'full', 3.5, null]) {
        expect(BatteryReading.fromMap(<String, dynamic>{'level': level, 'recordedAt': DateTime.now()}), isNull);
      }
    });
  });

  group('Photos', () {
    testWidgets('guardian asks once, then waits', (tester) async {
      final FamilyApp app = FamilyApp();
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Camera');
      await _tap(tester, _button('Ask for a photo'));
      expect(app.photos.calls, <String>['request:r1']);
      expect(_enabled(tester, 'Photo requested'), isFalse);
      app.photos.push(() => app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.declined));
      await tester.pumpAndSettle();
      expect(find.textContaining('chose not to send'), findsOneWidget);
      expect(_enabled(tester, 'Ask for a photo'), isTrue);
    });

    testWidgets('several people: a card each, and one main action once one is open', (tester) async {
      final FamilyApp app = FamilyApp(connections: <GuardianRelationship>[
        connection('r1'), connection('r2', protectedName: 'Dev'),
      ]);
      app.photos.latest['r1'] = tinyPhoto();
      await app.pump(tester);
      await FamilyApp.goTo(tester, 'Camera');
      expect(_on<CameraPage>(find.text('Photo taken just now.')), findsOneWidget);
      expect(_on<CameraPage>(find.text('Ask for a photo')), findsNothing);
      await _tap(tester, _on<CameraPage>(find.text('Dev')));
      await _tap(tester, _on<CameraPage>(_button('Ask for a photo')));
      expect(app.photos.calls, <String>['request:r2']);
      expect(find.text(CameraPage.howItWorks), findsOneWidget);
    });

    testWidgets('protected person sees the photo before it is sent, and can take it back', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false)..photoSource = FakePhotoSource(photo: tinyPhoto());
      app.photos.requests['r1'] = PhotoRequest(status: PhotoRequestStatus.pending, requestedAt: DateTime.now());
      await app.pump(tester);
      Finder home(Finder f) => _on<ProtectedHomePage>(f);
      expect(home(find.text('Arjun asked for a photo.')), findsOneWidget);
      await _tap(tester, home(_button('Take a photo')));
      expect(app.photos.calls, isEmpty, reason: 'taken is not sent');
      expect(home(find.byType(SharedPhotoView)), findsOneWidget);
      await _tap(tester, home(_button('Don\'t send it')));
      expect(app.photos.calls, isEmpty);
      await _tap(tester, home(_button('Take a photo')));
      await _tap(tester, home(_button('Send photo')));
      expect(app.photos.calls, <String>['send:r1:true']);
      await _tap(tester, home(_button('Remove this photo')));
      expect(app.photos.calls.last, 'remove:r1');
      expect(home(find.byType(SharedPhotoView)), findsNothing);
    });

    testWidgets('declining, and devices without a camera', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false)..photoSource = FakePhotoSource(hasCamera: false);
      app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending);
      await app.pump(tester);
      expect(find.text('Take a photo'), findsNothing);
      await _tap(tester, _on<ProtectedHomePage>(_button('Not now')));
      expect(app.photos.calls, <String>['decline:r1']);
    });

    testWidgets('every camera problem has a message and keeps the choice open', (tester) async {
      for (final PhotoProblem p in PhotoProblem.values) {
        final FamilyApp app = FamilyApp(asGuardian: false)..photoSource = FakePhotoSource(problem: p);
        app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending);
        await app.pump(tester);
        await _tap(tester, _on<ProtectedHomePage>(_button('Take a photo')));
        expect(_on<ProtectedHomePage>(find.byIcon(Icons.error_outline_rounded)), findsOneWidget,
            reason: '$p');
        expect(tester.widget<ButtonStyleButton>(_on<ProtectedHomePage>(_button('Take a photo'))).enabled,
            isTrue);
        await tester.pumpWidget(const SizedBox());
      }
    });
  });

  group('Ending a connection', () {
    testWidgets('needs a confirmation; keeping it changes nothing', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/family/connection/r1');
      await app.pump(tester);
      await _tap(tester, find.widgetWithText(OutlinedButton, 'End connection'));
      await _tap(tester, find.text('Keep it'));
      expect(app.relationships.ended, isEmpty);
      await _tap(tester, find.widgetWithText(OutlinedButton, 'End connection'));
      await _tap(tester, find.widgetWithText(TextButton, 'End connection'));
      expect(app.relationships.ended, <String>['r1']);
    });

    testWidgets('an alert that arrives while it asks can still be answered', (tester) async {
      final FamilyApp app = FamilyApp(asGuardian: false, at: '/family/connection/r1');
      await app.pump(tester);
      await _tap(tester, find.widgetWithText(OutlinedButton, 'End connection'));
      expect(find.byType(AlertDialog), findsOneWidget);
      app.alerts.push(() => app.alerts.alerts['r1'] = <FamilyAlert>[
            FamilyAlert(
              id: 'a1',
              relationshipId: 'r1',
              senderUid: guardianUid,
              message: 'Call me now',
              createdAt: DateTime.now(),
            ),
          ]);
      await tester.pumpAndSettle();
      expect(_button('I\'ve seen it').hitTestable(), findsOneWidget);
      await tester.tap(_button('I\'ve seen it'));
      await tester.pumpAndSettle();
      expect(app.alerts.calls, <String>['ack:a1']);
      expect(find.byType(AlertDialog), findsOneWidget);
      await _tap(tester, find.text('Keep it'));
      expect(find.byType(AlertDialog), findsNothing);
    });

    testWidgets('a failure is said, not hidden', (tester) async {
      final FamilyApp app = FamilyApp(at: '/family/connection/r1');
      app.relationships.failWith = const WriteException(WriteFailure.unconfirmed);
      await app.pump(tester);
      await _tap(tester, find.widgetWithText(OutlinedButton, 'End connection'));
      await _tap(tester, find.widgetWithText(TextButton, 'End connection'));
      expect(find.textContaining('Couldn\'t confirm'), findsOneWidget);
    });

    testWidgets('afterwards, the way home leads to the right home', (tester) async {
      await FamilyApp(asGuardian: false, at: '/family/connection/r1', connections: <GuardianRelationship>[
        connection('r1', status: RelationshipStatus.removed), connection('r2'),
      ]).pump(tester);
      await _tap(tester, find.text('Back to Home'));
      expect(find.text('Protected by'), findsOneWidget, reason: 'still has a guardian');
    });
  });

  group('Layout: nothing overflows', () {
    final List<(String, bool, String, String?)> screens = <(String, bool, String, String?)>[
      ('guardian home', true, '/user', null),
      ('messages', true, '/user', 'Messages'),
      ('alert', true, '/user', 'Alert'),
      ('camera', true, '/user', 'Camera'),
      ('location', true, '/user', 'Location'),
      ('protected home', false, '/protected', null),
      ('protected alert', false, '/alert', null),
      ('conversation', false, '/conversation/r1', null),
      ('connection', false, '/family/connection/r1', null),
    ];
    for (final (double w, double h, double scale) in <(double, double, double)>[
      (320, 568, 1), (320, 568, 2), (390, 844, 1.6), (844, 390, 1), (1280, 800, 1),
    ]) {
      testWidgets('${w.toInt()}x${h.toInt()} at ${scale}x', (tester) async {
        for (final (String name, bool guardian, String at, String? page) in screens) {
          const String long = 'Anantharaman Venkatasubramanian-Krishnamoorthy';
          final FamilyApp app = FamilyApp(
            asGuardian: guardian, at: at, textScale: scale,
            extra: [FakeTiles().override],
            connections: <GuardianRelationship>[
              connection('r1', protectedName: long, guardianName: long),
              if (page != 'Messages') connection('r2', protectedName: long, guardianName: long),
            ],
          );
          final String other = guardian ? protectedUid : guardianUid;
          app.messages
            ..receive('r1', other, 'Supercalifragilisticexpialidocious' * 4)
            ..receive('r1', guardian ? guardianUid : protectedUid, 'ok');
          app.alerts.alerts['r1'] = <FamilyAlert>[
            _alert('a', from: other,
                place: SharedLocation(latitude: 1, longitude: 2, recordedAt: DateTime.now())),
            _alert('b', from: guardian ? guardianUid : protectedUid),
          ];
          app.battery.shares['r1'] = BatteryShare(latest: BatteryReading(
              level: 9, charging: false, recordedAt: DateTime.now().subtract(const Duration(hours: 5))));
          app.locations.shares['r1'] = ProtectedPersonLocationShare(latest: SharedLocation(
              latitude: 12.97, longitude: 77.59, accuracyMeters: 1500, recordedAt: DateTime.now()));
          app.photos.requests['r1'] = const PhotoRequest(status: PhotoRequestStatus.pending);
          app.photos.latest['r1'] = tinyPhoto();
          await app.pump(tester, size: Size(w, h));
          if (page != null) await FamilyApp.goTo(tester, page);
          expect(tester.takeException(), isNull, reason: name);
          await tester.pumpWidget(const SizedBox());
        }
      });
    }
  });
}
