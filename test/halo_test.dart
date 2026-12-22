import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/constants/guardian_icons.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/focus_ring.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/halo_shell.dart';
import 'package:guardian/features/dashboard/presentation/widgets/page_active.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_floating_button.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_halo.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';

// Phase 8: the Halo is reachable and operable by keyboard and screen reader
// through the same selection path as touch. A tap opens the wheel and leaves it
// open; a hold turns it in one motion.

final AppUser _me = AppUser(
  uid: 'me',
  name: 'Riya',
  email: 'riya@example.com',
  role: AuthRole.user,
  createdAt: DateTime(2026, 1, 1),
  isOnline: true,
);

Widget _app({bool reduceMotion = false, double textScale = 1.0}) => ProviderScope(
      overrides: [
        currentAppUserProvider.overrideWith((ref) async => _me),
        guardianRelationshipsProvider
            .overrideWith((ref) => Stream.value(<GuardianRelationship>[])),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            disableAnimations: reduceMotion,
            textScaler: TextScaler.linear(textScale),
          ),
          child: child!,
        ),
        home: const DashboardScreen(),
      ),
    );

Future<void> _pump(
  WidgetTester tester, {
  double width = 390,
  double height = 844,
  bool reduceMotion = false,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app(reduceMotion: reduceMotion, textScale: textScale));
  await tester.pumpAndSettle();
}

String _activeAsset(WidgetTester tester) =>
    tester.widget<GuardianFloatingButton>(find.byType(GuardianFloatingButton)).outlineAsset;

String? get _focused => FocusManager.instance.primaryFocus?.debugLabel;

Future<void> _key(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyEvent(key);
  await tester.pumpAndSettle();
}

/// Tab forward until the docked Halo button has focus. Home's own controls
/// (Phase 12: "Add family member", "Have an invitation code?") come first in
/// reading order, so the button is no longer necessarily the first stop.
/// Fails if Tab never reaches it.
Future<void> _focusHaloButton(WidgetTester tester) async {
  for (int i = 0; i < 10; i++) {
    await _key(tester, LogicalKeyboardKey.tab);
    if (_focused == 'Guardian navigation') return;
  }
  fail('Tab never reached the Guardian navigation button');
}

/// Tab to the docked button and open the Halo with [activate].
Future<void> _openWithKeyboard(
  WidgetTester tester, {
  LogicalKeyboardKey activate = LogicalKeyboardKey.enter,
}) async {
  await _focusHaloButton(tester);
  expect(_focused, 'Guardian navigation');
  await _key(tester, activate);
  expect(find.byType(GuardianHalo), findsOneWidget);
  expect(_focused, 'GuardianHalo');
}

/// The wheel's target for [item] (not the docked button).
Finder _haloItem(HaloItem item) => find.descendant(
      of: find.byType(GuardianHalo),
      matching: find.byKey(ValueKey<HaloItem>(item)),
    );

final Finder _button = find.byType(GuardianFloatingButton);
final Finder _disc = find.byKey(const ValueKey<String>('halo-disc'));

/// Opens the wheel with a plain tap.
Future<void> _tapOpen(WidgetTester tester) async {
  await tester.tap(_button);
  await tester.pumpAndSettle();
  expect(find.byType(GuardianHalo), findsOneWidget);
}

/// The choice named in the middle of the wheel.
String _chosen(WidgetTester tester) => tester
    .widgetList<Semantics>(find.descendant(
      of: find.byType(GuardianHalo),
      matching: find.byWidgetPredicate((Widget w) => w is Semantics && w.properties.liveRegion == true),
    ))
    .single
    .properties
    .label!;

/// Presses the button and waits just long enough for the wheel.
Future<TestGesture> _hold(WidgetTester tester) async {
  final TestGesture gesture = await tester.startGesture(tester.getCenter(_button));
  await tester.pump(GuardianFloatingButton.holdDelay + const Duration(milliseconds: 5));
  await tester.pump();
  expect(find.byType(GuardianHalo), findsOneWidget);
  return gesture;
}

/// Moves [dx] in small, slow steps.
Future<void> _drag(WidgetTester tester, TestGesture gesture, double dx) async {
  final int steps = dx.abs().round();
  for (int i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(dx / steps, 0));
    await tester.pump(const Duration(milliseconds: 4));
  }
}

SemanticsNode _navNode(WidgetTester tester) =>
    tester.getSemantics(find.bySemanticsLabel('Guardian navigation'));

/// Named custom actions (action overrides such as the tap hint have no label).
Map<String, int> _customActions(SemanticsNode node) => <String, int>{
      for (final int id in node.getSemanticsData().customSemanticsActionIds ?? <int>[])
        if (CustomSemanticsAction.getAction(id)?.label case final String label) label: id,
    };

/// Hints that override standard actions (e.g. "double tap to choose where to go").
Map<SemanticsAction, String> _actionHints(SemanticsNode node) => <SemanticsAction, String>{
      for (final int id in node.getSemanticsData().customSemanticsActionIds ?? <int>[])
        if (CustomSemanticsAction.getAction(id) case CustomSemanticsAction(
          action: final SemanticsAction action,
          hint: final String hint,
        ))
          action: hint,
    };

/// All semantics nodes, flattened.
List<SemanticsData> _allNodes(WidgetTester tester) {
  final List<SemanticsData> out = <SemanticsData>[];
  void visit(SemanticsNode node) {
    out.add(node.getSemanticsData());
    node.visitChildren((SemanticsNode child) {
      visit(child);
      return true;
    });
  }

  visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return out;
}

void main() {
  group('Screen reader: the docked button', () {
    testWidgets('one named button: label, current destination as value, tap '
        'opens the wheel, no image node', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester);

      final SemanticsNode node = _navNode(tester);
      expect(
        node,
        isSemantics(
          label: 'Guardian navigation',
          value: 'Home',
          isButton: true,
          hasTapAction: true,
          hasLongPressAction: false,
          isImage: false,
        ),
      );
      expect(find.bySemanticsLabel('Guardian navigation'), findsOneWidget);
      // No unnamed tap targets (the gesture detector's own actions are
      // excluded), exactly one Halo button, and no image nodes from the glyph.
      // (Home's own buttons are named tap targets too since Phase 12.)
      final List<SemanticsData> tappable = _allNodes(tester)
          .where((SemanticsData d) => d.hasAction(SemanticsAction.tap))
          .toList();
      expect(tappable.where((SemanticsData d) => d.label.isEmpty && d.tooltip.isEmpty), isEmpty);
      expect(tappable.where((SemanticsData d) => d.label == 'Guardian navigation'), hasLength(1));
      expect(_allNodes(tester).where((SemanticsData d) => d.flagsCollection.isImage), isEmpty);
      handle.dispose();
    });

    testWidgets('one named action per destination, in Halo order', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester);

      expect(_customActions(_navNode(tester)).keys.toList(), <String>[
        'Go to Home',
        'Go to Location',
        'Go to Messages',
        'Go to Camera',
        'Go to Alert',
        'Open Settings',
      ]);
      // Tapping opens the wheel, as on touch, and says so.
      expect(_actionHints(_navNode(tester)), <SemanticsAction, String>{
        SemanticsAction.tap: 'choose where to go',
      });
      handle.dispose();
    });

    testWidgets('actions navigate through the same path as the Halo, and tap '
        'opens it', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester);

      final SemanticsOwner owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
      void perform(String action) {
        final SemanticsNode node = _navNode(tester);
        owner.performAction(node.id, SemanticsAction.customAction, _customActions(node)[action]);
      }

      perform('Go to Location');
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.location);
      expect(_navNode(tester), isSemantics(value: 'Location'));

      perform('Go to Alert');
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.alert);

      perform('Open Settings');
      await tester.pumpAndSettle();
      expect(find.text('Log out'), findsOneWidget);
      // Settings is a sheet: the page stays where it was.
      expect(_activeAsset(tester), GuardianIcons.alert);
      Navigator.of(tester.element(find.text('Log out'))).pop();
      await tester.pumpAndSettle();

      owner.performAction(_navNode(tester).id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      // Each destination is a named button, and there is a way out.
      expect(find.bySemanticsLabel('Close'), findsOneWidget);
      final SemanticsNode home = tester.getSemantics(find.bySemanticsLabel('Go to Home'));
      expect(home, isSemantics(isButton: true, hasTapAction: true));
      owner.performAction(home.id, SemanticsAction.tap);
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsNothing);
      expect(_activeAsset(tester), GuardianIcons.home);
      handle.dispose();
    });
  });

  group('Screen reader: the open Halo', () {
    testWidgets('announces only the current choice, once; hides the page behind '
        'and all decorative layers', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester);
      expect(_allNodes(tester).where((SemanticsData d) => d.label.contains('Protected people')),
          isNotEmpty, reason: 'the page is readable while the Halo is closed');
      await _openWithKeyboard(tester);

      final List<SemanticsData> nodes = _allNodes(tester);
      expect(nodes.where((SemanticsData d) => d.label == 'Choose a destination'), hasLength(1));
      final List<SemanticsData> live =
          nodes.where((SemanticsData d) => d.flagsCollection.isLiveRegion).toList();
      expect(live, hasLength(1));
      expect(live.single.label, 'Home');
      expect(nodes.where((SemanticsData d) => d.label == 'Home'), hasLength(1));
      // Every tap target is named, and no glyph is an image node.
      expect(nodes.where((SemanticsData d) => d.flagsCollection.isImage), isEmpty);
      expect(
        nodes.where((SemanticsData d) => d.hasAction(SemanticsAction.tap)).map((SemanticsData d) => d.label),
        unorderedEquals(<String>[
          for (final HaloItemData d in HaloItemData.all) d.actionLabel,
          'Close',
        ]),
      );
      // The page behind is hidden while the Halo is open.
      expect(nodes.where((SemanticsData d) => d.label.contains('No one connected yet')), isEmpty);
      expect(nodes.where((SemanticsData d) => d.label.contains('Protected people')), isEmpty);

      await _key(tester, LogicalKeyboardKey.arrowLeft);
      final List<SemanticsData> after = _allNodes(tester)
          .where((SemanticsData d) => d.flagsCollection.isLiveRegion)
          .toList();
      expect(after.single.label, 'Location');
      handle.dispose();
    });
  });

  group('Keyboard', () {
    testWidgets('Tab reaches the button with a visible focus ring', (tester) async {
      await _pump(tester);
      final Finder ring = find.descendant(
        of: find.ancestor(of: find.byType(GuardianFloatingButton), matching: find.byType(FocusRing)),
        matching: find.byWidgetPredicate(
            (Widget w) => w is CustomPaint && w.foregroundPainter is FocusRingPainter),
      );
      bool ringVisible() =>
          (tester.widget<CustomPaint>(ring).foregroundPainter! as FocusRingPainter).visible;

      expect(ringVisible(), isFalse);
      await _focusHaloButton(tester);
      expect(_focused, 'Guardian navigation');
      expect(ringVisible(), isTrue);
      expect(tester.takeException(), isNull);
    });

    for (final LogicalKeyboardKey activate in <LogicalKeyboardKey>[
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.space,
    ]) {
      testWidgets('${activate.keyLabel}: opens the Halo, Left previews, '
          '${activate.keyLabel} selects, focus returns to the button', (tester) async {
        await _pump(tester);
        await _openWithKeyboard(tester, activate: activate);

        await _key(tester, LogicalKeyboardKey.arrowLeft);
        expect(find.descendant(of: find.byType(GuardianHalo), matching: find.text('Location')), findsWidgets);
        expect(_chosen(tester), 'Location');

        await _key(tester, activate);
        expect(find.byType(GuardianHalo), findsNothing);
        expect(_activeAsset(tester), GuardianIcons.location);
        expect(_focused, 'Guardian navigation');
      });
    }

    testWidgets('arrows reach every destination, each bringing the icon on '
        'its own side to the top, and wrap around', (tester) async {
      await _pump(tester);
      final List<HaloItemData> items = HaloItemData.all;

      // The next destination sits to the left of the top, so Left walks the
      // ring in order and wraps back to Home.
      await _openWithKeyboard(tester);
      for (int k = 1; k <= items.length; k++) {
        await _key(tester, LogicalKeyboardKey.arrowLeft);
        expect(_chosen(tester), items[k % items.length].label, reason: 'step $k');
      }
      // Right from Home wraps to Settings, as dragging right does.
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(_chosen(tester), 'Settings');
      await _key(tester, LogicalKeyboardKey.enter);

      expect(find.text('Log out'), findsOneWidget);
      expect(_activeAsset(tester), GuardianIcons.home, reason: 'Settings is a sheet');
    });

    testWidgets('repeated steps land exactly on a slot (the chosen glyph is '
        'centred)', (tester) async {
      await _pump(tester);
      await _openWithKeyboard(tester);
      for (int i = 0; i < 3; i++) {
        await _key(tester, LogicalKeyboardKey.arrowLeft);
      }
      await _key(tester, LogicalKeyboardKey.arrowRight);
      // Home → Location → Messages → Camera → Messages.
      expect(tester.getCenter(_haloItem(HaloItem.messages)).dx, closeTo(390 / 2, 0.5));
    });

    for (final LogicalKeyboardKey close in <LogicalKeyboardKey>[
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.tab,
    ]) {
      testWidgets('${close.keyLabel} closes without navigating; the page behind '
          'reverts and focus returns (no trap)', (tester) async {
        await _pump(tester);
        await _openWithKeyboard(tester);
        await _key(tester, LogicalKeyboardKey.arrowLeft);
        await _key(tester, close);

        expect(find.byType(GuardianHalo), findsNothing);
        expect(_activeAsset(tester), GuardianIcons.home);
        expect(_focused, 'Guardian navigation');
      });
    }
  });

  group('Tap', () {
    testWidgets('a tap opens the wheel and leaves it open; an icon goes there', (tester) async {
      await _pump(tester);
      await _tapOpen(tester);
      await tester.pump(const Duration(seconds: 5));
      expect(find.byType(GuardianHalo), findsOneWidget);

      await tester.tap(_haloItem(HaloItem.messages));
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsNothing);
      expect(_activeAsset(tester), GuardianIcons.messages);
    });

    for (final (double w, double h) in <(double, double)>[(320, 568), (390, 844), (568, 320), (1280, 900)]) {
      testWidgets('${w.toInt()}x${h.toInt()}: every destination is a full target on screen, '
          'and one tap away from any page', (tester) async {
        await _pump(tester, width: w, height: h);
        for (final HaloItem from in <HaloItem>[HaloItem.home, HaloItem.alert]) {
          tester.state<HaloShellState>(find.byType(HaloShell)).goTo(from);
          await tester.pumpAndSettle();
          await _tapOpen(tester);
          final List<Rect> targets = <Rect>[
            for (final HaloItemData d in HaloItemData.all) tester.getRect(_haloItem(d.item)),
          ];
          for (final Rect r in targets) {
            expect(r.shortestSide, greaterThanOrEqualTo(48));
            expect((Offset.zero & Size(w, h)).expandToInclude(r), Offset.zero & Size(w, h));
            expect(targets.where((Rect o) => o != r && o.overlaps(r.deflate(1))), isEmpty);
          }
          await tester.tap(_haloItem(HaloItem.home));
          await tester.pumpAndSettle();
          expect(_activeAsset(tester), GuardianIcons.home);
        }
      });
    }

    testWidgets('tapping outside closes without navigating; a near miss on the '
        'wheel does not', (tester) async {
      await _pump(tester);
      await _tapOpen(tester);
      await tester.tapAt(tester.getRect(_disc).center + const Offset(0, 40));
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsOneWidget);

      await tester.tapAt(const Offset(40, 40));
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsNothing);
      expect(_activeAsset(tester), GuardianIcons.home);
    });

    testWidgets('a double tap on the button opens the wheel, not the icon that '
        'appears there', (tester) async {
      await _pump(tester);
      final Offset at = tester.getCenter(_button);
      await tester.tapAt(at);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(at);
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsOneWidget);
      expect(_activeAsset(tester), GuardianIcons.home);
    });

    testWidgets('an open wheel can be turned from any side and released; its rim '
        'follows the finger', (tester) async {
      for (final (Offset start, Offset step) in <(Offset, Offset)>[
        (const Offset(0, 110), const Offset(-1, 0)), // bottom, moving left
        (const Offset(0, -110), const Offset(1, 0)), // top, moving right
        (const Offset(-125, 0), const Offset(0, -1)), // left side, moving up
      ]) {
        await _pump(tester);
        await _tapOpen(tester);
        final TestGesture g = await tester.startGesture(tester.getRect(_disc).center + start);
        for (int i = 0; i < 60; i++) {
          await g.moveBy(step);
          await tester.pump(const Duration(milliseconds: 4));
        }
        expect(_chosen(tester), 'Location', reason: '$start');
        await g.up();
        await tester.pumpAndSettle();
        expect(find.byType(GuardianHalo), findsNothing);
        expect(_activeAsset(tester), GuardianIcons.location, reason: '$start');
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('following the rim all the way round keeps turning the same way', (tester) async {
      for (final (int direction, List<String> order) in <(int, List<String>)>[
        (1, <String>['Location', 'Messages', 'Camera', 'Alert', 'Settings', 'Home']),
        (-1, <String>['Settings', 'Alert', 'Camera', 'Messages', 'Location', 'Home']),
      ]) {
        await _pump(tester);
        await _tapOpen(tester);
        final Offset center = tester.getRect(_disc).center;
        Offset rim(int degrees) => center + Offset.fromDirection((90 + direction * degrees) * math.pi / 180, 118);
        final TestGesture g = await tester.startGesture(rim(0));
        final List<String> seen = <String>['Home'];
        for (int degrees = 2; degrees <= 180; degrees += 2) {
          await g.moveTo(rim(degrees));
          await tester.pump(const Duration(milliseconds: 4));
          if (_chosen(tester) != seen.last) seen.add(_chosen(tester));
        }
        expect(seen.skip(1).take(6), order, reason: 'direction $direction');
        await g.up();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox());
      }
    });

    testWidgets('one mouse wheel notch is one destination, either way, and chooses nothing yet',
        (tester) async {
      await _pump(tester);
      await _tapOpen(tester);
      final TestPointer mouse = TestPointer(1, PointerDeviceKind.mouse)
        ..hover(tester.getRect(_disc).center);
      for (final (double dy, String label) in <(double, String)>[
        (100, 'Location'), (100, 'Messages'), (-100, 'Location'), (15, 'Location'), (15, 'Location'), (15, 'Messages'),
      ]) {
        await tester.sendEventToBinding(mouse.scroll(Offset(0, dy)));
        await tester.pumpAndSettle();
        expect(_chosen(tester), label);
      }
      expect(_activeAsset(tester), GuardianIcons.home);
      expect(find.byType(GuardianHalo), findsOneWidget);
    });

    testWidgets('Escape and the system back button close it', (tester) async {
      await _pump(tester);
      await _tapOpen(tester);
      await _key(tester, LogicalKeyboardKey.escape);
      expect(find.byType(GuardianHalo), findsNothing);

      await _tapOpen(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsNothing);
      expect(find.byType(DashboardScreen), findsOneWidget);
    });

    testWidgets('the on-screen keyboard closes the wheel for good', (tester) async {
      await _pump(tester);
      await _tapOpen(tester);
      tester.view.viewInsets = const FakeViewPadding(bottom: 300);
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsNothing);
      expect(_button, findsNothing);
      tester.view.resetViewInsets();
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsNothing);
      expect(_button.hitTestable(), findsOneWidget);
    });
  });

  group('Hold, drag, release', () {
    testWidgets('opens within 200ms without taking keyboard focus', (tester) async {
      await _pump(tester);
      final TestGesture gesture = await tester.startGesture(tester.getCenter(_button));
      await tester.pump(const Duration(milliseconds: 199));
      await tester.pump();
      expect(find.byType(GuardianHalo), findsOneWidget);
      expect(_focused, isNot('GuardianHalo'));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('a hold can follow the rim too, up the side and over the top', (tester) async {
      await _pump(tester);
      final TestGesture g = await _hold(tester);
      await tester.pump(const Duration(milliseconds: 250)); // Fully open.
      final Offset center = tester.getRect(_disc).center;
      final Offset start = tester.getCenter(_button);
      final List<String> seen = <String>['Home'];
      for (int degrees = 2; degrees <= 200; degrees += 2) {
        await g.moveTo(center + Offset.fromDirection((90 + degrees) * math.pi / 180, (start - center).distance));
        await tester.pump(const Duration(milliseconds: 4));
        if (_chosen(tester) != seen.last) seen.add(_chosen(tester));
      }
      expect(seen.take(7), <String>['Home', 'Location', 'Messages', 'Camera', 'Alert', 'Settings', 'Home']);
      await g.up();
      await tester.pumpAndSettle();
    });

    testWidgets('one step is 56px of travel, either way', (tester) async {
      await _pump(tester);
      for (final (double dx, String icon) in <(double, String)>[
        (-GuardianHalo.stepTravel, GuardianIcons.location),
        (GuardianHalo.stepTravel, GuardianIcons.home), // back from Location
        (-2 * GuardianHalo.stepTravel, GuardianIcons.messages),
      ]) {
        final TestGesture g = await _hold(tester);
        await _drag(tester, g, dx);
        await g.up();
        await tester.pumpAndSettle();
        expect(find.byType(GuardianHalo), findsNothing);
        expect(_activeAsset(tester), icon);
      }
    });

    testWidgets('320px: every destination is reachable without leaving the screen',
        (tester) async {
      await _pump(tester, width: 320, height: 568);
      for (final (int steps, String label) in <(int, String)>[
        (-1, 'Location'), (-2, 'Messages'), (-3, 'Camera'), (3, 'Camera'), (2, 'Alert'), (1, 'Settings'),
      ]) {
        final TestGesture g = await _hold(tester);
        // The far side needs no more than the edge of the screen.
        await _drag(tester, g, (steps * GuardianHalo.stepTravel).clamp(-156.0, 156.0));
        expect(_chosen(tester), label);
        await _drag(tester, g, -(steps * GuardianHalo.stepTravel).clamp(-156.0, 156.0));
        await g.up();
        await tester.pumpAndSettle();
        expect(_activeAsset(tester), GuardianIcons.home);
      }
    });

    testWidgets('a thumb resting on the halfway point does not flicker', (tester) async {
      await _pump(tester);
      final TestGesture g = await _hold(tester);
      await _drag(tester, g, -40);
      expect(_chosen(tester), 'Location');
      // Halfway is 28px. Trembling across it changes nothing...
      await _drag(tester, g, 15);
      expect(_chosen(tester), 'Location');
      await _drag(tester, g, -5);
      await _drag(tester, g, 5);
      expect(_chosen(tester), 'Location');
      // ...going clearly past it does.
      await _drag(tester, g, 10);
      expect(_chosen(tester), 'Home');
      await g.up();
      await tester.pumpAndSettle();
    });

    testWidgets('holding without turning is the same as a tap: it stays open', (tester) async {
      await _pump(tester);
      final TestGesture g = await _hold(tester);
      await _drag(tester, g, -6);
      await g.up();
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsOneWidget);
      await tester.tap(_haloItem(HaloItem.camera));
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.camera);
    });

    testWidgets('a quick swipe that sets off before the hold still counts, all of it',
        (tester) async {
      await _pump(tester);
      final TestGesture g = await tester.startGesture(tester.getCenter(_button));
      await g.moveBy(const Offset(-40, 0));
      await g.moveBy(const Offset(-20, 0));
      await g.up(); // Before the wheel has drawn a frame.
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsNothing);
      expect(_activeAsset(tester), GuardianIcons.location);
    });

    testWidgets('the docked button keeps its 92x92 target on Android and Windows',
        (tester) async {
      await _pump(tester);
      for (final TargetPlatform platform in <TargetPlatform>[
        TargetPlatform.android,
        TargetPlatform.windows,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        await tester.pumpAndSettle();
        expect(tester.getSize(_button), const Size(92, 92));
      }
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('Speed', () {
    testWidgets('the wheel grows out of the button in 200ms and does not replay on '
        'rebuilds', (tester) async {
      await _pump(tester);
      final Offset button = tester.getCenter(_button);
      await tester.tap(_button);
      await tester.pump();
      expect(tester.getRect(_disc), Rect.fromCircle(center: button, radius: 35));
      expect(tester.getCenter(_haloItem(HaloItem.home)), button);

      await tester.pump(const Duration(milliseconds: 100));
      final double before = tester.getSize(_disc).width;
      await tester.pumpWidget(_app(textScale: 1.1));
      expect(tester.getSize(_disc).width, greaterThanOrEqualTo(before));
      await tester.pump(const Duration(milliseconds: 100));
      expect(tester.getSize(_disc).width, 320);
    });

    testWidgets('a choice takes effect at once and the wheel is gone in 200ms', (tester) async {
      await _pump(tester);
      await _tapOpen(tester);
      await tester.tap(_haloItem(HaloItem.location));
      await tester.pump();
      expect(_activeAsset(tester), GuardianIcons.location);
      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(find.byType(GuardianHalo), findsNothing);
    });

    testWidgets('Settings opens on the next frame', (tester) async {
      await _pump(tester);
      await _tapOpen(tester);
      await tester.tap(_haloItem(HaloItem.settings));
      await tester.pump();
      expect(find.text('Log out'), findsOneWidget);
      await tester.pumpAndSettle();
    });

    testWidgets('the wheel can be opened again while it is still closing', (tester) async {
      await _pump(tester);
      await _tapOpen(tester);
      await tester.tap(_haloItem(HaloItem.location));
      await tester.pump(const Duration(milliseconds: 40));
      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsOneWidget);
      expect(_chosen(tester), 'Location');
    });
  });

  group('HaloShell', () {
    Widget shell(Map<HaloItem, Widget> pages) =>
        MaterialApp(theme: AppTheme.dark(), home: HaloShell(pages: pages));

    testWidgets('a page can send the person to another destination, and only the '
        'page they are on is active', (tester) async {
      final Map<HaloItem, bool> active = <HaloItem, bool>{};
      Widget page(HaloItem item, HaloItem to) => Builder(builder: (BuildContext context) {
            active[item] = PageActive.of(context);
            return Center(
              child: TextButton(
                onPressed: () => HaloShell.of(context).goTo(to),
                child: Text('From ${item.name}'),
              ),
            );
          });
      await tester.pumpWidget(shell(<HaloItem, Widget>{
        HaloItem.home: page(HaloItem.home, HaloItem.messages),
        HaloItem.messages: page(HaloItem.messages, HaloItem.home),
      }));
      expect(active, <HaloItem, bool>{HaloItem.home: true, HaloItem.messages: false});

      await tester.tap(find.text('From home'));
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.messages);
      expect(active, <HaloItem, bool>{HaloItem.home: false, HaloItem.messages: true});

      // Previewing another page, or just opening the wheel, isn't being there.
      await _tapOpen(tester);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(active.values, everyElement(isFalse));
    });

    testWidgets('new messages are counted on the button and on Messages, and said', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      Widget unread(int count) => MaterialApp(
            theme: AppTheme.dark(),
            home: HaloShell(
              unread: count,
              pages: const <HaloItem, Widget>{HaloItem.home: SizedBox(), HaloItem.messages: SizedBox()},
            ),
          );
      await tester.pumpWidget(unread(0));
      expect(find.byType(UnreadBadge), findsNothing);

      await tester.pumpWidget(unread(2));
      expect(find.descendant(of: _button, matching: find.text('2')), findsOneWidget);
      expect(_navNode(tester), isSemantics(value: 'Home, 2 new messages'));
      expect(tester.getSize(find.byType(UnreadBadge)).height, 24);

      await _tapOpen(tester);
      expect(find.descendant(of: _haloItem(HaloItem.messages), matching: find.text('2')), findsOneWidget);
      expect(find.descendant(of: _haloItem(HaloItem.home), matching: find.byType(UnreadBadge)), findsNothing);
      expect(find.bySemanticsLabel('Go to Messages, 2 new messages'), findsOneWidget);
      handle.dispose();
    });

    testWidgets('destinations without a page are left off the wheel', (tester) async {
      await tester.pumpWidget(shell(const <HaloItem, Widget>{
        HaloItem.home: SizedBox(),
        HaloItem.messages: SizedBox(),
      }));
      await _tapOpen(tester);
      expect(_haloItem(HaloItem.messages), findsOneWidget);
      expect(_haloItem(HaloItem.settings), findsOneWidget);
      expect(_haloItem(HaloItem.camera), findsNothing);
    });
  });

  group('Reduced motion', () {
    testWidgets('the wheel is complete on the first frame', (tester) async {
      await _pump(tester, reduceMotion: true);
      await _focusHaloButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(tester.getSize(_disc).width, 320);
      expect(tester.hasRunningAnimations, isFalse);
    });

    testWidgets('keyboard steps and selection are instant; the page change is '
        'instant', (tester) async {
      await _pump(tester, reduceMotion: true);
      await _focusHaloButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pump();
      expect(tester.getCenter(_haloItem(HaloItem.location)).dx, closeTo(390 / 2, 0.5));

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(); // snap + exit complete
      await tester.pump(); // commit
      expect(find.byType(GuardianHalo), findsNothing);
      expect(_activeAsset(tester), GuardianIcons.location);
    });

    testWidgets('touch drag still selects (the gesture is not removed)', (tester) async {
      await _pump(tester, reduceMotion: true);
      final TestGesture gesture = await _hold(tester);
      await _drag(tester, gesture, -GuardianHalo.stepTravel);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.location);
    });
  });

  group('Responsive and large text', () {
    for (final (double w, double h) in <(double, double)>[(320, 640), (390, 844)]) {
      for (final double scale in <double>[1.6, 2.0]) {
        testWidgets('${w.toInt()}px ${scale}x: Halo usable by keyboard; label and '
            'choice on screen', (tester) async {
          await _pump(tester, width: w, height: h, textScale: scale);
          await _openWithKeyboard(tester);
          expect(tester.takeException(), isNull);

          final Rect label = tester.getRect(find
              .descendant(of: find.byType(GuardianHalo), matching: find.text('Home'))
              .first);
          expect(label.left, greaterThanOrEqualTo(0));
          expect(label.right, lessThanOrEqualTo(w));
          final Rect icon = tester.getRect(_haloItem(HaloItem.home));
          expect(icon.top, greaterThanOrEqualTo(0));

          await _key(tester, LogicalKeyboardKey.arrowLeft);
          await _key(tester, LogicalKeyboardKey.enter);
          expect(_activeAsset(tester), GuardianIcons.location);
        });
      }
    }

    for (final double w in <double>[480, 1280, 1920]) {
      testWidgets('Windows ${w.toInt()}px: button centred; Halo centred and '
          'operable', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        await _pump(tester, width: w, height: 900);
        expect(tester.getCenter(find.byType(GuardianFloatingButton)).dx, closeTo(w / 2, 0.5));

        await _openWithKeyboard(tester);
        expect(tester.takeException(), isNull);
        expect(tester.getCenter(_haloItem(HaloItem.home)).dx, closeTo(w / 2, 0.5));
        await _key(tester, LogicalKeyboardKey.arrowRight);
        await _key(tester, LogicalKeyboardKey.enter);
        expect(find.text('Log out'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });
}
