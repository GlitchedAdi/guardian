import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/alerts/alerts.dart';
import 'package:guardian/features/alerts/presentation/incoming_alert_banner.dart';
import 'package:guardian/features/background_alerts/background_alerts.dart';
import 'package:guardian/features/background_alerts/presentation/background_alerts_setup.dart';
import 'package:guardian/features/battery/battery.dart';
import 'package:guardian/features/dashboard/presentation/halo_shell.dart';
import 'package:guardian/features/dashboard/presentation/pages/home_page.dart';
import 'package:guardian/features/dashboard/presentation/widgets/dashboard_page_frame.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_floating_button.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_halo.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_header.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/add_family.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/presentation/family_map.dart';
import 'package:guardian/features/location/presentation/person_map_preview.dart';
import 'package:guardian/features/messaging/presentation/conversation_screen.dart';

import 'support/family_app.dart';
import 'support/map_fakes.dart';

/// Someone who shared no name. acceptedAt and updatedAt are deliberately
/// different, to prove updatedAt is never presented as a safety update.
GuardianRelationship _nameless({
  String id = 'r1',
  RelationshipRole role = RelationshipRole.spouse,
  bool accepted = true,
}) =>
    GuardianRelationship(
      id: id,
      guardianUid: guardianUid,
      protectedPersonUid: protectedUid,
      status: RelationshipStatus.accepted,
      role: role,
      initiatedBy: guardianUid,
      createdAt: DateTime(2026, 3, 1),
      acceptedAt: accepted ? DateTime(2026, 3, 2) : null,
      updatedAt: DateTime(2026, 4, 9),
    );

DateTime _ago(Duration age) => DateTime.now().subtract(age);

ProtectedPersonLocationShare _located({
  double latitude = 51.5,
  double longitude = -0.12,
  Duration age = const Duration(minutes: 5),
}) =>
    ProtectedPersonLocationShare(
      latest: SharedLocation(
        latitude: latitude,
        longitude: longitude,
        accuracyMeters: 15,
        recordedAt: _ago(age),
      ),
    );

BatteryShare _battery(int level) =>
    BatteryShare(latest: BatteryReading(level: level, charging: false, recordedAt: DateTime.now()));

FamilyAlert _alert({required String from, String rel = 'r1', String message = 'I need help'}) => FamilyAlert(
      id: 'a-$rel',
      relationshipId: rel,
      senderUid: from,
      message: message,
      createdAt: _ago(const Duration(minutes: 2)),
    );

FamilyApp _app(List<GuardianRelationship> people, {double textScale = 1}) =>
    FamilyApp(connections: people, textScale: textScale, extra: [FakeTiles().override]);

final List<GuardianRelationship> _two = <GuardianRelationship>[
  connection('r1'),
  connection('r2', protectedName: 'Dev', role: RelationshipRole.child),
];

/// On Home itself: the dashboard keeps its other pages mounted too.
Finder _on(Finder f) => find.descendant(of: find.byType(HomePage), matching: f);
Finder _text(String text) => _on(find.text(text));
Finder _cardOf(String name) => find.ancestor(
      of: find.descendant(of: find.byType(ExpandableCard), matching: find.text(name)),
      matching: find.byType(ProtectedPersonCard),
    );
Finder _nameOf(String name) => find.descendant(of: _cardOf(name), matching: find.text(name)).last;

Future<void> _open(WidgetTester tester, String name) async {
  await tester.ensureVisible(_nameOf(name));
  await tester.pumpAndSettle();
  await tester.tap(_nameOf(name));
  await tester.pumpAndSettle();
}

double _strengthOf(WidgetTester tester, String name) => tester
    .widget<AnimatedOpacity>(find
        .ancestor(of: _cardOf(name), matching: find.byType(AnimatedOpacity))
        .first)
    .opacity;

/// A phone where alerts were declined, so home says they can't arrive.
class _NotAsked implements BackgroundAlertsPlatform {
  @override
  Future<BackgroundAlertsStatus> status() async => const BackgroundAlertsStatus(
      on: false, dismissed: true, missing: <BackgroundAlertsStep>[BackgroundAlertsStep.notifications]);
  @override
  Stream<void> get opened => const Stream<void>.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('One person', () {
    testWidgets('who, what they share and one action; nothing else to read', (tester) async {
      await _app(<GuardianRelationship>[_nameless()]).pump(tester);

      expect(_text('Spouse'), findsOneWidget);
      expect(_text(ProtectedPersonCard.sharingOffMessage), findsOneWidget);
      expect(_on(find.byType(PersonMapPreview)), findsNothing, reason: 'no place, so no map');
      expect(_on(find.byType(FilledButton)), findsOneWidget);
      expect(_text('Message'), findsOneWidget);
      // Kept for when the card is opened.
      expect(_on(find.textContaining('Connected since')), findsNothing);
      expect(_text('Manage connection'), findsNothing);
    });

    testWidgets('sharing controls, status chips and history are not on Home', (tester) async {
      await _app(<GuardianRelationship>[connection('r1')]).pump(tester);
      for (final String gone in <String>[
        'Share my location', 'Battery sharing', 'Status unknown', 'Accepted',
        'Recent activity', 'No activity yet', 'You connected with Meera',
      ]) {
        expect(_text(gone), findsNothing, reason: gone);
      }
      expect(_on(find.byType(Switch)), findsNothing);
      expect(_on(find.byType(StatusPill)), findsNothing);
    });

    testWidgets('no fake live data', (tester) async {
      await _app(<GuardianRelationship>[_nameless()]).pump(tester);
      await _open(tester, 'Spouse');
      for (final String fake in <String>[
        'Online', 'Offline', 'Safe', 'Connected', 'Protected', 'GPS Active',
        'Just now', 'Last seen', 'Last update', 'Not available yet',
      ]) {
        expect(find.text(fake), findsNothing, reason: '"$fake" must not appear');
      }
      expect(_on(find.textContaining('%')), findsNothing);
      expect(_on(find.textContaining('ago')), findsNothing);
      expect(find.textContaining('Apr 9'), findsNothing, reason: 'a record timestamp, not an update');
    });

    testWidgets('their place is a map with an age, never coordinates', (tester) async {
      final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
      app.locations.shares['r1'] = _located();
      app.battery.shares['r1'] = _battery(64);
      await app.pump(tester);

      expect(_on(find.byType(PersonMapPreview)), findsOneWidget);
      expect(_text('Last location 5 minutes ago.'), findsOneWidget);
      expect(_text('64%, just now'), findsOneWidget);
      expect(_on(find.textContaining('°')), findsNothing);
      // The person is one card: their map, then them.
      expect(tester.getBottomLeft(find.byType(PersonMapPreview)).dy,
          closeTo(tester.getTopLeft(find.byType(ExpandableCard).first).dy, 0.5));

      app.locations.push(() => app.locations.shares['r1'] = _located(age: const Duration(hours: 2)));
      await tester.pumpAndSettle();
      expect(_text('Outdated: last location 2 hours ago.'), findsOneWidget);
    });

    testWidgets('sharing without a place yet says so', (tester) async {
      final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
      app.locations.shares['r1'] = const ProtectedPersonLocationShare();
      await app.pump(tester);
      expect(_text(ProtectedPersonCard.waitingForLocationMessage), findsOneWidget);
      expect(_on(find.byType(PersonMapPreview)), findsNothing);
    });

    testWidgets('the same card grows for the rest, and closes again', (tester) async {
      final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
      app.locations.shares['r1'] = _located();
      await app.pump(tester);

      await _open(tester, 'Meera');
      for (final String next in <String>['Open in Maps', 'Ask for a photo', 'Send alert']) {
        expect(_text(next), findsOneWidget, reason: next);
      }
      expect(_text('They aren\'t sharing their battery level.'), findsOneWidget);
      expect(_on(find.textContaining('metres')), findsNothing, reason: 'too close to matter');
      expect(_on(find.textContaining('Connected since')), findsNothing, reason: 'on the Connection page');
      expect(_text('Manage connection'), findsOneWidget);
      expect(_text('Message'), findsOneWidget, reason: 'still there');

      await _open(tester, 'Meera');
      expect(_text('Manage connection'), findsNothing);
    });

    testWidgets('a pin that may be far off says so', (tester) async {
      final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
      app.locations.shares['r1'] = ProtectedPersonLocationShare(
        latest: SharedLocation(latitude: 51.5, longitude: -0.12, accuracyMeters: 900, recordedAt: _ago(Duration.zero)),
      );
      await app.pump(tester);
      await _open(tester, 'Meera');
      expect(_text('They could be up to 900 metres from the pin.'), findsOneWidget);
    });

    testWidgets('its actions lead to those pages', (tester) async {
      await _app(<GuardianRelationship>[connection('r1')]).pump(tester);
      for (final (String action, HaloItem page) in <(String, HaloItem)>[
        ('Ask for a photo', HaloItem.camera), ('Send alert', HaloItem.alert),
      ]) {
        await _open(tester, 'Meera');
        await tester.ensureVisible(_text(action));
        await tester.pumpAndSettle();
        await tester.tap(_text(action));
        await tester.pumpAndSettle();
        final HaloShellState shell = tester.state<HaloShellState>(find.byType(HaloShell));
        expect(shell.current, page);
        await FamilyApp.goTo(tester, 'Home');
        await _open(tester, 'Meera');
      }
    });

    testWidgets('role "other" without a date: nothing is made up', (tester) async {
      await _app(<GuardianRelationship>[_nameless(role: RelationshipRole.other, accepted: false)])
          .pump(tester);
      await _open(tester, 'Protected person');
      expect(_text('Protected person'), findsOneWidget);
      expect(find.textContaining('Connected since'), findsNothing);
    });

    testWidgets('Message opens the conversation', (tester) async {
      final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
      app.messages.receive('r1', protectedUid, 'Are you home?');
      await app.pump(tester);
      await tester.tap(_text('Message (1 new)'));
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsOneWidget);
    });

    testWidgets('an alert of yours they haven\'t seen is said, then is only in the details',
        (tester) async {
      final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
      app.alerts.alerts['r1'] = <FamilyAlert>[_alert(from: guardianUid, message: 'Call me now')];
      await app.pump(tester);
      expect(_text('Hasn\'t seen your alert yet.'), findsOneWidget);

      app.alerts.push(() => app.alerts.alerts['r1'] = <FamilyAlert>[
            FamilyAlert(
              id: 'a', relationshipId: 'r1', senderUid: guardianUid, message: 'Call me now',
              createdAt: _ago(const Duration(minutes: 3)), acknowledgedAt: _ago(const Duration(minutes: 1)),
            ),
          ]);
      await tester.pumpAndSettle();
      expect(_text('Hasn\'t seen your alert yet.'), findsNothing);
      await _open(tester, 'Meera');
      expect(_text('You sent the alert “Call me now” 3 minutes ago. They saw it 1 minute ago.'),
          findsOneWidget);
    });
  });

  group('Several people', () {
    testWidgets('one shared map, then a card each in stream order', (tester) async {
      final FamilyApp app = _app(_two);
      app.locations.shares['r1'] = _located();
      app.locations.shares['r2'] = _located(latitude: 51.6, age: const Duration(hours: 2));
      await app.pump(tester, size: const Size(390, 1400));

      final FamilyMap map = tester.widget<FamilyMap>(_on(find.byType(FamilyMap)).first);
      expect(map.people.map((MapPerson p) => p.name), <String>['Meera', 'Dev']);
      expect(find.byType(ProtectedPersonCard), findsNWidgets(2));
      expect(tester.getTopLeft(_cardOf('Meera')).dy, lessThan(tester.getTopLeft(_cardOf('Dev')).dy));
      expect(find.descendant(of: _cardOf('Meera'), matching: find.text('5 minutes ago')), findsOneWidget);
      expect(_text('Outdated, 2 hours ago'), findsWidgets);
      expect(_text('Message'), findsNothing, reason: 'one main action, once someone is chosen');
    });

    testWidgets('opening one dims the rest and moves the map; only one is open', (tester) async {
      final FamilyApp app = _app(_two);
      app.locations.shares['r1'] = _located();
      app.locations.shares['r2'] = _located(latitude: 51.6);
      await app.pump(tester, size: const Size(390, 1600));

      await _open(tester, 'Dev');
      expect(_strengthOf(tester, 'Dev'), 1);
      expect(_strengthOf(tester, 'Meera'), FocusStageItem.dimmedOpacity);
      expect(tester.widget<FamilyMap>(_on(find.byType(FamilyMap)).first).focusedId, 'r2');

      await _open(tester, 'Meera');
      expect(_strengthOf(tester, 'Meera'), 1);
      expect(_text('Manage connection'), findsOneWidget);

      // Choosing a pin is the same as choosing the card.
      tester.widget<FamilyMap>(_on(find.byType(FamilyMap)).first).onPersonTap!('r2');
      await tester.pumpAndSettle();
      expect(_strengthOf(tester, 'Dev'), 1);
      expect(_strengthOf(tester, 'Meera'), FocusStageItem.dimmedOpacity);
    });

    testWidgets('nobody shares a place: no map, and each card says so', (tester) async {
      await _app(_two).pump(tester);
      expect(_on(find.byType(FamilyMap)), findsNothing);
      expect(_text('Location not shared'), findsNWidgets(2));
    });

    testWidgets('new messages are said in words on the closed card', (tester) async {
      final FamilyApp app = _app(_two);
      app.messages
        ..receive('r2', protectedUid, 'one')
        ..receive('r2', protectedUid, 'two');
      await app.pump(tester);
      expect(find.descendant(of: _cardOf('Dev'), matching: find.text('2 new messages')), findsOneWidget);
    });

    testWidgets('whoever needs help comes first and is never dimmed', (tester) async {
      final FamilyApp app = _app(_two);
      app.alerts.alerts['r2'] = <FamilyAlert>[_alert(from: protectedUid, rel: 'r2')];
      app.locations.shares['r1'] = _located();
      app.locations.shares['r2'] = _located(latitude: 51.6);
      await app.pump(tester, size: const Size(390, 1600));
      await tester.tap(find.byTooltip('Set aside. It stays at the top.'));
      await tester.pumpAndSettle();

      expect(find.descendant(of: _cardOf('Dev'), matching: find.text('Needs help')), findsOneWidget);
      expect(tester.widget<FamilyMap>(_on(find.byType(FamilyMap))).focusedId, 'r2', reason: 'in the middle');
      expect(find.descendant(of: _cardOf('Meera'), matching: find.text('Needs help')), findsNothing);
      expect(tester.getTopLeft(_cardOf('Dev')).dy, lessThan(tester.getTopLeft(_cardOf('Meera')).dy));
      await _open(tester, 'Meera');
      expect(find.ancestor(of: _cardOf('Dev'), matching: find.byType(FocusStageItem)), findsNothing);
    });
  });

  testWidgets('pressing "Needs help" brings the alert back, with its answer', (tester) async {
    final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
    app.alerts.alerts['r1'] = <FamilyAlert>[_alert(from: protectedUid)];
    await app.pump(tester);
    await tester.tap(find.byTooltip('Set aside. It stays at the top.'));
    await tester.pumpAndSettle();
    final IncomingAlertBanner strip = tester.widget(find.byType(IncomingAlertBanner));
    expect(strip.stage.value, 0);
    expect(tester.widget<GuardianButton>(_on(find.widgetWithText(GuardianButton, 'Message'))).variant,
        GuardianButtonVariant.tonal, reason: 'quieter than the alert');

    await tester.tap(_text('Needs help'));
    await tester.pumpAndSettle();
    expect(strip.stage.value, 1);
  });

  testWidgets('that alerts can\'t arrive comes right under the greeting, and everything still fits', (tester) async {
    final FamilyApp app = FamilyApp(
      connections: <GuardianRelationship>[connection('r1')],
      extra: [
        FakeTiles().override,
        backgroundAlertsPlatformProvider.overrideWithValue(_NotAsked()),
      ],
    );
    app.locations.shares['r1'] = _located();
    await app.pump(tester);
    final Rect setup = tester.getRect(_on(find.byType(BackgroundAlertsNotice)));
    expect(setup.height, greaterThan(0));
    expect(setup.top, closeTo(tester.getBottomLeft(_on(find.byType(GuardianHeader))).dy, AppSpacing.md));
    expect(setup.bottom, lessThanOrEqualTo(tester.getTopLeft(find.byType(PersonMapPreview)).dy));
    expect(tester.getBottomLeft(_text('Fix')).dy, lessThan(844 / 2));
    expect(tester.getBottomLeft(_text('Message')).dy,
        lessThan(tester.getTopLeft(find.byType(GuardianFloatingButton)).dy));
  });

  testWidgets('the greeting stays on one line at any text size', (tester) async {
    await _app(<GuardianRelationship>[connection('r1')], textScale: 2).pump(tester, size: const Size(320, 568));
    expect(tester.getSize(_on(find.byType(GuardianHeader))).height, 48);
    expect(_on(find.textContaining('Hello')), findsOneWidget, reason: 'shortened, not cut');
  });

  testWidgets('a page shorter than the screen still gives when pulled', (tester) async {
    await _app(const <GuardianRelationship>[]).pump(tester, size: const Size(390, 1400));
    final ScrollPosition page =
        tester.state<ScrollableState>(_on(find.byType(Scrollable)).first).position;
    expect(page.maxScrollExtent, 0);
    expect(page.physics.shouldAcceptUserOffset(page), isTrue);
  });

  group('Adding someone has one way in', () {
    testWidgets('nobody yet: a full button, and no alerts setup', (tester) async {
      await _app(const <GuardianRelationship>[]).pump(tester);
      expect(_text('No one connected yet'), findsOneWidget);
      expect(_on(find.byType(AddFamilyButton)), findsOneWidget);
      expect(_text('Add family'), findsOneWidget);
      expect(_on(find.byType(BackgroundAlertsNotice)), findsNothing);
    });

    testWidgets('once there is someone: a small one in the header', (tester) async {
      await _app(<GuardianRelationship>[connection('r1')]).pump(tester);
      expect(_on(find.byType(AddFamilyButton)), findsOneWidget);
      expect(_on(find.byTooltip('Add family')), findsOneWidget);
      expect(_text('Add family'), findsNothing);
      expect(_on(find.byType(BackgroundAlertsNotice)), findsOneWidget);
    });
  });

  testWidgets('a person is read as one button, in order', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
    app.locations.shares['r1'] = _located();
    app.battery.shares['r1'] = _battery(64);
    await app.pump(tester);

    final SemanticsNode node = tester.getSemantics(_nameOf('Meera'));
    expect(node, isSemantics(isButton: true, hasTapAction: true, hasExpandedState: true, isExpanded: false));
    final List<int> order = <String>['Meera', 'Last location 5 minutes ago.', 'Battery 64%, just now']
        .map(node.label.indexOf)
        .toList();
    expect(order.every((int i) => i >= 0), isTrue, reason: node.label);
    expect(order, List<int>.of(order)..sort(), reason: node.label);
    handle.dispose();
  });

  group('Layout', () {
    for (final (double w, double h, double scale) in <(double, double, double)>[
      (320, 568, 1), (320, 568, 2), (390, 844, 1.6), (844, 390, 1), (1280, 800, 1), (1920, 900, 1),
    ]) {
      testWidgets('${w.toInt()}x${h.toInt()} at ${scale}x: closed and open, one person and two',
          (tester) async {
        for (final List<GuardianRelationship> people in <List<GuardianRelationship>>[
          <GuardianRelationship>[connection('r1')],
          _two,
        ]) {
          final FamilyApp app = _app(people, textScale: scale);
          app.locations.shares['r1'] = _located();
          app.battery.shares['r1'] = _battery(9);
          app.alerts.alerts['r1'] = <FamilyAlert>[_alert(from: guardianUid)];
          await app.pump(tester, size: Size(w, h));
          await _open(tester, 'Meera');
          expect(tester.takeException(), isNull);

          final Rect card = tester.getRect(_cardOf('Meera'));
          expect(card.width, lessThanOrEqualTo(DashboardLayout.maxContentWidth));
          expect(card.center.dx, closeTo(w / 2, 1));
          await tester.pumpWidget(const SizedBox());
        }
      });
    }

    testWidgets('an opened card stops above the docked button, not under it', (tester) async {
      final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
      app.locations.shares['r1'] = _located();
      await app.pump(tester);
      await tester.tap(_nameOf('Meera'));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(_cardOf('Meera')).dy,
          lessThanOrEqualTo(tester.getTopLeft(find.byType(GuardianFloatingButton)).dy));
    });

    testWidgets('scrolled to the end, the last content clears the docked button', (tester) async {
      await _app(<GuardianRelationship>[_nameless()], textScale: 1.6).pump(tester, size: const Size(390, 600));
      await tester.drag(_on(find.byType(SingleChildScrollView)).first, const Offset(0, -3000));
      await tester.pumpAndSettle();
      expect(tester.getBottomLeft(find.byType(ProtectedPersonCard)).dy,
          lessThan(tester.getTopLeft(find.byType(GuardianFloatingButton)).dy));
    });
  });

  testWidgets('on its side, the person and Message are above the docked button', (tester) async {
    // The app's own typeface: the test font is twice as wide and wraps more.
    // Last in this file, because a loaded font stays loaded.
    final FontLoader font = FontLoader(AppTypography.fontFamily);
    for (final String weight in <String>['Regular', 'SemiBold', 'Bold']) {
      font.addFont(rootBundle.load(
          'assets/fonts/atkinson_hyperlegible_next/AtkinsonHyperlegibleNext-$weight.ttf'));
    }
    await font.load();
    for (final bool located in <bool>[true, false]) {
      final FamilyApp app = _app(<GuardianRelationship>[connection('r1')]);
      if (located) app.locations.shares['r1'] = _located();
      await app.pump(tester, size: const Size(852, 393));
      final Rect message = tester.getRect(_on(find.widgetWithText(GuardianButton, 'Message')));
      final Rect docked = tester.getRect(find.byType(GuardianFloatingButton));
      expect(message.bottom <= docked.top + 12 || message.right <= docked.left + 12, isTrue,
          reason: '$message $docked');
      await tester.pumpWidget(const SizedBox());
    }
  });
}
