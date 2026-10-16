import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';

/// Inner width of the Home person card on a 390px phone:
/// 390 - 2 x 24 page gutter - 2 x 20 card padding.
const double _cardInnerWidth = 302;

const Key _column = Key('rows');

Future<void> _loadRealFonts() async {
  // Real metrics matter here: the default test font draws every glyph 1em
  // wide, which would make line counts meaningless.
  final FontLoader atkinson = FontLoader(AppTypography.fontFamily);
  for (final String w in <String>['Regular', 'Medium', 'SemiBold', 'Bold']) {
    atkinson.addFont(rootBundle.load(
        'assets/fonts/atkinson_hyperlegible_next/AtkinsonHyperlegibleNext-$w.ttf'));
  }
  await atkinson.load();
  await (FontLoader('Roboto')
        ..addFont(rootBundle.load('assets/fonts/roboto/roboto-regular.ttf')))
      .load();
}

Widget _rows(List<DetailRow> rows, {double scale = 1.0, double width = _cardInnerWidth}) {
  return MaterialApp(
    theme: AppTheme.dark(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(scale)),
      child: child!,
    ),
    home: Scaffold(
      body: Center(
        child: SizedBox(
          key: _column,
          width: width,
          child: Column(mainAxisSize: MainAxisSize.min, children: rows),
        ),
      ),
    ),
  );
}

/// Number of visual lines a Text widget was laid out on.
int _lines(WidgetTester tester, String text) {
  final RenderParagraph paragraph = tester.renderObject<RenderParagraph>(find.text(text));
  return paragraph
      .getBoxesForSelection(TextSelection(baseOffset: 0, extentOffset: text.length))
      .map((TextBox box) => box.top.round())
      .toSet()
      .length;
}

double _right(WidgetTester tester, Finder f) => tester.getTopRight(f).dx;

void main() {
  setUpAll(_loadRealFonts);

  const List<DetailRow> liveRows = <DetailRow>[
    DetailRow(icon: Icons.place_outlined, label: 'Location', value: 'Home'),
    DetailRow(icon: Icons.schedule_rounded, label: 'Last update', value: '5 min ago'),
    DetailRow(icon: Icons.battery_std_rounded, label: 'Battery', value: '81%'),
  ];

  const List<DetailRow> unavailableRows = <DetailRow>[
    DetailRow(icon: Icons.place_outlined, label: 'Location', value: 'Not available yet', muted: true),
    DetailRow(icon: Icons.schedule_rounded, label: 'Last update', value: 'Not available yet', muted: true),
    DetailRow(icon: Icons.battery_unknown_rounded, label: 'Battery', value: 'Not available yet', muted: true),
  ];

  testWidgets('label sits on the leading side, value on the trailing edge', (tester) async {
    await tester.pumpWidget(_rows(liveRows));

    final double rowRight = _right(tester, find.byKey(_column));
    final double rowLeft = tester.getTopLeft(find.byKey(_column)).dx;

    for (final DetailRow row in liveRows) {
      expect(_right(tester, find.text(row.value)), closeTo(rowRight, 0.5),
          reason: '${row.value} should end on the trailing edge');
      expect(tester.getTopLeft(find.text(row.label)).dx, lessThan(rowLeft + 40),
          reason: '${row.label} should start right after its icon');
      expect(tester.getTopLeft(find.text(row.label)).dx,
          lessThan(tester.getTopLeft(find.text(row.value)).dx));
    }
  });

  testWidgets('values align consistently on the trailing edge across rows', (tester) async {
    for (final double scale in <double>[1.0, 1.6]) {
      await tester.pumpWidget(_rows(<DetailRow>[...liveRows, ...unavailableRows.take(1)], scale: scale));
      final double rowRight = _right(tester, find.byKey(_column));
      final Set<int> rights = <int>{
        for (final String v in <String>['Home', '5 min ago', '81%', 'Not available yet'])
          _right(tester, find.text(v)).round(),
      };
      expect(rights, <int>{rowRight.round()}, reason: 'at ${scale}x');

      // Labels share one leading edge too.
      final Set<int> lefts = <int>{
        for (final String l in <String>['Location', 'Last update', 'Battery'])
          tester.getTopLeft(find.text(l).first).dx.round(),
      };
      expect(lefts.length, 1, reason: 'at ${scale}x');
    }
  });

  testWidgets('"Not available yet" does not split into three lines at 1.6x', (tester) async {
    await tester.pumpWidget(_rows(unavailableRows, scale: 1.6));

    final List<Element> values = find.text('Not available yet').evaluate().toList();
    expect(values, hasLength(3));
    for (int i = 0; i < values.length; i++) {
      final RenderParagraph p = values[i].renderObject! as RenderParagraph;
      final int lines = p
          .getBoxesForSelection(const TextSelection(baseOffset: 0, extentOffset: 17))
          .map((TextBox b) => b.top.round())
          .toSet()
          .length;
      expect(lines, lessThanOrEqualTo(2), reason: 'row $i wrapped to $lines lines');
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('a genuinely long value wraps instead of overflowing', (tester) async {
    const String longValue = 'Bandra West, near the old lighthouse road';
    await tester.pumpWidget(_rows(const <DetailRow>[
      DetailRow(icon: Icons.place_outlined, label: 'Location', value: longValue),
    ], scale: 1.6));

    expect(tester.takeException(), isNull);
    expect(_lines(tester, longValue), greaterThan(1));
    expect(_right(tester, find.text(longValue)),
        lessThanOrEqualTo(_right(tester, find.byKey(_column)) + 0.5));
  });

  testWidgets('no horizontal overflow on a narrow screen at 2x text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_rows(const <DetailRow>[
      DetailRow(icon: Icons.schedule_rounded, label: 'Last update', value: 'Not available yet', muted: true),
      DetailRow(icon: Icons.place_outlined, label: 'Approximate location', value: 'Bandra West, near the old lighthouse road'),
    ], scale: 2.0, width: 320 - 32));

    expect(tester.takeException(), isNull);
  });

  testWidgets('API, semantics and tabular figures are unchanged', (tester) async {
    final SemanticsHandle handle = tester.ensureSemantics();
    await tester.pumpWidget(_rows(const <DetailRow>[
      DetailRow(icon: Icons.battery_std_rounded, label: 'Battery', value: '81%'),
    ]));

    // MergeSemantics: one node reading label then value; the icon is excluded.
    expect(find.bySemanticsLabel(RegExp(r'^Battery\s+81%$')), findsOneWidget);
    final TextStyle style = tester.widget<Text>(find.text('81%')).style!;
    expect(style.fontFeatures, AppTypography.tabularFigures);
    expect(style.fontSize, 16);
    handle.dispose();
  });
}
