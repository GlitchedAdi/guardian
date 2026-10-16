import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';

import 'support/location_fakes.dart';

const String _connected =
    'In Guardian, your guardian sees only that you\'re connected and since when.';
const String _notConnected =
    'You\'re not connected to a guardian, so there\'s nothing for a guardian to see.';
// Phase 13: location can now be shared, so the note names only what can't.
const String _notSupported = 'Guardian doesn\'t support sharing battery or activity yet.';

final AppUser _me = AppUser(
  uid: 'me', name: 'Riya', email: 'riya@example.com', role: AuthRole.user,
  createdAt: DateTime(2026, 1, 1), isOnline: true,
);

/// Phase 11: the guardian's identity is their own projection on the
/// relationship (guardianDisplayName / guardianEmail), not their profile.
GuardianRelationship _rel({
  String initiatedBy = 'g1',
  RelationshipRole role = RelationshipRole.child,
  bool accepted = true,
  String? guardianName = 'Arjun',
  String? guardianEmail = 'arjun@example.com',
}) =>
    GuardianRelationship(
      id: 'r1', guardianUid: 'g1', protectedPersonUid: 'me',
      status: RelationshipStatus.accepted, role: role, initiatedBy: initiatedBy,
      createdAt: DateTime(2026, 3, 1),
      acceptedAt: accepted ? DateTime(2026, 3, 2) : null,
      updatedAt: DateTime(2026, 4, 9),
      guardianDisplayName: guardianName,
      guardianEmail: guardianEmail,
    );

Widget _screen({
  required Stream<GuardianRelationship?> relationship,
  double textScale = 1.0,
}) {
  return ProviderScope(
    overrides: [
      ...locationOverrides(),
      currentAppUserProvider.overrideWith((ref) async => _me),
      myGuardianRelationshipProvider.overrideWith((ref) => relationship),
    ],
    child: MaterialApp(
      theme: AppTheme.dark(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
        child: child!,
      ),
      home: const ProtectedHomeScreen(),
    ),
  );
}

void _size(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

void main() {
  group("Identity (the guardian's projection on the relationship)", () {
    testWidgets('name, then email as a second line', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(relationship: Stream.value(_rel())));
      await tester.pumpAndSettle();
      expect(find.text('Arjun'), findsOneWidget);
      expect(find.text('arjun@example.com'), findsOneWidget);
    });

    testWidgets('no name: the real email is the identity', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(
        relationship: Stream.value(_rel(guardianName: '  ')),
      ));
      await tester.pumpAndSettle();
      expect(find.text('arjun@example.com'), findsOneWidget);
      expect(find.text('Your guardian'), findsNothing);
    });

    testWidgets('no identity on the relationship (older record): neutral "Your '
        'guardian", nothing invented', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(
        relationship: Stream.value(_rel(guardianName: null, guardianEmail: null)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Your guardian'), findsOneWidget);
      expect(find.textContaining('@'), findsNothing);
    });

    testWidgets('missing identity never fails the section', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(
        relationship: Stream.value(_rel(guardianName: null, guardianEmail: null)),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Your guardian'), findsOneWidget);
      expect(find.text('Accepted'), findsOneWidget);
      expect(find.text('Couldn\'t load your guardian'), findsNothing);
    });

    testWidgets('relationship role is not shown (its direction is ambiguous)', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(relationship: Stream.value(_rel(role: RelationshipRole.child))));
      await tester.pumpAndSettle();
      expect(find.textContaining('Child'), findsNothing);
    });
  });

  group('Relationship / consent facts', () {
    testWidgets('guardian-initiated request', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(relationship: Stream.value(_rel(initiatedBy: 'g1'))));
      await tester.pumpAndSettle();
      expect(find.text('Request sent by your guardian'), findsOneWidget);
      expect(find.text('Connected since Mar 2, 2026'), findsOneWidget);
      expect(find.text('Accepted'), findsOneWidget);
    });

    testWidgets('self-initiated request', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(relationship: Stream.value(_rel(initiatedBy: 'me'))));
      await tester.pumpAndSettle();
      expect(find.text('Request sent by you'), findsOneWidget);
    });

    testWidgets('unknown initiator and missing date: nothing is claimed', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(
        relationship: Stream.value(_rel(initiatedBy: 'admin_7', accepted: false)),
      ));
      await tester.pumpAndSettle();
      expect(find.textContaining('Request sent'), findsNothing);
      expect(find.textContaining('Connected since'), findsNothing);
    });
  });

  group('Sharing statement per relationship state', () {
    testWidgets('connected: scoped statement + three "Not shared" rows', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(relationship: Stream.value(_rel())));
      await tester.pumpAndSettle();
      expect(find.text(_connected), findsOneWidget);
      expect(find.text('Not shared'), findsNWidgets(3));
      expect(find.text(_notSupported), findsOneWidget);
    });

    testWidgets('no guardian: empty state and "nothing to see" statement', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(relationship: Stream.value(null)));
      await tester.pumpAndSettle();
      expect(find.text('No guardian connected yet'), findsOneWidget);
      expect(find.text(_notConnected), findsOneWidget);
      expect(find.text(_connected), findsNothing);
    });

    testWidgets('error: inline error, no statement about the relationship', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(
        relationship: Stream<GuardianRelationship?>.error(Exception('offline')),
      ));
      await tester.pumpAndSettle();
      expect(find.text('Couldn\'t load your guardian'), findsOneWidget);
      expect(find.text(_connected), findsNothing);
      expect(find.text(_notConnected), findsNothing);
      // What Guardian supports is still true regardless.
      expect(find.text('Not shared'), findsNWidgets(3));
    });

    testWidgets('loading: skeleton, no statement yet', (tester) async {
      _size(tester, 390, 1000);
      final StreamController<GuardianRelationship?> c = StreamController();
      addTearDown(c.close);
      await tester.pumpWidget(_screen(relationship: c.stream));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.bySemanticsLabel('Loading'), findsWidgets);
      expect(find.text(_connected), findsNothing);
      expect(find.text(_notConnected), findsNothing);
    });
  });

  group('Honesty', () {
    testWidgets('no fake live state and no fake controls', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(relationship: Stream.value(_rel())));
      await tester.pumpAndSettle();

      for (final String fake in <String>[
        'Online', 'Offline', 'Live', 'Connected', 'Safe', 'Sharing',
        'Sharing location', 'Last seen', 'Last update', 'Just now',
      ]) {
        expect(find.text(fake), findsNothing, reason: '"$fake" must not appear');
      }
      expect(find.textContaining('%'), findsNothing);
      expect(find.textContaining('min ago'), findsNothing);
      expect(find.textContaining('Apr 9'), findsNothing); // updatedAt never shown
      // Phase 13: the one real control is location sharing, and it starts
      // off (no consent stored); nothing else is switchable.
      expect(find.byType(Switch), findsOneWidget);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      expect(find.text('Off. Your guardian can\'t see your location.'), findsOneWidget);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(Radio<Object>), findsNothing);
    });

    testWidgets('no guardian: no controls at all', (tester) async {
      _size(tester, 390, 1000);
      await tester.pumpWidget(_screen(relationship: Stream.value(null)));
      await tester.pumpAndSettle();
      expect(find.byType(Switch), findsNothing);
      expect(find.text('Nothing to switch on or off yet'), findsOneWidget);
    });
  });

  group('Accessibility', () {
    testWidgets('guardian card is one summary in reading order', (tester) async {
      _size(tester, 390, 1000);
      final SemanticsHandle handle = tester.ensureSemantics();
      await tester.pumpWidget(_screen(relationship: Stream.value(_rel())));
      await tester.pumpAndSettle();

      final String label = tester.getSemantics(find.text('Arjun')).label;
      final List<int> order = <String>[
        'Arjun', 'arjun@example.com', 'Accepted',
        'Connected since Mar 2, 2026', 'Request sent by your guardian',
      ].map(label.indexOf).toList();
      expect(order.every((int i) => i >= 0), isTrue, reason: label);
      expect(order, List<int>.of(order)..sort(), reason: label);
      handle.dispose();
    });

    testWidgets('sections read in order: protected by, what is seen, controls', (tester) async {
      _size(tester, 390, 1400);
      await tester.pumpWidget(_screen(relationship: Stream.value(_rel())));
      await tester.pumpAndSettle();
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      expect(y('Protected by'), lessThan(y('What your guardian can see')));
      expect(y('What your guardian can see'), lessThan(y('Your controls')));
      expect(y(_connected), lessThan(y('Location')));
    });

    testWidgets('Settings is reachable by keyboard and labelled', (tester) async {
      _size(tester, 390, 1000);
      FocusManager.instance.highlightStrategy = FocusHighlightStrategy.alwaysTraditional;
      addTearDown(() => FocusManager.instance.highlightStrategy = FocusHighlightStrategy.automatic);

      await tester.pumpWidget(_screen(relationship: Stream.value(_rel())));
      await tester.pumpAndSettle();
      expect(find.byTooltip('Settings'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pump();
      final BuildContext? focused = FocusManager.instance.primaryFocus?.context;
      expect(focused, isNotNull);
      expect(focused!.findAncestorWidgetOfExactType<IconButton>()?.tooltip, 'Settings');
    });
  });

  group('Layout', () {
    for (final (double w, double h) in <(double, double)>[(320, 640), (390, 844)]) {
      for (final double scale in <double>[1.6, 2.0]) {
        testWidgets('no overflow at ${w.toInt()}px, ${scale}x text', (tester) async {
          _size(tester, w, h);
          await tester.pumpWidget(_screen(relationship: Stream.value(_rel()), textScale: scale));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }

    for (final double w in <double>[480, 1280, 1920]) {
      testWidgets('Windows ${w.toInt()}px: no overflow, content capped and centred', (tester) async {
        _size(tester, w, 1000);
        await tester.pumpWidget(_screen(relationship: Stream.value(_rel())));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final Finder section = find.ancestor(
          of: find.text('Not shared').first,
          matching: find.byType(Container),
        ).first;
        expect(tester.getSize(section).width, lessThanOrEqualTo(640));
        expect(tester.getCenter(section).dx, closeTo(w / 2, 1));
      });
    }
  });
}
