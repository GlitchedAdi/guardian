import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/alerts/presentation/protected_alert_screen.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/presentation/connection_screen.dart';
import 'package:guardian/features/family/presentation/family_shell.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/family/repositories/relationship_repository.dart';
import 'package:guardian/features/messaging/presentation/conversation_screen.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';

import 'family_fakes.dart';
import 'location_fakes.dart';

const String guardianUid = 'g1';
const String protectedUid = 'p1';

GuardianRelationship connection(
  String id, {
  String protectedName = 'Meera',
  String guardianName = 'Arjun',
  RelationshipRole role = RelationshipRole.parent,
  RelationshipStatus status = RelationshipStatus.accepted,
}) =>
    GuardianRelationship(
      id: id,
      guardianUid: guardianUid,
      protectedPersonUid: protectedUid,
      status: status,
      role: role,
      initiatedBy: guardianUid,
      createdAt: DateTime(2026, 3, 1),
      acceptedAt: DateTime(2026, 3, 2),
      updatedAt: DateTime(2026, 3, 2),
      guardianDisplayName: guardianName,
      guardianEmail: 'arjun@example.com',
      protectedPersonDisplayName: protectedName,
    );

class FakeRelationships implements RelationshipRepository {
  FakeRelationships(this.byId);

  final Map<String, GuardianRelationship> byId;
  final List<String> ended = <String>[];
  Object? failWith;

  /// Shows a connection as ended at once, as Firestore does on this device.
  bool endsLocally = false;
  final StreamController<void> _changes = StreamController<void>.broadcast();

  @override
  Stream<GuardianRelationship?> watchRelationship(String id) async* {
    yield byId[id];
    yield* _changes.stream.map((_) => byId[id]);
  }

  @override
  Future<void> endConnection(String id) async {
    ended.add(id);
    if (endsLocally) {
      byId[id] = connection(id, status: RelationshipStatus.removed);
      _changes.add(null);
    }
    if (failWith != null) throw failWith!;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The real screens and routes for one signed-in person, on fakes.
class FamilyApp {
  FamilyApp({
    this.asGuardian = true,
    List<GuardianRelationship>? connections,
    this.alsoProtectedBy,
    this.alsoProtects,
    String? at,
    this.textScale = 1,
    this.extra = const <Override>[],
    this.relationshipRepository,
  })  : connections = connections ?? <GuardianRelationship>[connection('r1')],
        at = at ?? (asGuardian ? '/user' : '/protected');

  final bool asGuardian;

  /// The other side, for someone who is both.
  final GuardianRelationship? alsoProtectedBy;
  final GuardianRelationship? alsoProtects;
  final List<GuardianRelationship> connections;
  final String at;
  final double textScale;
  final List<Override> extra;

  /// Replaces [relationships] when a test needs its own.
  final RelationshipRepository? relationshipRepository;

  final FakeMessages messages = FakeMessages();
  final FakeAlerts alerts = FakeAlerts();
  final FakeBattery battery = FakeBattery();
  final FakeBatterySource batterySource = FakeBatterySource();
  final FakePhotos photos = FakePhotos();
  FakePhotoSource photoSource = FakePhotoSource();
  final FakeLocationRepository locations = FakeLocationRepository();
  final FakeDeviceLocationSource device = FakeDeviceLocationSource();
  late final FakeRelationships relationships =
      FakeRelationships(<String, GuardianRelationship>{for (final r in connections) r.id: r});

  late final GoRouter router = GoRouter(
    initialLocation: at,
    routes: <RouteBase>[
      ShellRoute(builder: (_, _, Widget child) => FamilyShell(child: child), routes: <RouteBase>[
      GoRoute(path: '/user', name: 'user', builder: (_, _) => const DashboardScreen()),
      GoRoute(path: '/protected', name: 'protected', builder: (_, _) => const ProtectedHomeScreen()),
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

  Future<void> pump(WidgetTester tester, {Size size = const Size(390, 844), bool settle = true}) async {
    tester.view.physicalSize = size * tester.view.devicePixelRatio;
    addTearDown(tester.view.reset);
    final AppUser me = AppUser(
      uid: asGuardian ? guardianUid : protectedUid,
      name: asGuardian ? 'Arjun' : 'Meera',
      email: asGuardian ? 'arjun@example.com' : 'meera@example.com',
      role: AuthRole.user,
      createdAt: DateTime(2026),
      isOnline: true,
    );
    await tester.pumpWidget(ProviderScope(
      overrides: <Override>[
        ...locationOverrides(
          repository: locations,
          source: device,
          family: familyOverrides(
            messages: messages, alerts: alerts, battery: battery, batterySource: batterySource,
            photos: photos, photoSource: photoSource,
            guardians: asGuardian ? <GuardianRelationship>[?alsoProtectedBy] : connections,
          ),
        ),
        relationshipRepositoryProvider.overrideWithValue(relationshipRepository ?? relationships),
        currentAppUserProvider.overrideWith((ref) async => me),
        guardianRelationshipsProvider.overrideWith(
            (ref) => Stream.value(asGuardian ? connections : <GuardianRelationship>[?alsoProtects])),
        myGuardianRelationshipProvider
            .overrideWith((ref) => Stream.value(asGuardian ? alsoProtectedBy : connections.firstOrNull)),
        createdInvitationsProvider.overrideWith((ref) => Stream.value(const <GuardianRelationship>[])),
        pendingInvitationsProvider.overrideWith((ref) => Stream.value(const <GuardianRelationship>[])),
        ...extra,
      ],
      child: MaterialApp.router(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.dark(),
        routerConfig: router,
        builder: (BuildContext context, Widget? child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
      ),
    ));
    if (settle) await tester.pumpAndSettle();
  }

  /// Chooses a destination the way a screen reader does.
  static Future<void> goTo(WidgetTester tester, String destination) async {
    final Semantics button = tester.widget<Semantics>(
      find.byWidgetPredicate((Widget w) => w is Semantics && w.properties.label == 'Guardian navigation'),
    );
    button.properties.customSemanticsActions!.entries
        .singleWhere((e) => e.key.label == 'Go to $destination')
        .value();
    await tester.pumpAndSettle();
  }
}
