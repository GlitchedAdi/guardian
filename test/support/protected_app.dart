import 'package:flutter/material.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:guardian/features/alerts/presentation/protected_alert_screen.dart';
import 'package:guardian/features/background_alerts/background_alerts.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/family/presentation/connection_screen.dart';
import 'package:guardian/features/family/presentation/family_shell.dart';
import 'package:guardian/features/messaging/presentation/conversation_screen.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';
import 'package:guardian/features/sharing/presentation/sharing_screen.dart';

import 'family_app.dart';
import 'map_fakes.dart';

/// [FamilyApp] with the Sharing screen, no map network, and a device that
/// can't listen while closed unless [phone] says otherwise.
class ProtectedApp extends FamilyApp {
  ProtectedApp({
    super.asGuardian = false,
    super.connections,
    super.alsoProtects,
    super.alsoProtectedBy,
    super.at,
    super.textScale,
    BackgroundAlertsPlatform? phone,
    FakeTiles? tiles,
    List<Override> extra = const <Override>[],
  }) : super(extra: <Override>[
          (tiles ?? FakeTiles()).override,
          backgroundAlertsPlatformProvider.overrideWithValue(phone),
          ...extra,
        ]);

  @override
  // ignore: overridden_fields
  late final GoRouter router = GoRouter(
    initialLocation: at,
    routes: <RouteBase>[
      ShellRoute(builder: (_, _, Widget child) => FamilyShell(child: child), routes: <RouteBase>[
        GoRoute(path: '/user', name: 'user', builder: (_, _) => const DashboardScreen()),
        GoRoute(path: '/protected', name: 'protected', builder: (_, _) => const ProtectedHomeScreen()),
        GoRoute(path: '/sharing', name: 'sharing', builder: (_, _) => const SharingScreen()),
        GoRoute(path: '/alert', name: 'alert', builder: (_, _) => const ProtectedAlertScreen()),
        GoRoute(
          path: '/conversation/:id',
          name: 'conversation',
          builder: (_, GoRouterState s) => ConversationScreen(relationshipId: s.pathParameters['id']!),
        ),
        GoRoute(
          path: '/family/connection/:id',
          name: 'connection',
          builder: (_, GoRouterState s) => ConnectionScreen(relationshipId: s.pathParameters['id']!),
        ),
      ]),
    ],
  );

  /// Opens Settings from the wheel, the way a screen reader does.
  static Future<void> openSettings(WidgetTester tester) async {
    final Semantics button = tester.widget<Semantics>(
      find.byWidgetPredicate((Widget w) => w is Semantics && w.properties.label == 'Guardian navigation'),
    );
    button.properties.customSemanticsActions!.entries
        .singleWhere((e) => e.key.label == 'Open Settings')
        .value();
    await tester.pumpAndSettle();
  }
}

/// Everything on [page] only: the wheel keeps every page mounted.
Finder onPage(Type page, Finder what) =>
    find.descendant(of: find.byType(page, skipOffstage: false), matching: what);

/// The pages a test may want to be exact about.
extension Controls on WidgetTester {
  Future<void> tapText(Type page, String text) async {
    await ensureVisible(onPage(page, find.text(text)));
    await pumpAndSettle();
    await tap(onPage(page, find.text(text)));
    await pumpAndSettle();
  }
}
