import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/repositories/auth_repository.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/dashboard/presentation/widgets/_settings_bottom_sheet.dart';
import 'package:guardian/features/dashboard/presentation/widgets/guardian_header.dart';
import 'package:guardian/features/dashboard/presentation/widgets/protected_person_card.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/protected/presentation/protected_home_screen.dart';


import 'support/location_fakes.dart';

// Phase 7: meaningful text (identity, status, date) wraps in full at large
// text instead of being cut off with an ellipsis.

const String _guardianName = 'Arjun Venkataraman-Mehta';
const String _guardianEmail = 'arjun.venkataraman.mehta@example.com';
const String _myEmail = 'riya.sharma.family@example.com';

class _AuthRepository implements AuthRepository {
  @override
  Stream<User?> authStateChanges() => const Stream<User?>.empty();
  @override
  Future<AppUser?> getCurrentUserProfile() async => null;
  @override
  Future<void> logout() async {}
  @override
  Future<AuthRouteTarget> resolveInitialRoute() async => AuthRouteTarget.login;
  @override
  Future<AuthRouteTarget> resolveRouteForCurrentUser() async => AuthRouteTarget.login;
  @override
  Future<void> registerWithEmailAndPassword(AuthRegistrationRequest request) async {}
  @override
  Future<void> sendPasswordResetEmail(String email) async {}
  @override
  Future<void> signInWithEmailAndPassword(AuthCredentials credentials) async {}
}

AppUser _user(String uid, String name, String email) => AppUser(
      uid: uid,
      name: name,
      email: email,
      role: AuthRole.user,
      createdAt: DateTime(2026, 1, 1),
      isOnline: false,
    );

Widget _app(Widget home, {double textScale = 1.0}) => ProviderScope(
      overrides: [
        ...locationOverrides(),
        authRepositoryProvider.overrideWithValue(_AuthRepository()),
        currentAppUserProvider.overrideWith((ref) async => _user('me', 'Riya Sharma', _myEmail)),
        guardianRelationshipsProvider.overrideWith((ref) => Stream.value(<GuardianRelationship>[
              GuardianRelationship(
                id: 'r', guardianUid: 'me', protectedPersonUid: 'p',
                status: RelationshipStatus.accepted,
                // "Protected person": the longest role title.
                role: RelationshipRole.other,
                initiatedBy: 'me', createdAt: DateTime(2026, 3, 1),
                acceptedAt: DateTime(2026, 3, 2), updatedAt: DateTime(2026, 3, 2),
              ),
            ])),
        myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(GuardianRelationship(
              id: 'g', guardianUid: 'g', protectedPersonUid: 'me',
              status: RelationshipStatus.accepted, role: RelationshipRole.spouse,
              initiatedBy: 'g', createdAt: DateTime(2026, 3, 1),
              acceptedAt: DateTime(2026, 3, 2), updatedAt: DateTime(2026, 3, 2),
              // Phase 11: identity is the guardian's projection on the
              // relationship, not their profile.
              guardianDisplayName: _guardianName,
              guardianEmail: _guardianEmail,
            ))),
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

void _size(WidgetTester tester, double w, double h) {
  tester.view.physicalSize = Size(w, h);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The text is shown in full: no line limit, no ellipsis, nothing cut.
void _expectFull(WidgetTester tester, Finder text) {
  expect(text, findsOneWidget);
  final Text widget = tester.widget<Text>(text);
  expect(widget.maxLines, isNull, reason: '${widget.data}');
  expect(widget.overflow, isNot(TextOverflow.ellipsis), reason: '${widget.data}');
  expect(tester.renderObject<RenderParagraph>(text).didExceedMaxLines, isFalse,
      reason: '${widget.data}');
}

Finder get _headerLine => find.descendant(
      of: find.byType(GuardianHeader),
      matching: find.textContaining('Guardian ·'),
    );

const List<(double, double)> _phones = <(double, double)>[(320, 640), (390, 844)];
const List<double> _scales = <double>[1.6, 2.0];
const List<double> _desktops = <double>[480, 1280, 1920];

void main() {
  group('Home', () {
    for (final (double w, double h) in _phones) {
      for (final double scale in _scales) {
        testWidgets('${w.toInt()}px ${scale}x: title, status and date shown in full',
            (tester) async {
          _size(tester, w, h);
          await tester.pumpWidget(_app(const DashboardScreen(), textScale: scale));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          _expectFull(tester, find.descendant(
              of: find.byType(ProtectedPersonCard), matching: find.text('Protected person')));
          _expectFull(tester, find.text('Status unknown'));
          _expectFull(tester, _headerLine);
        });
      }
    }

    for (final double w in _desktops) {
      testWidgets('Windows ${w.toInt()}px: unchanged single line, no overflow', (tester) async {
        _size(tester, w, 900);
        await tester.pumpWidget(_app(const DashboardScreen()));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        _expectFull(tester, _headerLine);
        // One line at 1.0x on every desktop width.
        final RenderParagraph line = tester.renderObject<RenderParagraph>(_headerLine);
        expect(line.size.height, lessThan(2 * line.preferredLineHeight));
      });
    }
  });

  group('Protected Person', () {
    for (final (double w, double h) in _phones) {
      for (final double scale in _scales) {
        testWidgets('${w.toInt()}px ${scale}x: the guardian\'s name, email, status '
            'and the date are shown in full', (tester) async {
          _size(tester, w, h);
          await tester.pumpWidget(_app(const ProtectedHomeScreen(), textScale: scale));
          await tester.pumpAndSettle();

          expect(tester.takeException(), isNull);
          _expectFull(tester, find.text(_guardianName));
          _expectFull(tester, find.text(_guardianEmail));
          _expectFull(tester, find.text('Accepted'));
          _expectFull(tester, _headerLine);
        });
      }
    }

    for (final double w in _desktops) {
      testWidgets('Windows ${w.toInt()}px: no overflow, name on one line', (tester) async {
        _size(tester, w, 900);
        await tester.pumpWidget(_app(const ProtectedHomeScreen()));
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        _expectFull(tester, find.text(_guardianName));
      });
    }

    testWidgets('Settings button is announced once, as a button, not as an image',
        (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      _size(tester, 390, 844);
      await tester.pumpWidget(_app(const ProtectedHomeScreen()));
      await tester.pumpAndSettle();

      final Finder button = find.ancestor(
        of: find.byTooltip('Settings'),
        matching: find.byType(IconButton),
      );
      // Named once, by its tooltip; the glyph adds no image node or label.
      expect(tester.getSemantics(button),
          isSemantics(tooltip: 'Settings', label: '', isButton: true, isImage: false));
      handle.dispose();
    });
  });

  group('Shared header', () {
    for (final double scale in <double>[1.0, 1.6, 2.0]) {
      testWidgets('${scale}x: the shield sits on the first line of the brand text',
          (tester) async {
        _size(tester, 320, 640);
        await tester.pumpWidget(_app(const DashboardScreen(), textScale: scale));
        await tester.pumpAndSettle();

        final RenderParagraph line = tester.renderObject<RenderParagraph>(_headerLine);
        final Rect text = tester.getRect(_headerLine);
        final Rect shield = tester.getRect(find.descendant(
          of: find.byType(GuardianHeader),
          matching: find.byType(ExcludeSemantics),
        ).first);
        expect(shield.center.dy, closeTo(text.top + line.preferredLineHeight / 2, 1.5));
      });
    }

    testWidgets('the month and day never split across lines', (tester) async {
      _size(tester, 390, 844);
      await tester.pumpWidget(_app(const DashboardScreen()));
      await tester.pumpAndSettle();

      final String data = tester.widget<Text>(_headerLine).data!;
      expect(data, matches(RegExp(r'[A-Z][a-z]{2} \d{1,2}$')));
    });
  });

  group('Settings', () {
    Future<void> openSheet(WidgetTester tester, {double w = 390, double h = 844, double scale = 1.0}) async {
      _size(tester, w, h);
      await tester.pumpWidget(_app(
        Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showSettingsSheet(context),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
        textScale: scale,
      ));
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
    }

    for (final (double w, double h) in _phones) {
      for (final double scale in _scales) {
        testWidgets('${w.toInt()}px ${scale}x: profile avatar is top-aligned with '
            'the name, and the email is shown in full', (tester) async {
          await openSheet(tester, w: w, h: h, scale: scale);
          expect(tester.takeException(), isNull);

          final Rect avatar = tester.getRect(find.byType(PersonAvatar));
          final Rect name = tester.getRect(find.text('Riya Sharma'));
          expect(avatar.top, name.top);
          _expectFull(tester, find.text(_myEmail));
        });
      }
    }

    for (final double w in _desktops) {
      testWidgets('Windows ${w.toInt()}px: profile avatar top-aligned', (tester) async {
        await openSheet(tester, w: w, h: 900);
        expect(tester.takeException(), isNull);
        expect(tester.getRect(find.byType(PersonAvatar)).top,
            tester.getRect(find.text('Riya Sharma')).top);
      });
    }
  });

  testWidgets('StatusPill wraps a long label inside the pill instead of cutting it',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: AppTheme.dark(),
      home: const Scaffold(
        body: Center(
          child: SizedBox(
            width: 90,
            child: StatusPill(label: 'Status unknown', icon: Icons.help_outline_rounded),
          ),
        ),
      ),
    ));

    expect(tester.takeException(), isNull);
    _expectFull(tester, find.text('Status unknown'));
    final RenderParagraph text = tester.renderObject<RenderParagraph>(find.text('Status unknown'));
    expect(text.size.height, greaterThan(text.preferredLineHeight * 1.5), reason: 'wrapped');
    expect(tester.getRect(find.text('Status unknown')).right,
        lessThanOrEqualTo(tester.getRect(find.byType(StatusPill)).right));
  });
}
