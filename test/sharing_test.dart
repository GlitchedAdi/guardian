// What someone shares: the sentence every screen uses, and the one screen
// with the switches.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/battery/battery.dart';
import 'package:guardian/features/battery/presentation/battery_control.dart';
import 'package:guardian/features/dashboard/presentation/widgets/_settings_bottom_sheet.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/connection_screen.dart';
import 'package:guardian/features/family/services/confirmed_write.dart';
import 'package:guardian/features/location/models/location_models.dart';
import 'package:guardian/features/location/presentation/protected_location_control.dart';
import 'package:guardian/features/protected/presentation/pages/protected_home_page.dart';
import 'package:guardian/features/sharing/presentation/sharing_screen.dart';
import 'package:guardian/features/sharing/sharing.dart';

import 'support/family_app.dart';
import 'support/family_fakes.dart';
import 'support/location_fakes.dart';
import 'support/protected_app.dart';

Finder get _location => find.widgetWithText(SwitchListTile, 'Location sharing');
Finder get _battery => find.widgetWithText(SwitchListTile, 'Battery sharing');

bool _on(WidgetTester tester, Finder tile) => tester.widget<SwitchListTile>(tile).value;

/// The pulse on the only guardian's avatar: null until there is something to
/// confirm.
Object? _pulse(WidgetTester tester) => tester
    .widget<SuccessPulse>(find
        .ancestor(
          of: onPage(SharingScreen, find.byType(PersonAvatar)),
          matching: find.byType(SuccessPulse),
        )
        .first)
    .trigger;

Future<void> _tap(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

void main() {
  final List<GuardianRelationship> two = <GuardianRelationship>[
    connection('r1'),
    connection('r2', guardianName: 'Kavya'),
  ];

  test('the sentence: what is on, what is still turning off, and what is not known', () {
    const Set<SharedThing> location = <SharedThing>{SharedThing.location};
    const Set<SharedThing> battery = <SharedThing>{SharedThing.battery};
    expect(const SharingNow().line, isNull);
    expect(const SharingNow(loading: true).line, isNull);
    expect(const SharingNow(on: location).line, 'Sharing location');
    expect(SharingNow(on: SharedThing.values.toSet()).line, 'Sharing location, battery and a photo');
    expect(const SharingNow(stopping: location).line, 'Turning off location');
    expect(const SharingNow(on: battery, stopping: location).line, 'Sharing battery. Turning off location');
    expect(const SharingNow(on: location, onlyWith: 'Kavya').line, 'Sharing location with Kavya');
    expect(const SharingNow(locationPaused: true).line, 'Location paused');
    expect(const SharingNow(on: battery, locationPaused: true, onlyWith: 'Kavya').line,
        'Sharing battery with Kavya. Location paused');
    expect(const SharingNow(unknown: true).line, 'Couldn\'t check what you\'re sharing');
    expect(const SharingNow(on: location, unknown: true).line, 'Sharing location. Couldn\'t check the rest');
  });

  group('Home and Sharing agree', () {
    testWidgets('turning off is said until the server confirms it', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      app.battery.shares['r1'] = const BatteryShare();
      await app.pump(tester);
      app.battery.failWith = WriteFailure.unconfirmed;
      await _tap(tester, _battery);
      // Firestore already shows it as off on this device.
      app.battery.push(() => app.battery.shares['r1'] = null);
      await tester.pumpAndSettle();
      expect(find.text('Turning off battery'), findsOneWidget);
      app.router.goNamed('protected');
      await tester.pumpAndSettle();
      expect(onPage(ProtectedHomePage, find.byTooltip('Turning off battery')), findsOneWidget);
      app.battery.settleLate!();
      await tester.pumpAndSettle();
      expect(onPage(ProtectedHomePage, find.byTooltip(RegExp('battery'))), findsNothing);
    });

    testWidgets('with several guardians, home names the only one who sees anything', (tester) async {
      final ProtectedApp app = ProtectedApp(connections: two);
      app.battery.shares['r2'] = const BatteryShare();
      await app.pump(tester);
      expect(onPage(ProtectedHomePage, find.byTooltip('Sharing battery with Kavya')), findsOneWidget);
      app.battery.push(() => app.battery.shares['r1'] = const BatteryShare());
      await tester.pumpAndSettle();
      expect(onPage(ProtectedHomePage, find.byTooltip('Sharing battery')), findsOneWidget);
    });
  });

  group('Sharing screen', () {
    testWidgets('one tap from Settings, and Back returns there', (tester) async {
      await ProtectedApp().pump(tester);
      await ProtectedApp.openSettings(tester);
      await tester.tap(find.text('Sharing'));
      await tester.pumpAndSettle();
      expect(find.byType(SharingScreen), findsOneWidget);
      expect(_location.hitTestable(), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(SharingScreen), findsNothing);
      expect(find.byType(BottomSheet), findsOneWidget);
    });

    testWidgets('says who, what they see, and asks for consent in full where it is given', (tester) async {
      await ProtectedApp(at: '/sharing').pump(tester);
      expect(find.text('Arjun'), findsOneWidget);
      expect(find.text('Nothing is shared'), findsOneWidget);
      expect(find.text(ProtectedLocationControl.explanation('Arjun')), findsOneWidget);
      expect(find.text(BatteryControl.explanation('Arjun')), findsOneWidget);
      expect(find.text(SharingScreen.alwaysVisible('Arjun')), findsOneWidget);
      expect(_on(tester, _location), isFalse);
      expect(_on(tester, _battery), isFalse);
      await _tap(tester, find.text('Manage or end connection'));
      expect(find.byType(ConnectionScreen), findsOneWidget);
    });

    testWidgets('battery: what it means is said until it is on, then only its state', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      await app.pump(tester);
      expect(find.text('Off. Arjun can\'t see your battery level.'), findsOneWidget);
      await _tap(tester, _battery);
      expect(find.text(BatteryControl.explanation('Arjun')), findsNothing);
      expect(find.textContaining('On. '), findsOneWidget);
      await _tap(tester, _battery);
      expect(find.text(BatteryControl.explanation('Arjun')), findsOneWidget);
    });

    testWidgets('opened for one of several guardians, theirs is open', (tester) async {
      final ProtectedApp app = ProtectedApp(connections: two);
      await app.pump(tester);
      Navigator.of(tester.element(find.byType(Scaffold).first))
          .push(MaterialPageRoute<void>(builder: (_) => const SharingScreen(openWith: 'r2')));
      await tester.pumpAndSettle();
      expect(find.text(SharingScreen.alwaysVisible('Kavya')), findsOneWidget);
      expect(find.text(SharingScreen.alwaysVisible('Arjun')), findsNothing);
    });

    testWidgets('battery: pulses once the server confirms, never before or on failure', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      await app.pump(tester);
      app.battery.failWith = WriteFailure.refused;
      await _tap(tester, _battery);
      expect(find.textContaining('Couldn\'t confirm the change'), findsOneWidget);
      expect(_pulse(tester), isNull);

      app.battery
        ..failWith = null
        ..gate = Completer<void>();
      await tester.tap(_battery);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_pulse(tester), isNull);
      app.battery.gate!.complete();
      await tester.pumpAndSettle();
      expect(_pulse(tester), 1);
      expect(_on(tester, _battery), isTrue);

      app.battery.gate = null;
      await _tap(tester, _battery);
      expect(_on(tester, _battery), isFalse);
      expect(_pulse(tester), 1, reason: 'turning off is quiet');
    });

    testWidgets('location: pulses once the server has it, not when this device does', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      await app.pump(tester);
      // What Firestore shows before the server has answered: no server time.
      app.locations.push(() => app.locations.shares['r1'] = const ProtectedPersonLocationShare());
      await tester.pumpAndSettle();
      expect(_pulse(tester), isNull);
      app.locations.push(
          () => app.locations.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026)));
      await tester.pumpAndSettle();
      expect(_pulse(tester), 1);
    });

    testWidgets('location: "paused" is not claimed before the server confirms it', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      app.locations.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      await app.pump(tester);
      app.locations.failWith = LocationFailure.network;
      await _tap(tester, _location);
      app.locations.push(
          () => app.locations.shares['r1'] = FakeLocationRepository.pausedShare(app.locations.shares['r1']));
      await tester.pumpAndSettle();
      expect(find.text('Turning off location'), findsOneWidget);
      expect(find.textContaining('Pausing. '), findsOneWidget);
      expect(find.textContaining('Paused.'), findsNothing);
      app.locations.push(() => app.locations.shares['r1'] =
          FakeLocationRepository.pausedShare(app.locations.shares['r1'], at: DateTime.now()));
      await tester.pumpAndSettle();
      expect(find.text('Location paused'), findsOneWidget);
      expect(find.textContaining('Paused. Arjun can'), findsOneWidget);
      expect(find.textContaining('Couldn\'t'), findsNothing);

      // Home still says it: the last location can be seen.
      app.router.goNamed('protected');
      await tester.pumpAndSettle();
      expect(onPage(ProtectedHomePage, find.byTooltip('Location paused')), findsOneWidget);
    });

    testWidgets('location: resuming pulses once the server confirms it', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      app.locations.shares['r1'] = FakeLocationRepository.pausedShare(null, at: DateTime(2026));
      await app.pump(tester);
      app.locations.gate = Completer<void>();
      await tester.ensureVisible(_location);
      await tester.tap(_location);
      await tester.pump(const Duration(milliseconds: 50));
      expect(_pulse(tester), isNull);
      app.locations.gate!.complete();
      await tester.pumpAndSettle();
      expect(app.locations.calls.first, 'resume:r1');
      expect(_pulse(tester), 1);
      expect(_on(tester, _location), isTrue);
    });

    testWidgets('location: "removed" is not claimed before the server confirms it', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      app.locations.shares['r1'] = FakeLocationRepository.pausedShare(null, at: DateTime(2026));
      await app.pump(tester);
      app.locations.failWith = LocationFailure.network;
      await _tap(tester, find.text('Remove my last location'));
      app.locations.push(() => app.locations.shares['r1'] = null);
      await tester.pumpAndSettle();
      expect(find.text('Turning off location'), findsOneWidget);
      expect(find.textContaining('can\'t see your location'), findsNothing);
      app.locations.settleLate!();
      await tester.pumpAndSettle();
      expect(find.textContaining('can\'t see your location'), findsOneWidget);
      expect(find.text('Nothing is shared'), findsOneWidget);
    });

    testWidgets('location already on: opening the screen is not news', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      app.locations.shares['r1'] = ProtectedPersonLocationShare(enabledAt: DateTime(2026));
      await app.pump(tester);
      expect(_pulse(tester), isNull);
      expect(_on(tester, _location), isTrue);
    });

    testWidgets('several guardians: one open at a time, and each switch is theirs alone', (tester) async {
      final ProtectedApp app = ProtectedApp(connections: two, at: '/sharing');
      await app.pump(tester);
      expect(_battery, findsNothing);
      await _tap(tester, find.text('Kavya'));
      expect(_battery, findsOneWidget);
      await _tap(tester, _battery);
      expect(app.battery.calls.first, 'enable:r2');
      expect(app.battery.calls.where((String c) => c.contains('r1')), isEmpty);
      expect(find.text('Sharing battery'), findsOneWidget);
      expect(find.text('Nothing is shared'), findsOneWidget);
      await _tap(tester, find.text('Arjun'));
      expect(find.text(SharingScreen.alwaysVisible('Arjun')), findsOneWidget);
      expect(find.text(SharingScreen.alwaysVisible('Kavya')), findsNothing);
    });

    testWidgets('the photo a guardian has can be taken back here', (tester) async {
      final ProtectedApp app = ProtectedApp(at: '/sharing');
      app.photos.latest['r1'] = tinyPhoto();
      await app.pump(tester);
      expect(find.text('Sharing a photo'), findsOneWidget);
      await _tap(tester, find.text('Remove this photo'));
      expect(app.photos.calls, <String>['remove:r1']);
      expect(find.text('Nothing is shared'), findsOneWidget);
    });

    testWidgets('someone who protects others shares their own location here', (tester) async {
      final ProtectedApp app = ProtectedApp(asGuardian: true, at: '/sharing');
      await app.pump(tester);
      expect(_location, findsNothing);
      await _tap(tester, find.text('Share my location'));
      expect(app.locations.calls, <String>['share:r1']);
    });

    testWidgets('no connections: says so', (tester) async {
      await ProtectedApp(connections: <GuardianRelationship>[], at: '/sharing').pump(tester);
      expect(find.text('You\'re not sharing anything'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('each switch is read with its explanation and state', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await ProtectedApp(at: '/sharing').pump(tester);
      final SemanticsNode node = tester.getSemantics(_battery);
      expect(node.label, contains(BatteryControl.explanation('Arjun')));
      expect(node, isSemantics(hasToggledState: true, isToggled: false));
      handle.dispose();
    });

    for (final (String name, Size size, double scale) in <(String, Size, double)>[
      ('320x568, 2x', const Size(320, 568), 2),
      ('landscape', const Size(852, 393), 1),
      ('desktop', const Size(1280, 800), 1),
    ]) {
      testWidgets('$name: no overflow, every control reachable', (tester) async {
        final ProtectedApp app = ProtectedApp(
          connections: two, alsoProtects: connection('r9', protectedName: 'Kabir'), at: '/sharing', textScale: scale);
        app.photos.latest['r1'] = tinyPhoto();
        await app.pump(tester, size: size);
        await _tap(tester, find.text('Arjun'));
        expect(tester.takeException(), isNull);
        for (final Finder f in <Finder>[
          // The whole row is taller than a small screen with large text.
          find.descendant(of: _location, matching: find.byType(Switch)),
          find.descendant(of: _battery, matching: find.byType(Switch)),
          find.text('Remove this photo'), find.text('Manage or end connection'),
          find.text('Share my location'),
        ]) {
          await tester.ensureVisible(f);
          await tester.pumpAndSettle();
          expect(f.hitTestable(), findsOneWidget, reason: '$f');
        }
        expect(tester.getSize(_battery).height, greaterThanOrEqualTo(48));
      });
    }
  });

  testWidgets('Settings for a guardian offers sharing where they are', (tester) async {
    await ProtectedApp(asGuardian: true).pump(tester);
    showSettingsSheet(tester.element(find.byType(Scaffold).first));
    await tester.pumpAndSettle();
    expect(find.text('Share where you are'), findsOneWidget);
  });
}
