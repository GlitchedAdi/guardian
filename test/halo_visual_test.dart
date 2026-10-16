import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/constants/guardian_icons.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/guardian_icon.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_floating_button.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_halo.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';

// Phase 9: the Halo's Night Watch treatment. Guardian light is a thin blue
// ring, never glass blur, a gradient or a glow; geometry is unchanged.

Widget _app() => ProviderScope(
      overrides: [
        currentAppUserProvider.overrideWith((ref) async => AppUser(
              uid: 'me',
              name: 'Riya',
              email: 'riya@example.com',
              role: AuthRole.user,
              createdAt: DateTime(2026, 1, 1),
              isOnline: true,
            )),
        guardianRelationshipsProvider
            .overrideWith((ref) => Stream.value(<GuardianRelationship>[])),
      ],
      child: MaterialApp(theme: AppTheme.dark(), home: const DashboardScreen()),
    );

Future<void> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(390, 844);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(_app());
  await tester.pumpAndSettle();
}

Future<void> _openHalo(WidgetTester tester) async {
  // Tab until the Halo button has focus (Home's own controls come first).
  for (int i = 0; i < 10; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pumpAndSettle();
    if (FocusManager.instance.primaryFocus?.debugLabel == 'Guardian navigation') break;
  }
  await tester.sendKeyEvent(LogicalKeyboardKey.enter);
  await tester.pumpAndSettle();
  expect(find.byType(GuardianHalo), findsOneWidget);
}

/// Every BoxDecoration painted inside [scope].
List<BoxDecoration> _decorations(WidgetTester tester, Finder scope) => <BoxDecoration>[
      for (final Widget w in tester.widgetList(find.descendant(
        of: scope,
        matching: find.byWidgetPredicate((Widget w) => w is Container || w is AnimatedContainer),
      )))
        if ((w is Container ? w.decoration : (w as AnimatedContainer).decoration)
            case final BoxDecoration d)
          d,
    ];

/// The docked button's disc (its AnimatedContainer; the inner Container it
/// builds carries the same decoration).
BoxDecoration _disc(WidgetTester tester) => tester
    .widgetList<AnimatedContainer>(find.descendant(
      of: find.byType(GuardianFloatingButton),
      matching: find.byType(AnimatedContainer),
    ))
    .map((AnimatedContainer c) => c.decoration)
    .whereType<BoxDecoration>()
    .singleWhere((BoxDecoration d) => d.border != null);

/// A Halo circle of the given diameter.
Finder _haloCircle(double diameter) => find.descendant(
      of: find.byType(GuardianHalo),
      matching: find.byWidgetPredicate((Widget w) =>
          w is Container &&
          w.constraints?.maxWidth == diameter &&
          w.constraints?.maxHeight == diameter &&
          w.decoration is BoxDecoration),
    );

void main() {
  group('Docked button', () {
    testWidgets('a solid near-black disc: no glass blur, gradient or glow',
        (tester) async {
      await _pump(tester);
      final Finder button = find.byType(GuardianFloatingButton);

      expect(find.descendant(of: button, matching: find.byType(BackdropFilter)), findsNothing);
      for (final BoxDecoration d in _decorations(tester, button)) {
        expect(d.gradient, isNull);
        // The only shadow is the floating-layer lift (near-black), never blue.
        expect(d.boxShadow ?? AppShadows.elevated, AppShadows.elevated);
      }

      final BoxDecoration disc = _disc(tester);
      expect(disc.color, AppColors.surfaceContainerHigh);
      expect(disc.color!.a, 1.0, reason: 'opaque, not glass');
      expect(disc.boxShadow, AppShadows.elevated);
    });

    testWidgets('Guardian light is a thin blue ring that brightens while held',
        (tester) async {
      await _pump(tester);
      Border ring() => _disc(tester).border! as Border;

      expect(ring().top.color, AppColors.primary.withValues(alpha: 0.32));
      expect(ring().top.width, 1.6);

      final TestGesture gesture =
          await tester.startGesture(tester.getCenter(find.byType(GuardianFloatingButton)));
      await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
      await tester.pumpAndSettle();
      expect(ring().top.color, AppColors.primary.withValues(alpha: 0.55));
      await gesture.up();
      await tester.pumpAndSettle();
    });

    testWidgets('target, disc and glyph keep their sizes; glyph is the text colour',
        (tester) async {
      await _pump(tester);
      final Finder button = find.byType(GuardianFloatingButton);

      expect(tester.getSize(button), const Size(92, 92));
      expect(tester.getCenter(button), const Offset(390 / 2, 844 - 32 - 46));
      final Finder glyph = find.descendant(of: button, matching: find.byType(GuardianIcon));
      expect(tester.getSize(glyph), const Size(34, 34));
      expect(tester.widget<GuardianIcon>(glyph).color, AppColors.textPrimary);
      expect(tester.widget<GuardianIcon>(glyph).showGlow, isFalse);
    });
  });

  group('Open Halo', () {
    testWidgets('no glow anywhere; the only blur is the background scrim', (tester) async {
      await _pump(tester);
      await _openHalo(tester);
      final Finder halo = find.byType(GuardianHalo);

      final List<BackdropFilter> blurs = tester
          .widgetList<BackdropFilter>(find.descendant(of: halo, matching: find.byType(BackdropFilter)))
          .toList();
      expect(blurs, hasLength(1));
      expect(blurs.single.filter, ImageFilter.blur(sigmaX: 8, sigmaY: 8));

      for (final BoxDecoration d in _decorations(tester, halo)) {
        expect(d.boxShadow, anyOf(isNull, isEmpty));
        expect(d.gradient, isNull);
      }
      for (final GuardianIcon icon
          in tester.widgetList<GuardianIcon>(find.descendant(of: halo, matching: find.byType(GuardianIcon)))) {
        expect(icon.showGlow, isFalse);
      }
    });

    testWidgets('preview circle: same place and size, solid, with a Guardian-blue '
        'ring', (tester) async {
      await _pump(tester);
      await _openHalo(tester);

      final Finder preview = _haloCircle(96);
      expect(tester.getRect(preview), Rect.fromLTWH(390 / 2 - 48, 844 - 220 - 96, 96, 96));
      final BoxDecoration d = tester.widget<Container>(preview).decoration! as BoxDecoration;
      expect(d.color, AppColors.surfaceContainerHigh);
      expect((d.border! as Border).top.color, AppColors.primary.withValues(alpha: 0.55));
      expect((d.border! as Border).top.width, 1.5);
    });

    testWidgets('dock: same place and size, solid surface, standard hairline', (tester) async {
      await _pump(tester);
      await _openHalo(tester);

      final List<Rect> docks = tester.widgetList<Container>(_haloCircle(800)).map((Container c) =>
          tester.getRect(find.byWidget(c))).toList();
      expect(docks, everyElement(Rect.fromLTWH(390 / 2 - 400, 844 + 650 - 800, 800, 800)));

      final List<BoxDecoration> decorations = tester
          .widgetList<Container>(_haloCircle(800))
          .map((Container c) => c.decoration! as BoxDecoration)
          .toList();
      expect(decorations.where((BoxDecoration d) => d.color == AppColors.surface), hasLength(1));
      expect(
        decorations.where((BoxDecoration d) =>
            d.border != null && (d.border! as Border).top.color == AppColors.borderDefault),
        hasLength(1),
      );
    });

    testWidgets('the chosen destination is bright; the others are quieter', (tester) async {
      await _pump(tester);
      await _openHalo(tester);

      Color colorOf(String asset) => tester
          .widget<GuardianIcon>(find.descendant(
            of: find.byType(GuardianHalo),
            matching: find.byWidgetPredicate((Widget w) => w is GuardianIcon && w.outlineAsset == asset),
          ))
          .color;

      expect(colorOf(GuardianIcons.home), AppColors.textPrimary);
      expect(colorOf(GuardianIcons.location), AppColors.textSecondary);
      expect(colorOf(GuardianIcons.settings), AppColors.textSecondary);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(colorOf(GuardianIcons.location), AppColors.textPrimary);
      expect(colorOf(GuardianIcons.home), AppColors.textSecondary);
    });
  });
}
