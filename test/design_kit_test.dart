import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart' show kPressTimeout;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';

Widget _themed(
  Widget child, {
  double textScale = 1,
  bool reduceMotion = false,
  bool highContrast = false,
}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    scrollBehavior: const GuardianScrollBehavior(),
    builder: (BuildContext context, Widget? app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: reduceMotion,
        highContrast: highContrast,
      ),
      child: app!,
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  final List<String> haptics = <String>[];

  setUp(() {
    haptics.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (MethodCall call) async {
      if (call.method == 'HapticFeedback.vibrate') haptics.add('${call.arguments}');
      return null;
    });
  });
  tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
      .setMockMethodCallHandler(SystemChannels.platform, null));

  group('SuccessPulse', () {
    bool pulsing(WidgetTester tester) => tester
        .widgetList<CustomPaint>(find.byType(CustomPaint))
        .map((CustomPaint p) => p.foregroundPainter)
        .whereType<SuccessRingPainter>()
        .single
        .progress
        .isAnimating;

    Widget pulse(Object? trigger, {bool reduceMotion = false}) => _themed(
          Center(child: SuccessPulse(trigger: trigger, child: const Text('Saved'))),
          reduceMotion: reduceMotion,
        );

    testWidgets('is silent on first build, even when already successful', (tester) async {
      await tester.pumpWidget(pulse(true));
      expect(pulsing(tester), isFalse);
      expect(haptics, isEmpty);
    });

    testWidgets('plays once per success and not on reset or rebuild', (tester) async {
      await tester.pumpWidget(pulse(false));
      await tester.pumpWidget(pulse(true));
      expect(pulsing(tester), isTrue);
      expect(haptics, hasLength(1));
      await tester.pump();
      await tester.pump(AppMotion.pulse + const Duration(milliseconds: 1));
      expect(pulsing(tester), isFalse);

      await tester.pumpWidget(pulse(true));
      await tester.pumpWidget(pulse(false));
      await tester.pumpWidget(pulse(null));
      expect(pulsing(tester), isFalse);
      expect(haptics, hasLength(1));

      await tester.pumpWidget(pulse('message-1'));
      await tester.pumpAndSettle();
      await tester.pumpWidget(pulse('message-2'));
      expect(pulsing(tester), isTrue);
      expect(haptics, hasLength(3));
      await tester.pumpAndSettle();
    });

    testWidgets('keeps only the haptic under reduced motion', (tester) async {
      await tester.pumpWidget(pulse(false, reduceMotion: true));
      await tester.pumpWidget(pulse(true, reduceMotion: true));
      expect(pulsing(tester), isFalse);
      expect(haptics, hasLength(1));
    });
  });

  group('BlurSwitcher', () {
    Widget switcher(String key, {bool reduceMotion = false}) => _themed(
          Center(child: BlurSwitcher(stateKey: key, child: Text(key))),
          reduceMotion: reduceMotion,
        );

    testWidgets('blurs from old to new, and reads only the new one', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(switcher('Off'));
      await tester.pumpWidget(switcher('On'));
      await tester.pump(const Duration(milliseconds: 80));
      expect(find.text('Off'), findsOneWidget);
      expect(tester.widgetList<ImageFiltered>(find.byType(ImageFiltered)).any((f) => f.enabled), isTrue);
      expect(find.semantics.byLabel('Off'), findsNothing);
      expect(find.semantics.byLabel('On'), findsOne);

      await tester.pumpAndSettle();
      expect(find.text('Off'), findsNothing);
      expect(tester.widgetList<ImageFiltered>(find.byType(ImageFiltered)).any((f) => f.enabled), isFalse);
      handle.dispose();
    });

    testWidgets('is instant under reduced motion', (tester) async {
      await tester.pumpWidget(switcher('Off', reduceMotion: true));
      await tester.pumpWidget(switcher('On', reduceMotion: true));
      await tester.pump();
      expect(find.text('Off'), findsNothing);
      expect(find.text('On'), findsOneWidget);
    });
  });

  group('Wipes', () {
    Rect? clipOf(WidgetTester tester, Finder child) {
      final ClipRect clip = tester.widget<ClipRect>(
        find.ancestor(of: child, matching: find.byType(ClipRect)).first,
      );
      return clip.clipBehavior == Clip.none ? null : clip.clipper!.getClip(const Size(100, 100));
    }

    testWidgets('WipeReveal uncovers once, then stops clipping', (tester) async {
      Widget page() => _themed(const Center(child: WipeReveal(child: Text('Arrived'))));
      await tester.pumpWidget(page());
      expect(clipOf(tester, find.text('Arrived'))!.height, 0);
      final Size size = tester.getSize(find.text('Arrived'));
      await tester.pump(const Duration(milliseconds: 60));
      expect(clipOf(tester, find.text('Arrived'))!.height, inExclusiveRange(1, 100));
      await tester.pump(AppMotion.standard);
      expect(clipOf(tester, find.text('Arrived')), isNull);
      expect(tester.getSize(find.text('Arrived')), size);

      await tester.pumpWidget(page());
      expect(clipOf(tester, find.text('Arrived')), isNull);
    });

    testWidgets('WipeReveal is complete at once when quiet or reduced', (tester) async {
      await tester.pumpWidget(_themed(const WipeReveal(animate: false, child: Text('Message'))));
      expect(clipOf(tester, find.text('Message')), isNull);
      await tester.pumpWidget(_themed(
        const WipeReveal(key: ValueKey('b'), child: Text('Reduced')),
        reduceMotion: true,
      ));
      expect(clipOf(tester, find.text('Reduced')), isNull);
    });

    testWidgets('RevealSequence finishes within 400 ms however long it is', (tester) async {
      expect(RevealSequence.total, lessThanOrEqualTo(const Duration(milliseconds: 400)));
      await tester.pumpWidget(_themed(SingleChildScrollView(
        child: RevealSequence(children: <Widget>[for (int i = 0; i < 14; i++) Text('Row $i')]),
      )));
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pump(RevealSequence.total);
      for (int i = 0; i < 14; i++) {
        expect(clipOf(tester, find.text('Row $i')), isNull, reason: 'row $i');
      }
    });

    testWidgets('RevealSequence survives its children changing', (tester) async {
      Widget page(int count) => _themed(RevealSequence(
            children: <Widget>[for (int i = 0; i < count; i++) Text('Row $i')],
          ));
      await tester.pumpWidget(page(1));
      await tester.pumpWidget(page(9));
      await tester.pumpAndSettle();
      expect(find.text('Row 8'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('ExpandableCard', () {
    Widget page({
      bool reduceMotion = false,
      double textScale = 1,
      double above = 0,
      String? semanticLabel,
    }) {
      bool open = false;
      return _themed(
        SingleChildScrollView(
          child: Column(children: <Widget>[
            SizedBox(height: above),
            StatefulBuilder(
              builder: (BuildContext context, StateSetter setState) => ExpandableCard(
                expanded: open,
                onToggle: (bool value) => setState(() => open = value),
                semanticLabel: semanticLabel,
                header: const Text('Maya Rodriguez-Fernandez'),
                body: const SizedBox(height: 200, child: Text('Near Hill Road')),
                footer: const Text('Send an alert'),
              ),
            ),
          ]),
        ),
        reduceMotion: reduceMotion,
        textScale: textScale,
      );
    }

    testWidgets('grows in place around a header that never moves', (tester) async {
      await tester.pumpWidget(page());
      final Offset header = tester.getTopLeft(find.text('Maya Rodriguez-Fernandez'));
      final double closed = tester.getSize(find.byType(ExpandableCard)).height;
      expect(find.text('Near Hill Road'), findsNothing);

      await tester.tap(find.text('Maya Rodriguez-Fernandez'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 60));
      expect(tester.getSize(find.byType(ExpandableCard)).height, inExclusiveRange(closed, closed + 200));
      expect(tester.getTopLeft(find.text('Maya Rodriguez-Fernandez')), header);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Maya Rodriguez-Fernandez')), header);
      expect(tester.getSize(find.byType(ExpandableCard)).height, closed + 200 + AppSpacing.lg);

      await tester.tap(find.text('Maya Rodriguez-Fernandez'));
      await tester.pumpAndSettle();
      expect(find.text('Near Hill Road'), findsNothing);
      expect(tester.getSize(find.byType(ExpandableCard)).height, closed);
    });

    for (final String? label in <String?>[null, 'Maya, last seen 6 minutes ago']) {
      testWidgets('says whether it is open (label: $label)', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        await tester.pumpWidget(page(semanticLabel: label));
        final Finder node = find.bySemanticsLabel(label ?? 'Maya Rodriguez-Fernandez');
        SemanticsNode read() => tester.getSemantics(node);
        Matcher state(bool expanded) => isSemantics(
              isButton: true, hasTapAction: true, hasExpandedState: true, isExpanded: expanded);

        expect(read(), state(false));
        tester.semantics.tap(find.semantics.byLabel(label ?? 'Maya Rodriguez-Fernandez'));
        await tester.pumpAndSettle();
        expect(read(), state(true));
        expect(find.bySemanticsLabel('Near Hill Road'), findsOneWidget);
        handle.dispose();
      });
    }

    testWidgets('opens from the keyboard with Enter and closes with Space', (tester) async {
      await tester.pumpWidget(page());
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('Near Hill Road'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.text('Near Hill Road'), findsNothing);
    });

    testWidgets('lights up as a whole while pressed', (tester) async {
      Color? fill() => tester
          .widget<Material>(
              find.descendant(of: find.byType(ExpandableCard), matching: find.byType(Material)))
          .color;
      await tester.pumpWidget(page());
      final Color? idle = fill();
      final TestGesture touch =
          await tester.startGesture(tester.getCenter(find.text('Maya Rodriguez-Fernandez')));
      await tester.pump(kPressTimeout);
      expect(fill(), isNot(idle));
      await touch.up();
      await tester.pumpAndSettle();
      expect(fill(), idle);
    });

    testWidgets('is instant under reduced motion', (tester) async {
      await tester.pumpWidget(page(reduceMotion: true));
      await tester.tap(find.text('Maya Rodriguez-Fernandez'));
      await tester.pump();
      final double height = tester.getSize(find.byType(ExpandableCard)).height;
      await tester.pumpAndSettle();
      expect(tester.getSize(find.byType(ExpandableCard)).height, height);
      expect(height, greaterThan(200));
    });

    testWidgets('scrolls into view when it opens past the bottom edge', (tester) async {
      await tester.pumpWidget(page(above: 480));
      await tester.tap(find.text('Maya Rodriguez-Fernandez'));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(ExpandableCard)).bottom, lessThanOrEqualTo(600.01));
    });

    testWidgets('the page moves with it as it grows, not after', (tester) async {
      await tester.pumpWidget(page(above: 480));
      await tester.tap(find.text('Maya Rodriguez-Fernandez'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pump();
      final double midway = tester.getRect(find.byType(ExpandableCard)).bottom;
      expect(midway, lessThanOrEqualTo(601), reason: 'never out of sight');
      await tester.pump(AppMotion.emphasized);
      await tester.pump();
      final Rect end = tester.getRect(find.byType(ExpandableCard));
      await tester.pumpAndSettle();
      expect(tester.getRect(find.byType(ExpandableCard)), end, reason: 'nothing moves afterwards');
      expect(end.bottom, lessThanOrEqualTo(600.01));
    });

    testWidgets('fits a 320 wide phone at double text size', (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(page(textScale: 2));
      await tester.tap(find.text('Maya Rodriguez-Fernandez'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('FocusStage', () {
    Widget stage(Object? focused, {bool highContrast = false, VoidCallback? onB}) => _themed(
          FocusStage(
            focused: focused,
            child: Column(children: <Widget>[
              const FocusStageItem(id: 'a', child: Text('A')),
              FocusStageItem(id: 'b', child: TextButton(onPressed: onB ?? () {}, child: const Text('B'))),
            ]),
          ),
          highContrast: highContrast,
        );
    double opacity(WidgetTester tester, String text) => tester
        .widget<AnimatedOpacity>(
            find.ancestor(of: find.text(text), matching: find.byType(AnimatedOpacity)).first)
        .opacity;

    testWidgets('dims the rest, which still works', (tester) async {
      int taps = 0;
      await tester.pumpWidget(stage(null));
      expect(opacity(tester, 'A'), 1);
      expect(opacity(tester, 'B'), 1);
      await tester.pumpWidget(stage('a', onB: () => taps++));
      await tester.pumpAndSettle();
      expect(opacity(tester, 'A'), 1);
      expect(opacity(tester, 'B'), FocusStageItem.dimmedOpacity);
      await tester.tap(find.text('B'));
      expect(taps, 1);
    });

    testWidgets('never dims keyboard focus or high contrast', (tester) async {
      await tester.pumpWidget(stage('a'));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(opacity(tester, 'B'), 1);
      await tester.pumpWidget(stage('b', highContrast: true));
      expect(opacity(tester, 'A'), 1);
    });
  });

  testWidgets('scrolling rubber-bands on every platform', (tester) async {
    for (final TargetPlatform platform in TargetPlatform.values) {
      debugDefaultTargetPlatformOverride = platform;
      await tester.pumpWidget(_themed(ListView(
        key: ValueKey(platform),
        children: <Widget>[for (int i = 0; i < 40; i++) SizedBox(height: 60, child: Text('$i'))],
      )));
      final TestGesture drag = await tester.startGesture(const Offset(400, 200));
      await drag.moveBy(const Offset(0, 40));
      await drag.moveBy(const Offset(0, 200));
      await tester.pump();
      final double pulled = tester.getTopLeft(find.text('0')).dy;
      expect(pulled, inExclusiveRange(1, 239), reason: '$platform resists');
      expect(find.byType(StretchingOverscrollIndicator), findsNothing);
      await drag.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('0')).dy, moreOrLessEquals(0), reason: '$platform returns');
    }
    debugDefaultTargetPlatformOverride = null;
  });

  group('PersonAvatar', () {
    test('a person keeps their colour, and people differ', () {
      expect(PersonAvatar.toneFor('Maya'), same(PersonAvatar.toneFor(' maya ')));
      expect(PersonAvatar.toneFor('Old name', seed: 'uid-1'),
          same(PersonAvatar.toneFor('New name', seed: 'uid-1')));
      expect(PersonAvatar.toneFor(null), same(AppColors.personUnknown));
      expect(PersonAvatar.toneFor('  '), same(AppColors.personUnknown));
      final Set<PersonTone> used = <PersonTone>{
        for (final String name in <String>[
          'Maya', 'Aditya', 'Mum', 'Dad', 'Rosa', 'Tom', 'Ines', 'Noor', 'Sam', 'Grandpa',
          'Lena', 'Omar', 'Priya', 'Jon', 'Bea', 'Kofi', 'Anna', 'Yuki', 'Leo', 'Zara',
        ])
          PersonAvatar.toneFor(name),
      };
      expect(used, hasLength(AppColors.people.length));
    });

    testWidgets('the initial scales with the circle, not the text size', (tester) async {
      await tester.pumpWidget(_themed(
        const Center(child: PersonAvatar(name: 'Maya', size: PersonAvatar.hero)),
        textScale: 2,
      ));
      expect(tester.getSize(find.byType(PersonAvatar)), const Size.square(PersonAvatar.hero));
      expect(tester.getSize(find.text('M')).height, lessThan(60));
    });
  });

  group('GuardianButton', () {
    Widget button({
      bool loading = false,
      bool success = false,
      bool reduceMotion = false,
      GuardianButtonVariant variant = GuardianButtonVariant.filled,
      GuardianButtonSize size = GuardianButtonSize.large,
      VoidCallback? onPressed,
    }) =>
        _themed(
          Center(
            child: GuardianButton(
              label: 'Send my location',
              icon: const Icon(Icons.near_me_rounded),
              size: size,
              variant: variant,
              isLoading: loading,
              isSuccess: success,
              successLabel: 'Sent',
              onPressed: onPressed ?? () {},
            ),
          ),
          reduceMotion: reduceMotion,
        );
    Size sizeOf(WidgetTester tester) => tester.getSize(find.byType(GuardianButton));

    testWidgets('large is at least 64 high; regular is at least 48', (tester) async {
      await tester.pumpWidget(button());
      expect(sizeOf(tester).height, greaterThanOrEqualTo(64));
      await tester.pumpWidget(button(size: GuardianButtonSize.regular));
      await tester.pumpAndSettle();
      expect(sizeOf(tester).height, greaterThanOrEqualTo(48));
    });

    for (final GuardianButtonVariant variant in GuardianButtonVariant.values) {
      testWidgets('${variant.name} keeps its size and colour while busy and done', (tester) async {
        int presses = 0;
        final SemanticsHandle handle = tester.ensureSemantics();
        Color? fill() => tester
            .widget<Material>(find.descendant(
                of: find.byType(GuardianButton), matching: find.byType(Material)))
            .color;

        await tester.pumpWidget(button(variant: variant));
        final Size idle = sizeOf(tester);
        final Color? colour = fill();

        await tester.pumpWidget(button(variant: variant, loading: true, onPressed: () => presses++));
        await tester.pump(const Duration(milliseconds: 300));
        expect(sizeOf(tester), idle);
        expect(fill(), colour);
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.bySemanticsLabel('Send my location'), findsOneWidget);

        await tester.pumpWidget(button(variant: variant, success: true, onPressed: () => presses++));
        await tester.pumpAndSettle();
        expect(sizeOf(tester), idle);
        expect(fill(), colour);
        expect(find.byType(CircularProgressIndicator), findsNothing);
        expect(find.semantics.byLabel('Sent'), findsOne);
        expect(find.semantics.byLabel('Send my location'), findsNothing);
        expect(haptics, hasLength(1));

        await tester.tap(find.byType(GuardianButton));
        expect(presses, 0);
        handle.dispose();
      });
    }

    testWidgets('answers on touch down, except under reduced motion', (tester) async {
      double scale() => tester
          .widget<AnimatedScale>(find.descendant(
              of: find.byType(GuardianButton), matching: find.byType(AnimatedScale)))
          .scale;
      await tester.pumpWidget(button());
      final TestGesture touch = await tester.startGesture(tester.getCenter(find.byType(GuardianButton)));
      await tester.pump();
      expect(scale(), lessThan(1));
      await touch.up();
      await tester.pump();
      expect(scale(), 1);

      await tester.pumpWidget(button(reduceMotion: true));
      final TestGesture quiet = await tester.startGesture(tester.getCenter(find.byType(GuardianButton)));
      await tester.pump();
      expect(scale(), 1);
      await quiet.up();
      await tester.pumpAndSettle();
    });
  });
}
