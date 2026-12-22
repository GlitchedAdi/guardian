import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';

// ── Helpers ──────────────────────────────────────────────────────────────────

double _luminance(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double _contrast(Color a, Color b) {
  final double la = _luminance(a), lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

const String _atkinsonDir = 'assets/fonts/atkinson_hyperlegible_next';

double _width(String text, TextStyle style) {
  final TextPainter painter = TextPainter(
    text: TextSpan(text: text, style: style),
    textDirection: TextDirection.ltr,
  )..layout();
  final double width = painter.width;
  painter.dispose();
  return width;
}

Widget _themed(Widget child, {double textScale = 1.0, bool reduceMotion = false}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, app) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: reduceMotion,
      ),
      child: app!,
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  // For every test here, so each also passes when run on its own.
  setUpAll(() async {
    // rootBundle only serves assets declared in pubspec.yaml, so these loads
    // also prove the pubspec font configuration.
    final FontLoader atkinson = FontLoader(AppTypography.fontFamily);
    for (final String w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
      atkinson.addFont(rootBundle.load('$_atkinsonDir/AtkinsonHyperlegibleNext-$w.ttf'));
    }
    await atkinson.load();

    final FontLoader roboto = FontLoader('Roboto')
      ..addFont(rootBundle.load('assets/fonts/roboto/roboto-regular.ttf'));
    await roboto.load();
  });

  // ── Typography: the real bundled fonts through Flutter's text engine ──────
  group('Atkinson Hyperlegible Next (bundled)', () {
    const TextStyle base = TextStyle(
      fontFamily: AppTypography.fontFamily,
      fontFamilyFallback: AppTypography.fontFamilyFallback,
      fontSize: 40,
    );

    test('weights 400 / 500 / 600 / 700 each resolve to a distinct face', () {
      final List<double> widths = <FontWeight>[
        FontWeight.w400,
        FontWeight.w500,
        FontWeight.w600,
        FontWeight.w700,
      ].map((w) => _width('Guardian keeps watch', base.copyWith(fontWeight: w))).toList();

      expect(widths.toSet().length, 4, reason: 'widths $widths');
      // Heavier faces are wider in this family; 600 must not collapse onto 700.
      for (int i = 1; i < widths.length; i++) {
        expect(widths[i], greaterThan(widths[i - 1]), reason: 'widths $widths');
      }
    });

    test('digits are proportional by default and tabular with tabularFigures', () {
      final double ones = _width('1111', base);
      final double zeros = _width('0000', base);
      expect(ones, isNot(closeTo(zeros, 0.5)), reason: 'default digits should be proportional');

      const TextStyle tabular = TextStyle(fontFeatures: AppTypography.tabularFigures);
      expect(
        _width('1111', base.merge(tabular)),
        closeTo(_width('0000', base.merge(tabular)), 0.01),
      );
    });

    test('glyphs Atkinson lacks fall back to the bundled Roboto', () {
      // U+014B (eng) is not in Atkinson Hyperlegible Next and has no
      // decomposition, so it must come from the Roboto fallback.
      const String eng = 'ŋ';
      const TextStyle roboto = TextStyle(fontFamily: 'Roboto', fontSize: 40);
      expect(_width(eng, base), closeTo(_width(eng, roboto), 0.01));
      // Control: a glyph Atkinson does have is NOT rendered with Roboto.
      expect(_width('O', base), isNot(closeTo(_width('O', roboto), 0.01)));
    });

    test('accented letters missing as precomposed glyphs are built from '
        'Atkinson\'s own base letter + combining mark', () {
      // U+014C (O with macron) is absent precomposed, but the shaper
      // decomposes it to O + U+0304, both of which Atkinson has.
      expect(_width('Ō', base), closeTo(_width('O', base), 0.01));
    });
  });

  // ── Tokens ────────────────────────────────────────────────────────────────
  group('Colour tokens (WCAG)', () {
    const List<Color> surfaces = <Color>[
      AppColors.background,
      AppColors.surface,
      AppColors.surfaceContainer,
      AppColors.surfaceContainerHigh,
    ];

    test('readable text colours reach 4.5:1 on every surface', () {
      const Map<String, Color> textColours = <String, Color>{
        'textPrimary': AppColors.textPrimary,
        'textSecondary': AppColors.textSecondary,
        'primary': AppColors.primary,
        'safe': AppColors.safe,
        'caution': AppColors.caution,
        'error': AppColors.error,
        'emergencyOnDark': AppColors.emergencyOnDark,
      };
      textColours.forEach((name, colour) {
        for (final Color s in surfaces) {
          expect(_contrast(colour, s), greaterThanOrEqualTo(4.5), reason: '$name on $s');
        }
      });
    });

    test('text on filled colours reaches 4.5:1', () {
      expect(_contrast(AppColors.onPrimary, AppColors.primary), greaterThanOrEqualTo(4.5));
      expect(_contrast(AppColors.onEmergency, AppColors.emergency), greaterThanOrEqualTo(4.5));
      expect(_contrast(AppColors.onError, AppColors.error), greaterThanOrEqualTo(4.5));
    });

    test('safe status pill text is readable on its tinted background', () {
      final Color pillBg = Color.alphaBlend(AppColors.safe.withValues(alpha: 0.12), AppColors.surface);
      expect(_contrast(AppColors.safe, pillBg), greaterThanOrEqualTo(4.5));
    });

    test('focus ring reaches 3:1 (non-text) against the page and surfaces', () {
      for (final Color s in surfaces) {
        expect(_contrast(AppColors.focus, s), greaterThanOrEqualTo(3.0));
      }
      expect(AppColors.focusRingWidth, 2);
    });

    test('muted (disabled only) is quieter than secondary text', () {
      expect(
        _contrast(AppColors.muted, AppColors.surface),
        lessThan(_contrast(AppColors.textSecondary, AppColors.surface)),
      );
    });

    test('quiet buttons are readable and stand out from a card', () {
      const Color fill = AppColors.surfaceContainerHighest;
      expect(_contrast(AppColors.primary, fill), greaterThanOrEqualTo(4.5));
      expect(_contrast(AppColors.textPrimary, fill), greaterThanOrEqualTo(4.5));
      final ColorScheme scheme = AppTheme.dark().colorScheme;
      expect(scheme.secondaryContainer, fill);
      expect(scheme.onSecondaryContainer, AppColors.primary);
    });

    test('every person colour is readable and none is a status colour', () {
      const List<Color> status = <Color>[
        AppColors.safe, AppColors.caution, AppColors.error, AppColors.emergency,
        AppColors.emergencyOnDark, AppColors.primary,
      ];
      for (final PersonTone tone in <PersonTone>[...AppColors.people, AppColors.personUnknown]) {
        expect(_contrast(tone.ink, tone.fill), greaterThanOrEqualTo(4.5));
        expect(status, isNot(contains(tone.fill)));
      }
      // The circle itself is visible on a card.
      for (final PersonTone tone in AppColors.people) {
        expect(_contrast(tone.fill, AppColors.surfaceContainerHigh), greaterThanOrEqualTo(3));
      }
    });

    test('emergency stays distinct from the interactive accent', () {
      expect(AppColors.emergency, isNot(AppColors.primary));
      expect(AppColors.focus, AppColors.primary);
    });
  });

  group('Type roles', () {
    final TextTheme t = AppTheme.dark().textTheme;

    void role(TextStyle? s, double size, FontWeight weight) {
      expect(s?.fontSize, size);
      expect(s?.fontWeight, weight);
      expect(s?.fontFamily, AppTypography.fontFamily);
      expect(s?.fontFamilyFallback, AppTypography.fontFamilyFallback);
    }

    test('approved roles', () {
      role(t.displaySmall, 40, FontWeight.w700); // Display
      role(t.headlineLarge, 34, FontWeight.w700); // Hero name
      role(t.headlineMedium, 28, FontWeight.w700); // Page title
      role(t.headlineSmall, 24, FontWeight.w700); // Title
      role(t.titleLarge, 22, FontWeight.w700); // Card name
      role(t.titleMedium, 18, FontWeight.w600); // Heading
      role(t.titleSmall, 16, FontWeight.w600); // Row title
      role(t.bodyLarge, 16, FontWeight.w400); // Body
      role(t.bodyMedium, 14, FontWeight.w400); // Small body
      role(t.labelLarge, 14, FontWeight.w600); // Label
      role(t.bodySmall, 13, FontWeight.w400); // Caption
    });

    test('nothing is smaller than 12px', () {
      for (final TextStyle? s in <TextStyle?>[
        t.displayLarge, t.displayMedium, t.displaySmall, t.headlineLarge,
        t.headlineMedium, t.headlineSmall, t.titleLarge, t.titleMedium,
        t.titleSmall, t.bodyLarge, t.bodyMedium, t.bodySmall, t.labelLarge,
        t.labelMedium, t.labelSmall,
      ]) {
        expect(s!.fontSize, greaterThanOrEqualTo(12));
      }
    });
  });

  test('spacing and radius roles', () {
    expect(<double>[
      AppSpacing.xxs, AppSpacing.xs, AppSpacing.sm, AppSpacing.md,
      AppSpacing.xl, AppSpacing.xxl, AppSpacing.xxxl,
    ], <double>[4, 8, 12, 16, 24, 32, 48]);
    expect(AppBorderRadius.radiusControl, 14);
    expect(AppBorderRadius.radiusCard, 18);
    expect(AppBorderRadius.radiusSheet, 24);
    final DialogThemeData dialog = AppTheme.dark().dialogTheme;
    expect((dialog.shape! as RoundedRectangleBorder).borderRadius, AppBorderRadius.sheet);
  });

  group('Motion tokens', () {
    test('durations and curves', () {
      expect(AppMotion.micro.inMilliseconds, 120);
      expect(AppMotion.standard.inMilliseconds, 220);
      expect(AppMotion.standardExit.inMilliseconds, 154);
      expect(AppMotion.emphasized.inMilliseconds, 320);
      expect(AppMotion.emphasizedExit.inMilliseconds, 224);
      expect(AppMotion.pulse.inMilliseconds, 400);
      expect(AppMotion.stagger.inMilliseconds, 40);
      expect(AppMotion.rise.inMilliseconds, 600);
      expect(AppMotion.enter, Curves.easeOutCubic);
      expect(AppMotion.exit, Curves.easeInCubic);
      expect(AppMotion.change, Curves.easeInOutCubic);
      expect(AppMotion.riseCurve, Curves.easeOutCubic);
    });

    test('no bounce or elastic curves', () {
      const List<Curve> banned = <Curve>[
        Curves.bounceIn, Curves.bounceOut, Curves.bounceInOut,
        Curves.elasticIn, Curves.elasticOut, Curves.elasticInOut,
        Curves.easeOutBack, Curves.easeInBack, Curves.easeInOutBack,
      ];
      for (final Curve c in <Curve>[AppMotion.enter, AppMotion.exit, AppMotion.change, AppMotion.riseCurve]) {
        expect(banned, isNot(contains(c)));
      }
    });

    testWidgets('reduced motion makes durations zero', (tester) async {
      late Duration normal, reduced;
      await tester.pumpWidget(_themed(Builder(builder: (context) {
        normal = AppMotion.of(context, AppMotion.emphasized);
        return const SizedBox();
      })));
      await tester.pumpWidget(_themed(Builder(builder: (context) {
        reduced = AppMotion.of(context, AppMotion.emphasized);
        return const SizedBox();
      }), reduceMotion: true));
      expect(normal, AppMotion.emphasized);
      expect(reduced, Duration.zero);
    });
  });

  // ── Focus ─────────────────────────────────────────────────────────────────
  group('Keyboard focus', () {
    setUp(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional);
    tearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);

    bool ringVisible(WidgetTester tester) {
      final CustomPaint paint = tester.widget<CustomPaint>(find.descendant(
        of: find.byType(FocusRing),
        matching: find.byWidgetPredicate((w) => w is CustomPaint && w.foregroundPainter is FocusRingPainter),
      ));
      return (paint.foregroundPainter! as FocusRingPainter).visible;
    }

    testWidgets('filled GuardianButton shows the offset ring only when focused', (tester) async {
      await tester.pumpWidget(_themed(Center(
        child: GuardianButton(label: 'Continue', onPressed: () {}),
      )));
      expect(ringVisible(tester), isFalse);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(ringVisible(tester), isTrue);
    });

    testWidgets('ring stays hidden in touch mode even when focused', (tester) async {
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTouch;
      await tester.pumpWidget(_themed(Center(
        child: GuardianButton(label: 'Continue', onPressed: () {}),
      )));
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(ringVisible(tester), isFalse);
    });

    testWidgets('emergency and tonal variants get the ring too', (tester) async {
      await tester.pumpWidget(_themed(Column(children: [
        GuardianButton(label: 'Tonal', variant: GuardianButtonVariant.tonal, onPressed: () {}),
        GuardianButton(label: 'Alert', variant: GuardianButtonVariant.emergency, onPressed: () {}),
      ])));
      expect(find.byType(FocusRing), findsNWidgets(2));
    });

    testWidgets('text button draws a 2px Guardian-blue border when focused', (tester) async {
      await tester.pumpWidget(_themed(Center(
        child: TextButton(onPressed: () {}, child: const Text('Forgot password?')),
      )));

      BorderSide sideNow() {
        final Material m = tester.widget<Material>(find.descendant(
          of: find.byType(TextButton), matching: find.byType(Material)));
        return (m.shape! as OutlinedBorder).side;
      }

      expect(sideNow().style, BorderStyle.none);
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      expect(sideNow().color, AppColors.focus);
      expect(sideNow().width, AppColors.focusRingWidth);
    });

    test('outlined and icon buttons, and inputs, use the same focus token', () {
      final ThemeData theme = AppTheme.dark();
      final BorderSide? outlinedFocused =
          theme.outlinedButtonTheme.style!.side!.resolve(<WidgetState>{WidgetState.focused});
      final BorderSide? outlinedIdle = theme.outlinedButtonTheme.style!.side!.resolve(<WidgetState>{});
      final BorderSide? iconFocused =
          theme.iconButtonTheme.style!.side!.resolve(<WidgetState>{WidgetState.focused});

      expect(outlinedFocused!.color, AppColors.focus);
      expect(outlinedFocused.width, 2);
      expect(outlinedIdle!.color, AppColors.borderDefault);
      expect(iconFocused!.color, AppColors.focus);
      expect(theme.inputDecorationTheme.focusedBorder!.borderSide.width, 2);
      expect(theme.inputDecorationTheme.focusedBorder!.borderSide.color, AppColors.focus);
      expect(theme.disabledColor, AppColors.muted);
    });
  });

  // ── Shared components on the new tokens ───────────────────────────────────
  group('Shared components', () {
    testWidgets('PageHeader title uses the Page title role', (tester) async {
      await tester.pumpWidget(_themed(const PageHeader(title: 'Alert', subtitle: 'Sub')));
      final Text title = tester.widget<Text>(find.text('Alert'));
      expect(title.style!.fontSize, 28);
      expect(title.style!.fontWeight, FontWeight.w700);
    });

    testWidgets('InlineNotice message uses the Body role', (tester) async {
      await tester.pumpWidget(_themed(const InlineNotice(message: 'Honest note')));
      expect(tester.widget<Text>(find.text('Honest note')).style!.fontSize, 16);
    });

    testWidgets('DetailRow value is Body with tabular figures', (tester) async {
      await tester.pumpWidget(_themed(const DetailRow(
        icon: Icons.battery_std_rounded, label: 'Battery', value: '81%')));
      final TextStyle style = tester.widget<Text>(find.text('81%')).style!;
      expect(style.fontSize, 16);
      expect(style.fontFeatures, AppTypography.tabularFigures);
    });

    testWidgets('DetailRow and notices do not overflow at 2x text on a 320px phone',
        (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_themed(
        const Padding(
          padding: EdgeInsets.all(16),
          child: Column(children: [
            DetailRow(icon: Icons.schedule_rounded, label: 'Last update', value: 'Not available yet', muted: true),
            InlineNotice(message: 'Alert sending isn\'t connected yet.'),
            StatusPill(label: 'Status unknown', icon: Icons.help_outline_rounded),
          ]),
        ),
        textScale: 2.0,
      ));
      expect(tester.takeException(), isNull);
    });
  });
}
