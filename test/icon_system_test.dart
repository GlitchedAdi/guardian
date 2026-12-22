import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/constants/guardian_icons.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/presentation/login_screen.dart';
import 'package:guardian/features/auth/presentation/widgets/widgets.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/pages/home_page.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/protected/presentation/pages/protected_home_page.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';


import 'support/location_fakes.dart';

final AppUser _me = AppUser(
  uid: 'me',
  name: 'Riya',
  email: 'riya@example.com',
  role: AuthRole.user,
  createdAt: DateTime(2026, 1, 1),
  isOnline: true,
);

/// Home with no protected people, Protected Person with no guardian: the two
/// Guardian-specific empty states.
Widget _app(Widget home, {double textScale = 1.0}) => ProviderScope(
      overrides: [
        ...locationOverrides(),
        currentAppUserProvider.overrideWith((ref) async => _me),
        guardianRelationshipsProvider
            .overrideWith((ref) => Stream.value(<GuardianRelationship>[])),
        myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(null)),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: home,
      ),
    );

Widget _plain(Widget child) => MaterialApp(
      theme: AppTheme.dark(),
      home: Scaffold(body: Center(child: child)),
    );

void _size(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

String _asset(WidgetTester tester, Finder shield) {
  final SvgPicture svg = tester.widget<SvgPicture>(
    find.descendant(of: shield, matching: find.byType(SvgPicture)),
  );
  return (svg.bytesLoader as SvgAssetLoader).assetName;
}

ColorFilter? _filter(WidgetTester tester, Finder shield) => tester
    .widget<SvgPicture>(find.descendant(of: shield, matching: find.byType(SvgPicture)))
    .colorFilter;

/// Every semantics label on screen, flattened.
List<String> _labels(WidgetTester tester) {
  final List<String> out = <String>[];
  void visit(SemanticsNode node) {
    final String label = node.getSemanticsData().label;
    if (label.isNotEmpty) out.add(label);
    node.visitChildren((SemanticsNode child) {
      visit(child);
      return true;
    });
  }

  visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return out;
}

Finder get _emptyShield => find.descendant(
      of: find.byType(EmptyState),
      matching: find.byType(GuardianShield),
    );

void main() {
  group('GuardianShield', () {
    testWidgets('outline by default, filled on request, both from the existing '
        'shield assets', (tester) async {
      await tester.pumpWidget(_plain(const Column(children: <Widget>[
        GuardianShield(key: Key('outline')),
        GuardianShield(key: Key('filled'), filled: true),
      ])));

      expect(_asset(tester, find.byKey(const Key('outline'))), GuardianIcons.home);
      expect(_asset(tester, find.byKey(const Key('filled'))), GuardianIcons.homeFilled);
    });

    testWidgets('takes size and colour from IconTheme, like an Icon', (tester) async {
      await tester.pumpWidget(_plain(const IconTheme(
        data: IconThemeData(size: 32, color: AppColors.textSecondary),
        child: GuardianShield(),
      )));

      expect(tester.getSize(find.byType(GuardianShield)), const Size(32, 32));
      expect(_filter(tester, find.byType(GuardianShield)),
          const ColorFilter.mode(AppColors.textSecondary, BlendMode.srcIn));
    });

    testWidgets('explicit size and colour win; no gradient, glow or shadow',
        (tester) async {
      await tester.pumpWidget(_plain(
        const GuardianShield(size: 40, color: AppColors.primary, filled: true),
      ));

      expect(tester.getSize(find.byType(GuardianShield)), const Size(40, 40));
      expect(_filter(tester, find.byType(GuardianShield)),
          const ColorFilter.mode(AppColors.primary, BlendMode.srcIn));
      expect(
        find.descendant(
          of: find.byType(GuardianShield),
          matching: find.byWidgetPredicate((Widget w) =>
              w is DecoratedBox || w is Container || w is PhysicalModel),
        ),
        findsNothing,
      );
    });

    testWidgets('decorative by default: nothing is announced', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_plain(const GuardianShield()));

      expect(_labels(tester), isEmpty);
      handle.dispose();
    });

    testWidgets('meaningful when labelled: announced once, as an image', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_plain(const GuardianShield(semanticLabel: 'Guardian')));

      expect(_labels(tester), <String>['Guardian']);
      expect(tester.getSemantics(find.byType(GuardianShield)),
          isSemantics(label: 'Guardian', isImage: true));
      handle.dispose();
    });
  });

  group('EmptyState glyph', () {
    testWidgets('a glyph takes the icon slot at the icon size: 24 compact, 32 '
        'centred', (tester) async {
      await tester.pumpWidget(_plain(const Column(children: <Widget>[
        EmptyState(key: Key('compact'), compact: true, glyph: GuardianShield(), title: 'A'),
        EmptyState(key: Key('block'), glyph: GuardianShield(), title: 'B'),
      ])));

      Size sizeIn(String key) => tester.getSize(find.descendant(
          of: find.byKey(Key(key)), matching: find.byType(GuardianShield)));
      expect(sizeIn('compact'), const Size(24, 24));
      expect(sizeIn('block'), const Size(32, 32));
      expect(
        _filter(tester, find.byType(GuardianShield).first),
        const ColorFilter.mode(AppColors.textSecondary, BlendMode.srcIn),
      );
    });

    testWidgets('without a glyph the Material icon is unchanged', (tester) async {
      await tester.pumpWidget(_plain(
        const EmptyState(compact: true, icon: Icons.tune_rounded, title: 'A'),
      ));

      final Icon icon = tester.widget<Icon>(find.byIcon(Icons.tune_rounded));
      expect(tester.getSize(find.byIcon(Icons.tune_rounded)), const Size(24, 24));
      expect(IconTheme.of(tester.element(find.byIcon(Icons.tune_rounded))).color,
          AppColors.textSecondary);
      expect(icon.size, isNull, reason: 'size comes from the EmptyState');
      expect(find.byType(GuardianShield), findsNothing);
    });

    testWidgets('compact: the glyph sits at the start of the row, aligned with '
        'the title top', (tester) async {
      await tester.pumpWidget(_plain(const SizedBox(
        width: 320,
        child: EmptyState(compact: true, glyph: GuardianShield(), title: 'Title', message: 'm'),
      )));

      final Rect glyph = tester.getRect(find.byType(GuardianShield));
      final Rect title = tester.getRect(find.text('Title'));
      expect(glyph.top, title.top);
      expect(glyph.right + AppSpacing.md, title.left);
    });
  });

  group('Where the shield is used', () {
    testWidgets('Home empty state uses the Guardian shield, not a Material shield',
        (tester) async {
      _size(tester, 390, 844);
      await tester.pumpWidget(_app(const DashboardScreen()));
      await tester.pumpAndSettle();

      expect(find.text('No one connected yet'), findsOneWidget);
      expect(_emptyShield, findsOneWidget);
      expect(_asset(tester, _emptyShield), GuardianIcons.home);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
      expect(find.byIcon(Icons.shield), findsNothing);
    });

    testWidgets('Protected Person empty state uses the Guardian shield', (tester) async {
      _size(tester, 390, 844);
      await tester.pumpWidget(_app(const ProtectedHomeScreen()));
      await tester.pumpAndSettle();

      expect(find.text('No guardian connected yet'), findsOneWidget);
      expect(_emptyShield, findsOneWidget);
      expect(_asset(tester, _emptyShield), GuardianIcons.home);
      expect(find.byIcon(Icons.shield_outlined), findsNothing);
    });

    testWidgets('Auth mark is the filled Guardian shield in Guardian blue', (tester) async {
      _size(tester, 390, 844);
      await tester.pumpWidget(ProviderScope(child: _plain(const LoginScreen())));
      await tester.pumpAndSettle();

      final Finder mark = find.descendant(
        of: find.byType(GuardianLogo),
        matching: find.byType(GuardianShield),
      );
      expect(mark, findsOneWidget);
      expect(_asset(tester, mark), GuardianIcons.homeFilled);
      expect(_filter(tester, mark), const ColorFilter.mode(AppColors.primary, BlendMode.srcIn));
    });
  });

  group('Ordinary icons stay Material', () {
    testWidgets('Home: adding someone keeps its Material icon', (tester) async {
      _size(tester, 390, 844);
      await tester.pumpWidget(_app(const DashboardScreen()));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(HomePage), matching: find.byIcon(Icons.person_add_alt_1_rounded)),
        findsOneWidget,
      );
    });

    testWidgets('Protected Person: actions keep Material icons',
        (tester) async {
      _size(tester, 390, 1200);
      await tester.pumpWidget(_app(const ProtectedHomeScreen()));
      await tester.pumpAndSettle();
      final Finder home = find.byType(ProtectedHomePage);
      expect(
        find.descendant(
          of: home,
          matching: find.byWidgetPredicate((Widget w) =>
              w is Icon && <IconData>[Icons.qr_code_scanner_rounded, Icons.keyboard_rounded].contains(w.icon)),
        ),
        findsOneWidget,
      );
      expect(find.descendant(of: home, matching: find.byIcon(Icons.group_outlined)), findsOneWidget);
      // Only the empty state carries the shield; the actions don't.
      expect(find.byType(GuardianShield), findsOneWidget);
    });

    testWidgets('Login: field and password utility icons are unchanged', (tester) async {
      _size(tester, 390, 844);
      await tester.pumpWidget(ProviderScope(child: _plain(const LoginScreen())));
      await tester.pumpAndSettle();
      for (final IconData icon in <IconData>[
        Icons.alternate_email_rounded,
        Icons.lock_rounded,
        Icons.visibility_rounded,
      ]) {
        expect(find.byIcon(icon), findsOneWidget, reason: '$icon');
      }
      expect(find.byType(GuardianShield), findsOneWidget, reason: 'the mark only');
    });
  });

  group('Semantics', () {
    for (final (String name, Widget screen, String title) in <(String, Widget, String)>[
      ('Home', const DashboardScreen(), 'No one connected yet'),
      ('Protected Person', const ProtectedHomeScreen(), 'No guardian connected yet'),
    ]) {
      testWidgets('$name: the empty state is read once, as its text, with no '
          'shield announcement', (tester) async {
        final SemanticsHandle handle = tester.ensureSemantics();
        _size(tester, 390, 1200);
        await tester.pumpWidget(_app(screen));
        await tester.pumpAndSettle();

        final List<String> labels = _labels(tester);
        expect(labels.where((String l) => l.contains(title)), hasLength(1), reason: '$labels');
        expect(labels.where((String l) => l.toLowerCase().contains('shield')), isEmpty,
            reason: '$labels');
        handle.dispose();
      });
    }

    testWidgets('Login: the brand is announced once, as "Guardian"', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      _size(tester, 390, 844);
      await tester.pumpWidget(ProviderScope(child: _plain(const LoginScreen())));
      await tester.pumpAndSettle();

      final List<String> labels = _labels(tester);
      expect(labels.where((String l) => l == 'Guardian'), hasLength(1), reason: '$labels');
      expect(labels.where((String l) => l.toLowerCase().contains('shield') ||
          l.toLowerCase().contains('logo')), isEmpty, reason: '$labels');
      handle.dispose();
    });
  });

  group('Layout', () {
    for (final (String name, Widget screen) in <(String, Widget)>[
      ('Home', const DashboardScreen()),
      ('Protected Person', const ProtectedHomeScreen()),
    ]) {
      for (final (double w, double h) in <(double, double)>[(320, 640), (390, 844)]) {
        for (final double scale in <double>[1.6, 2.0]) {
          testWidgets('$name at ${w.toInt()}px, ${scale}x: the glyph keeps its '
              'size and stays on screen', (tester) async {
            _size(tester, w, h);
            await tester.pumpWidget(_app(screen, textScale: scale));
            await tester.pumpAndSettle();

            expect(tester.takeException(), isNull);
            final Rect glyph = tester.getRect(_emptyShield);
            expect(glyph.size, const Size(24, 24));
            expect(glyph.left, greaterThanOrEqualTo(0));
            expect(glyph.right, lessThanOrEqualTo(w));
          });
        }
      }

      for (final double w in <double>[480, 1280, 1920]) {
        testWidgets('$name on Windows ${w.toInt()}px: glyph aligned with its '
            'section', (tester) async {
          _size(tester, w, 900);
          await tester.pumpWidget(_app(screen));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          final Rect glyph = tester.getRect(_emptyShield);
          final Rect section = tester.getRect(
              find.ancestor(of: _emptyShield, matching: find.byType(EmptyState)));
          expect(glyph.size, const Size(24, 24));
          expect(glyph.left, section.left);
        });
      }
    }
  });
}
