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
import 'package:guardian/core/widgets/guardian_icon.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_floating_button.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_halo.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';

// Phase 8: the Halo is reachable and operable by keyboard and screen reader
// through the same selection path as touch; The Rise plays once per opening.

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

/// The Halo's icon for [asset] (not the docked button's).
Finder _haloIcon(String asset) => find.descendant(
      of: find.byType(GuardianHalo),
      matching: find.byWidgetPredicate((Widget w) => w is GuardianIcon && w.outlineAsset == asset),
    );

/// Distance of an icon's 60px slot bottom from the bottom of the screen.
double _slotBottom(WidgetTester tester, Finder icon, double screenHeight) =>
    screenHeight - (tester.getCenter(icon).dy + 30);

// Rise geometry (see GuardianHalo): from the docked button's glyph slot to
// the preview circle.
const double _riseFrom = 32.0 + 92.0 / 2 - 60.0 / 2;
const double _riseTo = 238.0;

SemanticsNode _navNode(WidgetTester tester) =>
    tester.getSemantics(find.bySemanticsLabel('Guardian navigation'));

/// Named custom actions (action overrides such as the tap hint have no label).
Map<String, int> _customActions(SemanticsNode node) => <String, int>{
      for (final int id in node.getSemanticsData().customSemanticsActionIds ?? <int>[])
        if (CustomSemanticsAction.getAction(id)?.label case final String label) label: id,
    };

/// Hints that override standard actions (e.g. "double tap to go to Home").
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
        'returns Home, no image node', (tester) async {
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
        'Go to Live Location',
        'Go to Messages',
        'Go to Camera',
        'Go to Alert',
        'Open Settings',
      ]);
      // Tapping returns Home, as on touch, and says so.
      expect(_actionHints(_navNode(tester)), <SemanticsAction, String>{
        SemanticsAction.tap: 'go to Home',
      });
      handle.dispose();
    });

    testWidgets('actions navigate through the same path as the Halo, and tap '
        'returns Home', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _pump(tester);

      final SemanticsOwner owner = tester.binding.renderViews.first.owner!.semanticsOwner!;
      void perform(String action) {
        final SemanticsNode node = _navNode(tester);
        owner.performAction(node.id, SemanticsAction.customAction, _customActions(node)[action]);
      }

      perform('Go to Live Location');
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.location);
      expect(_navNode(tester), isSemantics(value: 'Live Location'));

      perform('Go to Alert');
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.alert);

      perform('Open Settings');
      await tester.pumpAndSettle();
      expect(find.text('Logout'), findsOneWidget);
      // Settings is a sheet: the page stays where it was.
      expect(_activeAsset(tester), GuardianIcons.alert);
      Navigator.of(tester.element(find.text('Logout'))).pop();
      await tester.pumpAndSettle();

      owner.performAction(_navNode(tester).id, SemanticsAction.tap);
      await tester.pumpAndSettle();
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
      // Decorative: no image nodes, no unnamed scrim action.
      expect(nodes.where((SemanticsData d) => d.flagsCollection.isImage), isEmpty);
      expect(nodes.where((SemanticsData d) => d.hasAction(SemanticsAction.tap)), isEmpty);
      // The page behind is hidden while the Halo is open.
      expect(nodes.where((SemanticsData d) => d.label.contains('No one connected yet')), isEmpty);
      expect(nodes.where((SemanticsData d) => d.label.contains('Protected people')), isEmpty);

      await _key(tester, LogicalKeyboardKey.arrowRight);
      final List<SemanticsData> after = _allNodes(tester)
          .where((SemanticsData d) => d.flagsCollection.isLiveRegion)
          .toList();
      expect(after.single.label, 'Live Location');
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
      testWidgets('${activate.keyLabel}: opens the Halo, Right previews, '
          '${activate.keyLabel} selects, focus returns to the button', (tester) async {
        await _pump(tester);
        await _openWithKeyboard(tester, activate: activate);

        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(find.text('Live Location'), findsOneWidget);

        await _key(tester, activate);
        expect(find.byType(GuardianHalo), findsNothing);
        expect(_activeAsset(tester), GuardianIcons.location);
        expect(_focused, 'Guardian navigation');
      });
    }

    testWidgets('arrows reach every destination, in the same order and wrap as '
        'the drag ring', (tester) async {
      await _pump(tester);
      final List<HaloItemData> items = HaloItemData.all;

      // Right from Home walks the ring in order and wraps back to Home.
      await _openWithKeyboard(tester);
      for (int k = 1; k <= items.length; k++) {
        await _key(tester, LogicalKeyboardKey.arrowRight);
        expect(find.descendant(of: find.byType(GuardianHalo), matching: find.text(items[k % items.length].label)),
            findsOneWidget,
            reason: 'step $k');
      }
      // Left from Home wraps to Settings, as dragging right does.
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(find.descendant(of: find.byType(GuardianHalo), matching: find.text('Settings')),
          findsOneWidget);
      await _key(tester, LogicalKeyboardKey.enter);

      expect(find.text('Logout'), findsOneWidget);
      expect(_activeAsset(tester), GuardianIcons.home, reason: 'Settings is a sheet');
    });

    testWidgets('repeated steps land exactly on a slot (the chosen glyph is '
        'centred)', (tester) async {
      await _pump(tester);
      await _openWithKeyboard(tester);
      for (int i = 0; i < 3; i++) {
        await _key(tester, LogicalKeyboardKey.arrowRight);
      }
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      // Home → Location → Messages → Camera → Messages.
      expect(tester.getCenter(_haloIcon(GuardianIcons.messages)).dx, closeTo(390 / 2, 0.5));
    });

    for (final LogicalKeyboardKey close in <LogicalKeyboardKey>[
      LogicalKeyboardKey.escape,
      LogicalKeyboardKey.tab,
    ]) {
      testWidgets('${close.keyLabel} closes without navigating; the page behind '
          'reverts and focus returns (no trap)', (tester) async {
        await _pump(tester);
        await _openWithKeyboard(tester);
        await _key(tester, LogicalKeyboardKey.arrowRight);
        await _key(tester, close);

        expect(find.byType(GuardianHalo), findsNothing);
        expect(_activeAsset(tester), GuardianIcons.home);
        expect(_focused, 'Guardian navigation');
      });
    }
  });

  group('Touch is unchanged', () {
    testWidgets('long-press opens the Halo without taking keyboard focus',
        (tester) async {
      await _pump(tester);
      final TestGesture gesture =
          await tester.startGesture(tester.getCenter(find.byType(GuardianFloatingButton)));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pump();
      expect(find.byType(GuardianHalo), findsOneWidget);
      expect(tester.widget<GuardianHalo>(find.byType(GuardianHalo)).keyboardControlled, isFalse);
      expect(_focused, isNot('GuardianHalo'));
      await gesture.up();
      await tester.pumpAndSettle();
      expect(find.byType(GuardianHalo), findsNothing);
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
        expect(tester.getSize(find.byType(GuardianFloatingButton)), const Size(92, 92));
      }
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('The Rise', () {
    testWidgets('the opening glyph rises from the button to the preview over '
        'AppMotion.rise with riseCurve', (tester) async {
      await _pump(tester);
      await _focusHaloButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(); // Halo mounts; the Rise starts on this frame

      final Finder home = _haloIcon(GuardianIcons.home);
      double progress() => (_slotBottom(tester, home, 844) - _riseFrom) / (_riseTo - _riseFrom);

      expect(progress(), closeTo(0, 0.01), reason: 'starts in the button');
      final int half = AppMotion.rise.inMilliseconds ~/ 2;
      await tester.pump(Duration(milliseconds: half));
      expect(progress(), closeTo(AppMotion.riseCurve.transform(0.5), 0.02));
      await tester.pump(Duration(milliseconds: AppMotion.rise.inMilliseconds - half));
      expect(progress(), closeTo(1, 0.001), reason: 'arrives at AppMotion.rise');
      await tester.pumpAndSettle();
      expect(progress(), closeTo(1, 0.001));
    });

    testWidgets('does not restart on rebuilds (including dependency changes)',
        (tester) async {
      await _pump(tester);
      await _focusHaloButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      final Finder home = _haloIcon(GuardianIcons.home);
      double progress() => (_slotBottom(tester, home, 844) - _riseFrom) / (_riseTo - _riseFrom);

      await tester.pump(const Duration(milliseconds: 200));
      final double before = progress();

      // Rebuild with a MediaQuery change mid-Rise: it continues, not restarts.
      await tester.pumpWidget(_app(textScale: 1.1));
      await tester.pump(const Duration(milliseconds: 16));
      expect(progress(), greaterThanOrEqualTo(before));

      await tester.pumpAndSettle();
      await tester.pumpWidget(_app(textScale: 1.2));
      await tester.pump();
      expect(progress(), closeTo(1, 0.001), reason: 'stays risen after a rebuild');
      // Settles (pumpAndSettle would time out on a loop) and stays risen.
      await tester.pumpAndSettle();
      expect(progress(), closeTo(1, 0.001));
    });

    testWidgets('plays once per opening, and only for the opening glyph', (tester) async {
      await _pump(tester);
      await _openWithKeyboard(tester);
      // A keyboard step only snaps: the newly chosen glyph moves up by focus,
      // not by a second Rise, so it is in the preview once the snap ends.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(_slotBottom(tester, _haloIcon(GuardianIcons.location), 844), closeTo(_riseTo, 0.5));
      await _key(tester, LogicalKeyboardKey.escape);

      // Reopening is a new opening: the Rise starts again from the button.
      await _key(tester, LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      await _key(tester, LogicalKeyboardKey.escape);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      expect(_slotBottom(tester, _haloIcon(GuardianIcons.home), 844), closeTo(_riseFrom, 0.5));
    });
  });

  group('Reduced motion', () {
    testWidgets('the Halo and The Rise are complete on the first frame', (tester) async {
      await _pump(tester, reduceMotion: true);
      await _focusHaloButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();

      expect(_slotBottom(tester, _haloIcon(GuardianIcons.home), 844), closeTo(_riseTo, 0.5));
      final FadeTransition fade = tester.widget<FadeTransition>(find
          .descendant(of: find.byType(GuardianHalo), matching: find.byType(FadeTransition))
          .first);
      expect(fade.opacity.value, 1);
    });

    testWidgets('keyboard steps and selection are instant; the page change is '
        'instant', (tester) async {
      await _pump(tester, reduceMotion: true);
      await _focusHaloButton(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump();
      await tester.pump();

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pump();
      expect(tester.getCenter(_haloIcon(GuardianIcons.location)).dx, closeTo(390 / 2, 0.5));

      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pump(); // snap + exit complete
      await tester.pump(); // commit
      expect(find.byType(GuardianHalo), findsNothing);
      expect(_activeAsset(tester), GuardianIcons.location);
    });

    testWidgets('touch drag still selects (the gesture is not removed)', (tester) async {
      await _pump(tester, reduceMotion: true);
      final TestGesture gesture =
          await tester.startGesture(tester.getCenter(find.byType(GuardianFloatingButton)));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pump();
      for (int i = 0; i < 10; i++) {
        await gesture.moveBy(const Offset(-13, 0));
        await tester.pump(const Duration(milliseconds: 16));
      }
      await gesture.up();
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.location);
    });
  });

  group('Responsive and large text', () {
    for (final (double w, double h) in <(double, double)>[(320, 640), (390, 844)]) {
      for (final double scale in <double>[1.6, 2.0]) {
        testWidgets('${w.toInt()}px ${scale}x: Halo usable by keyboard; label and '
            'preview on screen', (tester) async {
          await _pump(tester, width: w, height: h, textScale: scale);
          await _openWithKeyboard(tester);
          expect(tester.takeException(), isNull);

          final Rect label = tester.getRect(
              find.descendant(of: find.byType(GuardianHalo), matching: find.text('Home')));
          expect(label.left, greaterThanOrEqualTo(0));
          expect(label.right, lessThanOrEqualTo(w));
          final Rect icon = tester.getRect(_haloIcon(GuardianIcons.home));
          expect(icon.top, greaterThanOrEqualTo(0));

          await _key(tester, LogicalKeyboardKey.arrowRight);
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
        expect(tester.getCenter(_haloIcon(GuardianIcons.home)).dx, closeTo(w / 2, 0.5));
        await _key(tester, LogicalKeyboardKey.arrowLeft);
        await _key(tester, LogicalKeyboardKey.enter);
        expect(find.text('Logout'), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });
}
