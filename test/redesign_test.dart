import 'dart:async';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/constants/guardian_icons.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/pages/home_page.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_floating_button.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_halo.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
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

GuardianRelationship _relationship() => GuardianRelationship(
      id: 'rel_1',
      guardianUid: 'guardian_1',
      protectedPersonUid: 'me',
      status: RelationshipStatus.accepted,
      role: RelationshipRole.spouse,
      initiatedBy: 'guardian_1',
      createdAt: DateTime(2026, 3, 1),
      acceptedAt: DateTime(2026, 3, 2),
      updatedAt: DateTime(2026, 3, 2),
    );

Widget _app(
  Widget home, {
  List overrides = const [],
  bool reduceMotion = false,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      ...locationOverrides(),
      currentAppUserProvider.overrideWith((ref) async => _me),
      ...overrides,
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
      home: home,
    ),
  );
}

void _setPhoneSize(WidgetTester tester) {
  tester.view.physicalSize = const Size(1170, 2532); // 390 x 844 @3x
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
}

String _activeAsset(WidgetTester tester) =>
    tester.widget<GuardianFloatingButton>(find.byType(GuardianFloatingButton)).outlineAsset;

/// Long-press the docked button, drag horizontally in steps, release.
Future<void> _haloDrag(WidgetTester tester, double dx) async {
  final TestGesture gesture =
      await tester.startGesture(tester.getCenter(find.byType(GuardianFloatingButton)));
  await tester.pump(kLongPressTimeout + const Duration(milliseconds: 50));
  await tester.pump(); // Halo mounts and subscribes to the drag stream
  expect(find.byType(GuardianHalo), findsOneWidget);

  const int steps = 10;
  for (int i = 0; i < steps; i++) {
    await gesture.moveBy(Offset(dx / steps, 0));
    await tester.pump(const Duration(milliseconds: 16));
  }
  await gesture.up();
  await tester.pumpAndSettle();
}

void main() {
  group('Guardian dashboard + Halo (behaviour preserved)', () {
    List dashboardOverrides() => [
          guardianRelationshipsProvider.overrideWith(
            (ref) => Stream.value(<GuardianRelationship>[]),
          ),
        ];

    testWidgets('long-press + drag left selects the next destination', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(const DashboardScreen(), overrides: dashboardOverrides()));
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.home);

      // One step of the wheel, with a little to spare.
      final double step = GuardianHalo.stepTravel + 4;
      await _haloDrag(tester, -step);

      expect(find.byType(GuardianHalo), findsNothing);
      expect(_activeAsset(tester), GuardianIcons.location);
      expect(tester.takeException(), isNull);
    });

    testWidgets('dragging right from Home wraps around to Settings and opens the sheet',
        (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(const DashboardScreen(), overrides: dashboardOverrides()));
      await tester.pumpAndSettle();

      await _haloDrag(tester, GuardianHalo.stepTravel + 4);

      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Log out'), findsOneWidget);
      // Settings is a sheet, so the committed page stays Home.
      expect(_activeAsset(tester), GuardianIcons.home);
    });

    testWidgets('Home is one tap away inside the open wheel', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(const DashboardScreen(), overrides: dashboardOverrides()));
      await tester.pumpAndSettle();

      await _haloDrag(tester, -GuardianHalo.stepTravel * 4); // to Alert
      expect(_activeAsset(tester), GuardianIcons.alert);

      await tester.tap(find.byType(GuardianFloatingButton));
      await tester.pumpAndSettle();
      await tester.tap(find.descendant(
        of: find.byType(GuardianHalo),
        matching: find.byKey(const ValueKey<HaloItem>(HaloItem.home)),
      ));
      await tester.pumpAndSettle();
      expect(_activeAsset(tester), GuardianIcons.home);
    });

    testWidgets('no fake live data or no-op affordances remain', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(const DashboardScreen(), overrides: dashboardOverrides()));
      await tester.pumpAndSettle();

      for (final String fake in <String>[
        'Sarah',
        'Protected',
        'Online',
        'GPS Active',
        '81%',
        'Contact 1',
        'SEND ALERT',
        'View All',
        'Dark Â· Placeholder',
        'Coming Soon',
        'Under Development',
      ]) {
        expect(find.text(fake), findsNothing, reason: '"$fake" should be gone');
      }

      // With no one connected, each page says so and offers no dead controls.
      expect(find.text('No one to alert yet'), findsOneWidget);
      expect(find.text('Send alert'), findsNothing);
      expect(find.text('No one to message yet'), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.text('No one to ask yet'), findsOneWidget);
    });

    testWidgets('lays out without overflow on a wide desktop window', (tester) async {
      tester.view.physicalSize = const Size(1600, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(_app(const DashboardScreen(), overrides: dashboardOverrides()));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  group('Guardian Home states', () {
    testWidgets('loading shows a skeleton, then the empty state', (tester) async {
      _setPhoneSize(tester);
      final StreamController<List<GuardianRelationship>> controller = StreamController();
      addTearDown(controller.close);

      await tester.pumpWidget(_app(
        const DashboardScreen(),
        overrides: [
          guardianRelationshipsProvider.overrideWith((ref) => controller.stream),
        ],
      ));
      // Let the first-load reveal finish (the skeleton keeps breathing).
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.bySemanticsLabel('Loading'), findsWidgets);

      controller.add(<GuardianRelationship>[]);
      await tester.pumpAndSettle();
      expect(find.text('No one connected yet'), findsOneWidget);
    });

    testWidgets('error shows an inline error with retry', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        overrides: [
          guardianRelationshipsProvider.overrideWith(
            (ref) => Stream<List<GuardianRelationship>>.error(Exception('offline')),
          ),
        ],
      ));
      await tester.pumpAndSettle();
      expect(find.text('Couldn\'t load protected people'), findsOneWidget);
      expect(find.text('Try again'), findsWidgets);
    });

    testWidgets('a real relationship renders with honest unknown values', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        overrides: [
          guardianRelationshipsProvider.overrideWith(
            (ref) => Stream.value(<GuardianRelationship>[_relationship()]),
          ),
        ],
      ));
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(HomePage), matching: find.text('Spouse')),
        findsOneWidget,
      );
      // Their location sharing is known (off), so one sentence says so.
      expect(find.text(ProtectedPersonCard.sharingOffMessage), findsOneWidget);
      expect(find.text('Not available yet'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion: loading skeleton is static, so the page settles',
        (tester) async {
      _setPhoneSize(tester);
      final StreamController<List<GuardianRelationship>> controller = StreamController();
      addTearDown(controller.close);

      await tester.pumpWidget(_app(
        const DashboardScreen(),
        reduceMotion: true,
        overrides: [
          guardianRelationshipsProvider.overrideWith((ref) => controller.stream),
        ],
      ));
      // Would time out if any loop (skeleton, reveal) kept running.
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel('Loading'), findsWidgets);
    });
  });

  group('Protected Person', () {
    // Their other pages stay mounted behind Home.
    Finder onHome(Finder f) => find.descendant(of: find.byType(ProtectedHomePage), matching: f);

    testWidgets('shows the guardian from the relationship\'s identity projection',
        (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(
        const ProtectedHomeScreen(),
        overrides: [
          myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(
                _relationship().copyWith(
                  guardianDisplayName: 'Arjun',
                  guardianEmail: 'arjun@example.com',
                ),
              )),
        ],
      ));
      await tester.pumpAndSettle();

      expect(onHome(find.text('Arjun')), findsOneWidget);
      // Nothing that could read as live presence.
      expect(find.text('Connected'), findsNothing);
      expect(find.textContaining('Placeholder'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('empty state when no guardian is connected', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(
        const ProtectedHomeScreen(),
        overrides: [
          myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(null)),
        ],
      ));
      await tester.pumpAndSettle();
      expect(find.text('No guardian connected yet'), findsOneWidget);
    });

    testWidgets('a relationship without identity (older record) falls back without '
        'failing the section', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(
        const ProtectedHomeScreen(),
        overrides: [
          myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(_relationship())),
        ],
      ));
      await tester.pumpAndSettle();
      expect(onHome(find.text('Your guardian')), findsOneWidget);
    });
  });

  group('Large text (1.6x)', () {
    testWidgets('Home with a relationship, and Alert, do not overflow', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(
        const DashboardScreen(),
        textScale: 1.6,
        overrides: [
          guardianRelationshipsProvider.overrideWith(
            (ref) => Stream.value(<GuardianRelationship>[_relationship()]),
          ),
        ],
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('Protected Person screen does not overflow', (tester) async {
      _setPhoneSize(tester);
      await tester.pumpWidget(_app(
        const ProtectedHomeScreen(),
        textScale: 1.6,
        overrides: [
          myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(_relationship())),
        ],
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  test('no GSAP / web animation dependency was added', () {
    // Guards the pubspec contract from the redesign brief.
    const List<String> banned = <String>['gsap', 'framer', 'motion', 'lottie_web'];
    // Tests run from the package root.
    final String pubspec = File('pubspec.yaml').readAsStringSync();
    for (final String name in banned) {
      expect(RegExp('^\\s+$name\\s*:', multiLine: true).hasMatch(pubspec), isFalse,
          reason: '$name must not be a dependency');
    }
  });
}
