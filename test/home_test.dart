import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/widgets/dashboard_page_frame.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_floating_button.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';

import 'support/location_fakes.dart';

final AppUser _me = AppUser(
  uid: 'me',
  name: 'Riya',
  email: 'riya@example.com',
  role: AuthRole.user,
  createdAt: DateTime(2026, 1, 1),
  isOnline: true,
);

/// acceptedAt and updatedAt are deliberately different dates so a test can
/// prove updatedAt is never presented as a safety update.
GuardianRelationship _rel({
  String id = 'r1',
  RelationshipRole role = RelationshipRole.spouse,
  DateTime? acceptedAt,
}) =>
    GuardianRelationship(
      id: id,
      guardianUid: 'me',
      protectedPersonUid: 'p_$id',
      status: RelationshipStatus.accepted,
      role: role,
      initiatedBy: 'me',
      createdAt: DateTime(2026, 3, 1),
      acceptedAt: acceptedAt ?? DateTime(2026, 3, 2),
      updatedAt: DateTime(2026, 4, 9),
    );

Widget _home(
  List<GuardianRelationship> relationships, {
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      ...locationOverrides(),
      currentAppUserProvider.overrideWith((ref) async => _me),
      guardianRelationshipsProvider.overrideWith((ref) => Stream.value(relationships)),
    ],
    child: MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const DashboardScreen(),
    ),
  );
}

void _size(WidgetTester tester, double width, double height) {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

const String _nothingShared = 'Location, last update and battery aren\'t available yet.';

void main() {
  group('Home: honest data from the existing relationship stream', () {
    testWidgets('shows who (role), relationship date, unknown status and one '
        'collapsed unavailable line', (tester) async {
      _size(tester, 390, 844);
      await tester.pumpWidget(_home(<GuardianRelationship>[_rel()]));
      await tester.pumpAndSettle();

      expect(find.text('Spouse'), findsOneWidget);
      expect(find.text('Connected since Mar 2, 2026'), findsOneWidget);
      expect(find.text('Status unknown'), findsOneWidget);
      // Phase 13: their location sharing is known (off), so it says so.
      expect(find.text(ProtectedPersonCard.sharingOffMessage), findsOneWidget);
      expect(find.text('No activity yet'), findsOneWidget);
    });

    testWidgets('no fake live data or dead affordances', (tester) async {
      _size(tester, 390, 844);
      await tester.pumpWidget(_home(<GuardianRelationship>[_rel()]));
      await tester.pumpAndSettle();

      for (final String fake in <String>[
        'Online', 'Offline', 'Safe', 'Connected', 'Protected', 'Sarah',
        'GPS Active', 'Just now', 'Last seen', 'Last update', 'View All',
        'Not available yet',
      ]) {
        expect(find.text(fake), findsNothing, reason: '"$fake" must not appear');
      }
      // No percentages or relative times anywhere on Home.
      expect(find.textContaining('%'), findsNothing);
      expect(find.textContaining('min ago'), findsNothing);
      // updatedAt (Apr 9) is a record timestamp, never a safety update.
      expect(find.textContaining('Apr 9'), findsNothing);
    });

    testWidgets('role "other" reads as "Protected person"; missing acceptedAt '
        'shows no date rather than a made-up one', (tester) async {
      _size(tester, 390, 844);
      final GuardianRelationship noDate = GuardianRelationship(
        id: 'r2', guardianUid: 'me', protectedPersonUid: 'p2',
        status: RelationshipStatus.accepted, role: RelationshipRole.other,
        initiatedBy: 'me', createdAt: DateTime(2026, 3, 1), updatedAt: DateTime(2026, 4, 9),
      );
      await tester.pumpWidget(_home(<GuardianRelationship>[noDate]));
      await tester.pumpAndSettle();

      expect(find.text('Protected person'), findsOneWidget);
      expect(find.textContaining('Connected since'), findsNothing);
    });

    testWidgets('several people render as separate cards in stream order', (tester) async {
      _size(tester, 390, 1400);
      await tester.pumpWidget(_home(<GuardianRelationship>[
        _rel(id: 'a', role: RelationshipRole.child),
        _rel(id: 'b', role: RelationshipRole.parent),
      ]));
      await tester.pumpAndSettle();

      expect(find.byType(ProtectedPersonCard), findsNWidgets(2));
      expect(tester.getTopLeft(find.text('Child')).dy,
          lessThan(tester.getTopLeft(find.text('Parent')).dy));
    });
  });

  group('ProtectedPersonCard hierarchy', () {
    Widget card(ProtectedPersonCard c) => MaterialApp(
          theme: AppTheme.dark(),
          home: Scaffold(body: SingleChildScrollView(child: c)),
        );

    testWidgets('identity, then status, then details, top to bottom', (tester) async {
      await tester.pumpWidget(card(const ProtectedPersonCard(
        title: 'Spouse', subtitle: 'Connected since Mar 2, 2026')));
      double y(String t) => tester.getTopLeft(find.text(t)).dy;

      expect(y('Spouse'), lessThan(y('Connected since Mar 2, 2026')));
      expect(y('Connected since Mar 2, 2026'), lessThan(y('Status unknown')));
      expect(y('Status unknown'), lessThan(y(_nothingShared)));
    });

    testWidgets('is read as one summary, in hierarchy order', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(card(const ProtectedPersonCard(
        title: 'Spouse', subtitle: 'Connected since Mar 2, 2026')));

      final String label = tester.getSemantics(find.byType(ProtectedPersonCard)).label;
      final List<int> order = <String>[
        'Spouse', 'Connected since Mar 2, 2026', 'Status unknown', _nothingShared,
      ].map(label.indexOf).toList();
      expect(order.every((int i) => i >= 0), isTrue, reason: label);
      expect(order, List<int>.of(order)..sort(), reason: label);
      handle.dispose();
    });

    testWidgets('when some real values exist: recency, then location, then '
        'battery; missing ones stay honest', (tester) async {
      // Component-level only: Home itself has no such data source today.
      await tester.pumpWidget(card(ProtectedPersonCard(
        title: 'Riya',
        name: 'Riya',
        lastUpdated: DateTime.now().subtract(const Duration(minutes: 3)),
      )));
      double y(String t) => tester.getTopLeft(find.text(t)).dy;

      expect(find.text(_nothingShared), findsNothing);
      expect(y('Last update'), lessThan(y('Location')));
      expect(y('Location'), lessThan(y('Battery')));
      expect(find.text('3 min ago'), findsOneWidget);
      expect(find.text('Not available yet'), findsNWidgets(2));
      // Status stays unknown unless real status is passed.
      expect(find.text('Status unknown'), findsOneWidget);
    });

    testWidgets('stale recency reads "Last seen" with text, not colour alone', (tester) async {
      await tester.pumpWidget(card(ProtectedPersonCard(
        title: 'Riya',
        lastUpdated: DateTime.now().subtract(const Duration(minutes: 40)),
      )));
      expect(find.text('Last seen'), findsOneWidget);
      expect(find.text('40 min ago'), findsOneWidget);
    });
  });

  group('Home layout', () {
    for (final (double w, double h) in <(double, double)>[(320, 640), (390, 844)]) {
      for (final double scale in <double>[1.6, 2.0]) {
        testWidgets('no overflow at ${w.toInt()}px, ${scale}x text', (tester) async {
          _size(tester, w, h);
          await tester.pumpWidget(_home(<GuardianRelationship>[_rel()], textScale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('Spouse'), findsOneWidget);
        });
      }
    }

    for (final double w in <double>[480, 1280, 1920]) {
      testWidgets('Windows ${w.toInt()}px: no overflow, content capped', (tester) async {
        _size(tester, w, 900);
        await tester.pumpWidget(_home(<GuardianRelationship>[_rel()]));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        final double cardWidth = tester.getSize(find.byType(ProtectedPersonCard)).width;
        expect(cardWidth, lessThanOrEqualTo(DashboardLayout.maxContentWidth));
        // Centred in the window.
        final double cardCentre = tester.getCenter(find.byType(ProtectedPersonCard)).dx;
        expect(cardCentre, closeTo(w / 2, 1));
      });
    }

    testWidgets('scrolled to the end, the last content clears the docked button',
        (tester) async {
      _size(tester, 390, 700);
      await tester.pumpWidget(_home(<GuardianRelationship>[_rel()], textScale: 1.6));
      await tester.pumpAndSettle();

      final Finder homeScroll = find.ancestor(
        of: find.text('No activity yet'),
        matching: find.byType(SingleChildScrollView),
      );
      await tester.drag(homeScroll, const Offset(0, -3000));
      await tester.pumpAndSettle();

      final RenderBox lastText = tester.renderObject<RenderBox>(find.textContaining('Arrivals, departures'));
      final double lastBottom = lastText.localToGlobal(Offset(0, lastText.size.height)).dy;
      final double buttonTop = tester.getTopLeft(find.byType(GuardianFloatingButton)).dy;
      expect(lastBottom, lessThan(buttonTop));
    });
  });
}
