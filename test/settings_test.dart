import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/auth/models/models.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/auth/repositories/auth_repository.dart';
import 'package:guardian/features/background_alerts/background_alerts.dart';
import 'package:guardian/features/background_alerts/presentation/background_alerts_setup.dart';
import 'package:guardian/features/battery/battery.dart';
import 'package:guardian/features/dashboard/presentation/widgets/_settings_bottom_sheet.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/providers/family_providers.dart';
import 'package:guardian/features/settings/presentation/privacy_screen.dart';
import 'package:guardian/features/settings/profile_name.dart';

import 'support/family_app.dart';
import 'support/family_fakes.dart';
import 'support/location_fakes.dart';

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

AppUser _user({
  String name = 'Riya Sharma',
  String email = 'riya@example.com',
  AuthRole role = AuthRole.user,
}) =>
    AppUser(
      uid: 'me',
      name: name,
      email: email,
      role: role,
      createdAt: DateTime(2026, 1, 1),
      isOnline: true,
    );

/// Saves any name but "Offline".
class _Names extends ProfileNameUpdater {
  _Names(super.ref);

  @override
  Future<NameChange> update(AppUser me, String name) async =>
      name == 'Offline' ? NameChange.unconfirmed : NameChange.everywhere;
}

/// A phone that can listen while Guardian is closed.
class _Phone implements BackgroundAlertsPlatform {
  _Phone(this.state);

  BackgroundAlertsStatus state;

  @override
  Future<BackgroundAlertsStatus> status() async => state;
  @override
  Future<BackgroundAlertsStatus> turnOn() async => state = const BackgroundAlertsStatus(on: true);
  @override
  Future<BackgroundAlertsStatus> turnOff() async =>
      state = const BackgroundAlertsStatus(dismissed: true);
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Opens the real sheet the way the app does: showSettingsSheet(context).
Future<_AuthRepository> _open(
  WidgetTester tester, {
  AppUser? user,
  bool signedInProfile = true,
  bool failLogout = false,
  BackgroundAlertsStatus? phone,
  List<GuardianRelationship> guardians = const <GuardianRelationship>[],
  FakeBattery? battery,
  bool reducedMotion = false,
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
        profileNameUpdaterProvider.overrideWith(_Names.new),
        backgroundAlertsPlatformProvider.overrideWithValue(phone == null ? null : _Phone(phone)),
        ...locationOverrides(family: familyOverrides(battery: battery, guardians: guardians)),
        myGuardianRelationshipProvider.overrideWith((ref) => Stream.value(guardians.firstOrNull)),
        guardianRelationshipsProvider
            .overrideWith((ref) => Stream.value(const <GuardianRelationship>[])),
      ],
      child: MaterialApp(
        theme: AppTheme.dark(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(textScale), disableAnimations: reducedMotion),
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
Finder get _logout => find.ancestor(of: find.text('Log out'), matching: find.bySubtype<TextButton>());

/// The tappable row or card holding [text].
Finder _row(String text) => find.ancestor(of: find.text(text), matching: find.byType(InkWell)).first;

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
  group('Content', () {
    testWidgets('who is signed in: name and email', (tester) async {
      await _open(tester);
      expect(find.text('Riya Sharma'), findsOneWidget);
      expect(find.text('riya@example.com'), findsOneWidget);
    });

    testWidgets('without a name: the email local part', (tester) async {
      await _open(tester, user: _user(name: ''));
      expect(find.text('riya'), findsOneWidget);
      expect(find.text('riya@example.com'), findsOneWidget);
    });

    testWidgets('profile not loaded: "Signed in", and no name to edit yet', (tester) async {
      await _open(tester, signedInProfile: false);
      expect(find.text('Signed in'), findsOneWidget);
      expect(find.text('Edit name'), findsNothing);
    });

    testWidgets('few rows, in the order people need them, and nothing that does nothing', (tester) async {
      await _open(tester, height: 1200);
      double y(String t) => tester.getTopLeft(find.text(t)).dy;
      const List<String> order = <String>[
        'Settings', 'Riya Sharma', 'Sharing', 'Alerts', 'Privacy', 'About', 'Log out',
      ];
      for (int i = 0; i < order.length - 1; i++) {
        expect(y(order[i]), lessThan(y(order[i + 1])), reason: '${order[i]} above ${order[i + 1]}');
      }
      for (final String gone in <String>['Theme', 'Dark', 'Notifications', 'Not available yet']) {
        expect(find.text(gone), findsNothing, reason: gone);
      }
      // Without push or a listener on this device, it promises no more than it does.
      expect(find.text('They reach this device only while Guardian is open.'), findsOneWidget);
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('Sharing says what is shared right now', (tester) async {
      final List<GuardianRelationship> guardian = <GuardianRelationship>[connection('r1')];
      final FakeBattery battery = FakeBattery();
      await _open(tester, guardians: guardian, battery: battery);
      expect(find.text('Nothing is shared'), findsOneWidget);
      battery.push(() => battery.shares['r1'] = const BatteryShare());
      await tester.pumpAndSettle();
      expect(find.text('Sharing battery'), findsOneWidget);
    });

    testWidgets('an administrator has no family: no Sharing, no Alerts', (tester) async {
      await _open(tester, user: _user(role: AuthRole.admin));
      expect(find.text('Sharing'), findsNothing);
      expect(find.text('Alerts'), findsNothing);
      expect(find.text('Privacy'), findsOneWidget);
    });

    testWidgets('a phone that can listen while closed: its switch replaces the limit', (tester) async {
      await _open(tester, phone: const BackgroundAlertsStatus(), height: 1200);
      expect(find.byType(BackgroundAlertsSettings), findsOneWidget);
      expect(find.text('Alerts'), findsNothing);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    });
  });

  group('Rows', () {
    testWidgets('Privacy and About open, and Back returns to Settings', (tester) async {
      await _open(tester);
      await tester.tap(_row('Privacy'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.tap(_row('About'));
      await tester.pumpAndSettle();
      expect(find.byType(LicensePage), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(_sheet, findsOneWidget);
    });

    testWidgets('the whole profile card edits the name, and pulses only once it is saved', (tester) async {
      await _open(tester);
      Object? pulse() => tester.widget<SuccessPulse>(find.byType(SuccessPulse).first).trigger;
      Future<void> rename(String name) async {
        await tester.tap(find.text('riya@example.com'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), name);
        await tester.tap(find.text('Save'));
        await tester.pumpAndSettle();
      }

      expect(pulse(), isNull);
      await rename('Offline');
      expect(find.textContaining('Not confirmed yet'), findsOneWidget);
      expect(pulse(), isNull);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(pulse(), isNull);
      await rename('Riya Rao');
      expect(find.byType(AlertDialog), findsNothing);
      expect(pulse(), isNotNull);
    });

    testWidgets('reduced motion: opens at once', (tester) async {
      await _open(tester, reducedMotion: true);
      await tester.tap(_close);
      await tester.pump();
      await tester.pump();
      expect(_sheet, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Semantics', () {
    testWidgets('reading order matches the visual order', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _open(tester, height: 1200);

      final List<String> order = _readingOrder(tester);
      int from = 0;
      for (final String token in <String>[
        'Settings', 'Close', 'Riya Sharma', 'Sharing', 'Alerts', 'Privacy', 'About', 'Log out',
      ]) {
        final int i = order.indexWhere((String s) => s.contains(token), from);
        expect(i, greaterThanOrEqualTo(0), reason: '"$token" after #$from in $order');
        from = i + 1;
      }
      handle.dispose();
    });

    testWidgets('each row is one item; only what does something is a button', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _open(tester, height: 1200);

      expect(tester.getSemantics(find.text('Settings')), isSemantics(isHeader: true));
      for (final (String label, String value) in <(String, String)>[
        ('Riya Sharma', 'riya@example.com'),
        ('Sharing', 'What others can see'),
        ('Privacy', 'Who can see what, and for how long'),
        ('About', 'Version 1.0.0 and licences'),
      ]) {
        final SemanticsNode node = tester.getSemantics(find.text(label));
        expect(node.label, contains(value), reason: label);
        expect(node, isSemantics(isButton: true, isFocusable: true), reason: label);
      }
      expect(tester.getSemantics(find.text('Alerts')), isSemantics(isButton: false, isFocusable: false));
      handle.dispose();
    });

    testWidgets('actions are announced as buttons with clear names', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _open(tester, height: 1200);

      expect(tester.getSemantics(_close), isSemantics(tooltip: 'Close', isButton: true));
      expect(tester.getSemantics(_logout), isSemantics(label: 'Log out', isButton: true));
      handle.dispose();
    });

    testWidgets('icons add no announcements of their own', (tester) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      await _open(tester, height: 1200);

      final List<String> labels = _readingOrder(tester);
      for (final String row in <String>['Sharing', 'Alerts', 'Privacy', 'About', 'Log out']) {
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

    testWidgets('every control is at least 48x48 on Android and Windows', (tester) async {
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
        for (final Finder f in <Finder>[_logout, _row('Riya Sharma'), _row('Sharing'), _row('Privacy')]) {
          expect(tester.getSize(f).height, greaterThanOrEqualTo(48), reason: '$platform $f');
        }
      }
      debugDefaultTargetPlatformOverride = null;
    });
  });

  group('Keyboard', () {
    testWidgets('Tab reaches everything, top to bottom, and stays inside the sheet', (tester) async {
      await _open(tester, height: 1200);
      final List<FocusNode> expected = <FocusNode>[
        Focus.of(tester.element(find.byIcon(Icons.close_rounded))),
        for (final String t in <String>['Riya Sharma', 'Sharing', 'Privacy', 'About', 'Log out'])
          Focus.of(tester.element(find.text(t))),
      ];
      for (int i = 0; i < expected.length; i++) {
        await tester.sendKeyEvent(LogicalKeyboardKey.tab);
        await tester.pumpAndSettle();
        expect(FocusManager.instance.primaryFocus, same(expected[i]), reason: 'Tab #${i + 1}');
      }
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      expect(FocusManager.instance.primaryFocus, same(expected.first));
      for (final String t in <String>['Riya Sharma', 'Sharing', 'Privacy', 'About']) {
        expect(find.ancestor(of: find.text(t), matching: find.byType(FocusRing)), findsOneWidget, reason: t);
      }
    });

    testWidgets('Enter on Log out logs out', (tester) async {
      final _AuthRepository repo = await _open(tester, height: 1200);
      Focus.of(tester.element(find.text('Log out'))).requestFocus();
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(repo.logoutCalls, 1);
      expect(_sheet, findsNothing);
    });
  });

  group('Log out', () {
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

    testWidgets('a failed logout says so', (tester) async {
      final _AuthRepository repo = await _open(tester, failLogout: true);
      await tester.tap(_logout);
      await tester.pumpAndSettle();

      expect(repo.logoutCalls, 1);
      expect(find.text('Couldn\'t log out. Try again.'), findsOneWidget);
    });

    testWidgets('uses the error colour (text and icon), never emergency red',
        (tester) async {
      await _open(tester);
      final ButtonStyle style = tester.widget<TextButton>(_logout).style!;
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

          for (final String text in <String>['Riya Sharma', 'Sharing', 'About', 'Log out']) {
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
        expect(find.text('Log out').hitTestable(), findsOneWidget);
        debugDefaultTargetPlatformOverride = null;
      });
    }
  });
}
