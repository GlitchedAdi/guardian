import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/repositories/auth_repository.dart';
import 'package:guardian/features/dashboard/presentation/widgets/_settings_bottom_sheet.dart';

class _AuthRepository implements AuthRepository {
  _AuthRepository({this.failLogout = false});

  final bool failLogout;
  int logoutCalls = 0;

  @override
  Future<void> logout() async {
    logoutCalls++;
    if (failLogout) throw const AuthFailure('Network error. Check your connection and retry.');
  }

  @override
  Stream<User?> authStateChanges() => const Stream<User?>.empty();
  @override
  Future<AppUser?> getCurrentUserProfile() async => null;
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

AppUser _user({String name = 'Riya Sharma', String email = 'riya@example.com'}) => AppUser(
      uid: 'me',
      name: name,
      email: email,
      role: AuthRole.user,
      createdAt: DateTime(2026, 1, 1),
      isOnline: true,
    );

/// Opens the real sheet the way the app does: showSettingsSheet(context).
Future<_AuthRepository> _open(
  WidgetTester tester, {
  AppUser? user,
  bool signedInProfile = true,
  bool failLogout = false,
  double width = 390,
  double height = 844,
  double textScale = 1.0,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  final _AuthRepository repo = _AuthRepository(failLogout: failLogout);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(repo),
        currentAppUserProvider.overrideWith(
          (ref) async => signedInProfile ? (user ?? _user()) : null,
        ),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => showSettingsSheet(context),
                child: const Text('Open settings'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open settings'));
  await tester.pumpAndSettle();
  return repo;
}

Finder get _sheet => find.byType(BottomSheet);

/// The visible sheet surface (BottomSheet itself spans the window; the
/// Material 3 640px cap applies inside it).
Finder get _surface =>
    find.descendant(of: _sheet, matching: find.byType(SafeArea)).first;
Finder get _close => find.byTooltip('Close');
Finder get _logout => find.ancestor(of: find.text('Logout'), matching: find.byType(OutlinedButton));

/// Semantics labels in screen-reader traversal order.
List<String> _readingOrder(WidgetTester tester) {
  final List<String> out = <String>[];
  void visit(SemanticsNode node) {
    final SemanticsData data = node.getSemanticsData();
    final String text = <String>[data.label, data.tooltip].where((String s) => s.isNotEmpty).join(' ');
    if (text.isNotEmpty) out.add(text);
    for (final SemanticsNode child
        in node.debugListChildrenInOrder(DebugSemanticsDumpOrder.traversalOrder)) {
      visit(child);
    }
  }

  visit(tester.binding.renderViews.first.owner!.semanticsOwner!.rootSemanticsNode!);
  return out;
}

void main() {
  group('Content (unchanged facts, new hierarchy)', () {
    testWidgets('profile: name with the signed-in email, quiet and static', (tester) async {
      await _open(tester);

      expect(find.text('Profile'), findsOneWidget);
      expect(find.text('Riya Sharma'), findsOneWidget);
      expect(find.text('riya@example.com'), findsOneWidget);
    });

    testWidgets('profile without a name falls back to the email local part, as '
        'before', (tester) async {
      await _open(tester, user: _user(name: ''));
      expect(find.text('riya'), findsOneWidget);
      expect(find.text('riya@example.com'), findsOneWidget);
    });

    testWidgets('profile not loaded: the existing "Signed in" fallback', (tester) async {
      await _open(tester, signedInProfile: false);
      expect(find.text('Signed in'), findsOneWidget);
    });

    testWidgets('every existing row and value is still there, nothing added', (tester) async {
      await _open(tester, height: 1200);

      for (final String text in <String>[
        'Settings', 'Notifications', 'Theme', 'Dark', 'Privacy', 'About',
        'Guardian v1.0.0', 'Logout',
      ]) {
        expect(find.text(text), findsOneWidget, reason: text);
      }
      expect(find.text('Not available yet'), findsNWidgets(2));
      // The obsolete developer relationship row is gone, even in debug builds
      // (tests run in debug); Phase 12 invitations replace it.
      expect(kDebugMode, isTrue);
      expect(find.text('Dev: Test Relationship'), findsNothing);
      expect(find.byIcon(Icons.bug_report_outlined), findsNothing);
      // No new controls: the only interactive things are Close and Logout.
      expect(find.byType(Switch), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(Radio<Object>), findsNothing);
      expect(find.byType(IconButton), findsOneWidget);
      expect(find.byType(OutlinedButton), findsOneWidget);
      expect(find.byType(ListTile), findsNothing);
    });

    testWidgets('order: title, profile, information, Logout', (tester) async {
      await _open(tester, height: 1200);
      double y(String t) => tester.getTopLeft(find.text(t)).dy;

      final List<String> order = <String>[
        'Settings', 'Profile', 'Riya Sharma', 'Notifications', 'Theme', 'Privacy',
        'About', 'Logout',
      ];
      for (int i = 0; i < order.length - 1; i++) {
        expect(y(order[i]), lessThan(y(order[i + 1])), reason: '${order[i]} above ${order[i + 1]}');
      }
    });
  });

  group('Semantics', () {
    testWidgets('reading order matches the visual order', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _open(tester, height: 1200);

      final List<String> order = _readingOrder(tester);
      int from = 0;
      for (final String token in <String>[
        'Settings', 'Close', 'Profile', 'Riya Sharma', 'Notifications',
        'Theme', 'Privacy', 'About', 'Logout',
      ]) {
        final int i = order.indexWhere((String s) => s.contains(token), from);
        expect(i, greaterThanOrEqualTo(0), reason: '"$token" after #$from in $order');
        from = i + 1;
      }
      handle.dispose();
    });

    testWidgets('titles are headings; information is read as one item each and '
        'is not an action', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _open(tester, height: 1200);

      expect(tester.getSemantics(find.text('Settings')), isSemantics(isHeader: true));
      expect(tester.getSemantics(find.text('Profile')), isSemantics(isHeader: true));

      final SemanticsNode profile = tester.getSemantics(find.text('Riya Sharma'));
      expect(profile.label, contains('riya@example.com'), reason: 'one merged summary');
      expect(profile, isSemantics(isButton: false, isFocusable: false));

      for (final (String label, String value) in <(String, String)>[
        ('Notifications', 'Not available yet'),
        ('Theme', 'Dark'),
        ('About', 'Guardian v1.0.0'),
      ]) {
        final SemanticsNode node = tester.getSemantics(find.text(label));
        expect(node.label, contains(value), reason: label);
        expect(node, isSemantics(isButton: false, isFocusable: false), reason: label);
      }
      handle.dispose();
    });

    testWidgets('actions are announced as buttons with clear names', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _open(tester, height: 1200);

      expect(tester.getSemantics(_close), isSemantics(tooltip: 'Close', isButton: true));
      expect(tester.getSemantics(_logout), isSemantics(label: 'Logout', isButton: true));
      handle.dispose();
    });

    testWidgets('icons add no announcements of their own', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _open(tester, height: 1200);

      final List<String> labels = _readingOrder(tester);
      for (final String row in <String>['Notifications', 'Theme', 'Privacy', 'About', 'Logout']) {
        expect(labels.where((String l) => l.contains(row)), hasLength(1), reason: '$row in $labels');
      }
      for (final String word in <String>['icon', 'bell', 'palette', 'shield', 'chevron']) {
        expect(labels.where((String l) => l.toLowerCase().contains(word)), isEmpty,
            reason: '"$word" in $labels');
      }
      handle.dispose();
    });
  });

  group('Dismissal (unchanged ways out, plus a visible Close)', () {
    testWidgets('Close button', (tester) async {
      await _open(tester);
      await tester.tap(_close);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });

    testWidgets('Android system back', (tester) async {
      await _open(tester);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });

    testWidgets('Esc on desktop', (tester) async {
      await _open(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });

    testWidgets('tapping the scrim', (tester) async {
      await _open(tester);
      await tester.tapAt(const Offset(195, 10));
      await tester.pumpAndSettle();
      expect(_sheet, findsNothing);
    });

    testWidgets('Close is at least 48x48 on Android and Windows', (tester) async {
      await _open(tester);
      for (final TargetPlatform platform in <TargetPlatform>[
        TargetPlatform.android,
        TargetPlatform.windows,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        await tester.pumpAndSettle();
        final Size close = tester.getSize(_close);
        expect(close.width, greaterThanOrEqualTo(48), reason: '$platform');
        expect(close.height, greaterThanOrEqualTo(48), reason: '$platform');
        expect(tester.getSize(_logout).height, greaterThanOrEqualTo(48), reason: '$platform');
      }
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('Keyboard', () {
    testWidgets('Tab reaches Close and Logout only, in that order, with visible '
        'focus', (tester) async {
      await _open(tester, height: 1200);

      FocusNode node(Finder f) => Focus.of(tester.element(
            find.descendant(of: f, matching: find.byType(Text)).first,
          ));
      final FocusNode close = Focus.of(tester.element(find.byIcon(Icons.close_rounded)));
      final List<FocusNode> expected = <FocusNode>[close, node(_logout)];

      for (int i = 0; i < expected.length; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus, same(expected[i]), reason: 'Tab #${i + 1}');
      }
      // Focus stays inside the sheet: the next Tab wraps back to Close.
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(close));

      // Logout and Close get the theme's 2px Guardian-blue focus border: the
      // widgets don't override it.
      final ThemeData theme = Theme.of(tester.element(_logout));
      expect(tester.widget<OutlinedButton>(_logout).style?.side, isNull);
      expect(theme.outlinedButtonTheme.style!.side!.resolve(<WidgetState>{WidgetState.focused}),
          const BorderSide(color: AppColors.focus, width: AppColors.focusRingWidth));
    });

    testWidgets('Enter on Logout logs out', (tester) async {
      final _AuthRepository repo = await _open(tester, height: 1200);
      for (int i = 0; i < 2; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repo.logoutCalls, 1);
      expect(_sheet, findsNothing);
    });
  });

  group('Logout (behaviour unchanged)', () {
    testWidgets('closes the sheet and logs out once, with no confirmation step',
        (tester) async {
      final _AuthRepository repo = await _open(tester);
      await tester.tap(_logout);
      await tester.pumpAndSettle();

      expect(repo.logoutCalls, 1);
      expect(_sheet, findsNothing);
      expect(find.byType(AlertDialog), findsNothing);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('a failed logout shows the existing message', (tester) async {
      final _AuthRepository repo = await _open(tester, failLogout: true);
      await tester.tap(_logout);
      await tester.pumpAndSettle();

      expect(repo.logoutCalls, 1);
      expect(find.text('Could not log out. Please try again.'), findsOneWidget);
    });

    testWidgets('uses the error colour (text and icon), never emergency red',
        (tester) async {
      await _open(tester);
      final ButtonStyle style = tester.widget<OutlinedButton>(_logout).style!;
      expect(style.foregroundColor!.resolve(<WidgetState>{}), AppColors.error);
      expect(find.byIcon(Icons.logout_rounded), findsOneWidget);
    });
  });

  group('Layout', () {
    for (final (double w, double h) in <(double, double)>[(320, 640), (390, 844)]) {
      for (final double scale in <double>[1.6, 2.0]) {
        testWidgets('${w.toInt()}px, ${scale}x: no overflow; everything readable '
            'and reachable', (tester) async {
          await _open(tester, width: w, height: h, textScale: scale);
          expect(tester.takeException(), isNull);

          final Rect sheet = tester.getRect(_surface);
          expect(sheet.left, greaterThanOrEqualTo(0));
          expect(sheet.right, lessThanOrEqualTo(w));
          // The title and Close stay put while the content scrolls.
          expect(find.text('Settings').hitTestable(), findsOneWidget);
          expect(_close.hitTestable(), findsOneWidget);

          for (final String text in <String>['Riya Sharma', 'Notifications', 'About', 'Logout']) {
            await tester.ensureVisible(find.text(text));
            await tester.pumpAndSettle();
            expect(find.text(text).hitTestable(), findsOneWidget, reason: text);
          }
          expect(tester.getSize(_logout).height, greaterThanOrEqualTo(48));
        });
      }
    }

    for (final double w in <double>[480, 1280, 1920]) {
      testWidgets('Windows ${w.toInt()}px: a restrained, centred sheet', (tester) async {
        debugDefaultTargetPlatformOverride = TargetPlatform.windows;
        await _open(tester, width: w, height: 900);
        expect(tester.takeException(), isNull);

        final Rect sheet = tester.getRect(_surface);
        expect(sheet.width, lessThanOrEqualTo(640));
        expect(sheet.center.dx, closeTo(w / 2, 1));
        expect(find.text('Logout').hitTestable(), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });
}
