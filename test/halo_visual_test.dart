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

// The Halo's Night Watch treatment: solid surfaces, one blue disc on the current
// choice, everything else dimmed. No glass blur, gradient or glow.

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

/// The docked button's disc.
BoxDecoration _disc(WidgetTester tester) => _decorations(tester, find.byType(GuardianFloatingButton))
    .singleWhere((BoxDecoration d) => d.border != null);

final Finder _halo = find.byType(GuardianHalo);
final Finder _wheel = find.byKey(const ValueKey<String>('halo-disc'));

Finder _item(HaloItem item) =>
    find.descendant(of: _halo, matching: find.byKey(ValueKey<HaloItem>(item)));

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

    testWidgets('a thin blue ring; the icon morphs through a blur when the page '
        'changes', (tester) async {
      await _pump(tester);
      final Border ring = _disc(tester).border! as Border;
      expect(ring.top.color, AppColors.primary.withValues(alpha: 0.32));
      expect(ring.top.width, 1.6);

      final Finder glyphs = find.descendant(
          of: find.byType(GuardianFloatingButton), matching: find.byType(GuardianIcon));
      await _openHalo(tester);
      await tester.tap(_item(HaloItem.location));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(glyphs, findsNWidgets(2), reason: 'one turning into the other');
      expect(
        tester
            .widgetList<ImageFiltered>(find.ancestor(of: glyphs, matching: find.byType(ImageFiltered)))
            .every((ImageFiltered f) => f.enabled),
        isTrue,
      );
      await tester.pumpAndSettle();
      expect(tester.widget<GuardianIcon>(glyphs).outlineAsset, GuardianIcons.location);
      expect(
        tester.widget<ImageFiltered>(find.ancestor(of: glyphs, matching: find.byType(ImageFiltered))).enabled,
        isFalse,
      );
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
    testWidgets('no blur, glow or gradient; the page behind is dimmed', (tester) async {
      await _pump(tester);
      await _openHalo(tester);

      expect(find.descendant(of: _halo, matching: find.byType(BackdropFilter)), findsNothing);
      for (final BoxDecoration d in _decorations(tester, _halo)) {
        expect(d.boxShadow, anyOf(isNull, isEmpty));
        expect(d.gradient, isNull);
      }
      expect(
        tester.widget<ColoredBox>(find.descendant(of: _halo, matching: find.byType(ColoredBox)).first).color,
        AppColors.scrim.withValues(alpha: 0.78),
      );
    });

    testWidgets('one solid disc, centred, reaching down to where the button was', (tester) async {
      await _pump(tester);
      await _openHalo(tester);

      expect(tester.getRect(_wheel), const Rect.fromLTWH(390 / 2 - 160, 844 - 28 - 320, 320, 320));
      final BoxDecoration d = tester.widget<DecoratedBox>(_wheel).decoration as BoxDecoration;
      expect(d.color, AppColors.surfaceContainer);
      expect(d.boxShadow, AppShadows.elevated);
      expect(d.border, isNull);
    });

    testWidgets('only the choice has a disc, at the top, and it is named large in '
        'the middle', (tester) async {
      await _pump(tester);
      await _openHalo(tester);

      double fill(HaloItem item) => _decorations(tester, _item(item)).single.color!.a;
      void expectChoice(HaloItem choice, String label) {
        for (final HaloItemData d in HaloItemData.all) {
          expect(fill(d.item), d.item == choice ? 1 : 0, reason: d.label);
        }
        expect(tester.getCenter(_item(choice)).dx, closeTo(195, 0.5));
        for (final HaloItemData d in HaloItemData.all) {
          if (d.item == choice) continue;
          expect(tester.getCenter(_item(d.item)).dy, greaterThan(tester.getCenter(_item(choice)).dy));
        }
        final Finder name = find.descendant(of: _halo, matching: find.text(label));
        expect(tester.widget<Text>(name).style!.fontSize, 24);
        expect(tester.getCenter(name), offsetMoreOrLessEquals(tester.getCenter(_wheel), epsilon: 1));
      }

      expectChoice(HaloItem.home, 'Home');
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expectChoice(HaloItem.location, 'Location');
    });
  });
}
