// Alerts while Guardian is closed: the app's side. What the service itself
// notifies about is tested in android/app/src/test (NoticeLogicTest).
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:guardian/core/theme/theme.dart';
import 'package:guardian/core/widgets/widgets.dart';
import 'package:guardian/features/alerts/alerts.dart';
import 'package:guardian/features/alerts/presentation/incoming_alert_banner.dart';
import 'package:guardian/features/alerts/presentation/protected_alert_screen.dart';
import 'package:guardian/features/auth/models/app_user.dart';
import 'package:guardian/features/auth/models/auth_role.dart';
import 'package:guardian/features/auth/providers/auth_providers.dart';
import 'package:guardian/features/background_alerts/background_alerts.dart';
import 'package:guardian/features/background_alerts/desktop_notices.dart';
import 'package:guardian/features/background_alerts/presentation/background_alerts_runner.dart';
import 'package:guardian/features/background_alerts/presentation/background_alerts_setup.dart';
import 'package:guardian/features/dashboard/presentation/dashboard_screen.dart';
import 'package:guardian/features/family/models/models.dart';
import 'package:guardian/features/family/services/confirmed_write.dart';
import 'package:guardian/features/messaging/messaging.dart';
import 'package:guardian/features/messaging/presentation/conversation_screen.dart';

import 'support/family_app.dart';

typedef _Step = BackgroundAlertsStep;

class _Phone implements BackgroundAlertsPlatform {
  _Phone({this.on = false, this.dismissed = false, List<_Step>? missing, List<_Step>? steps, this.target})
      : missing = missing ?? <_Step>[],
        steps = steps ?? List<_Step>.of(missing ?? <_Step>[]);

  bool on;
  bool dismissed;
  final List<_Step> missing;
  final List<_Step> steps;
  String? target;
  final List<String> calls = <String>[];

  /// What asking leads to: allowed straight away, or not.
  bool allows = true;
  final StreamController<void> taps = StreamController<void>.broadcast();

  @override
  Future<BackgroundAlertsStatus> status() async =>
      BackgroundAlertsStatus(on: on, dismissed: dismissed, missing: List<_Step>.of(missing), steps: steps);

  @override
  Future<BackgroundAlertsStatus> turnOn() {
    calls.add('on');
    on = true;
    dismissed = false;
    return status();
  }

  @override
  Future<BackgroundAlertsStatus> turnOff() {
    calls.add('off');
    on = false;
    dismissed = true;
    return status();
  }

  @override
  Future<void> dismiss() async {
    calls.add('dismiss');
    dismissed = true;
  }

  @override
  Future<void> request(_Step step) async {
    calls.add('request:${step.name}');
    if (allows) missing.remove(step);
  }

  @override
  Future<void> confirm(_Step step) async {
    calls.add('confirm:${step.name}');
    missing.remove(step);
  }

  @override
  Future<bool> sendTest() async {
    calls.add('test');
    return allows;
  }

  @override
  Future<void> cancelTest() async => calls.add('cancelTest');

  bool shown = true;

  @override
  Future<bool> testShown() async => shown;

  @override
  Future<String?> takeOpen() async {
    final String? taken = target;
    target = null;
    return taken;
  }

  @override
  Stream<void> get opened => taps.stream;
}

class _Desktop implements DesktopNotices {
  final List<String> shown = <String>[];
  final StreamController<String> taps = StreamController<String>.broadcast();

  @override
  Future<void> show({required String title, required String body, required String target, required bool urgent}) async =>
      shown.add('$title|$body|$target|$urgent');

  @override
  Stream<String> get opened => taps.stream;
}

Future<void> _pump(
  WidgetTester tester,
  _Phone? phone,
  Widget child, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reduced = false,
}) async {
  tester.view.physicalSize = size * tester.view.devicePixelRatio;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      backgroundAlertsPlatformProvider.overrideWithValue(phone),
      currentAppUserProvider.overrideWith((ref) async => AppUser(
            uid: 'g1', name: 'Arjun', email: 'arjun@example.com', role: AuthRole.user,
            createdAt: DateTime(2026), isOnline: true,
          )),
    ],
    child: MaterialApp.router(
      theme: AppTheme.dark(),
      // Around the navigator, so it holds for screens opened from here too.
      builder: (_, Widget? app) => MediaQuery(
        data: MediaQueryData(size: size, textScaler: TextScaler.linear(textScale), disableAnimations: reduced),
        child: app!,
      ),
      routerConfig: GoRouter(routes: <RouteBase>[
        GoRoute(path: '/', builder: (_, _) => Scaffold(body: SingleChildScrollView(child: child))),
      ]),
    ),
  ));
  await tester.pumpAndSettle();
}

/// The setup screen, opened from the line on home.
Future<void> _pumpSetup(
  WidgetTester tester,
  _Phone phone, {
  Size size = const Size(390, 844),
  double textScale = 1,
  bool reduced = false,
}) async {
  await _pump(
    tester, phone,
    Builder(
      builder: (BuildContext context) =>
          TextButton(onPressed: () => BackgroundAlertsSetupScreen.open(context), child: const Text('Open')),
    ),
    size: size, textScale: textScale, reduced: reduced,
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

/// They were in the phone's settings, or elsewhere, and are back.
Future<void> _comeBack(WidgetTester tester) async {
  for (final AppLifecycleState state in <AppLifecycleState>[
    AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
}

FamilyAlert _alert(String id, {String message = 'Needs help', Duration age = const Duration(minutes: 2)}) => FamilyAlert(
      id: id, relationshipId: 'r1', senderUid: protectedUid, message: message,
      createdAt: DateTime.now().subtract(age),
    );

void main() {
  group('Status', () {
    test('reads what the phone reports, in the order it is asked for', () {
      final BackgroundAlertsStatus status = BackgroundAlertsStatus.fromMap(<Object?, Object?>{
        'on': true, 'dismissed': false, 'missing': <Object?>['battery', 'overlay', 'something new'],
      });
      expect(status.missing, <_Step>[_Step.overlay, _Step.battery]);
      expect(status.offerOnHome, isTrue);
      expect(status.ready, isFalse);
      expect(BackgroundAlertsStatus.fromMap(const <Object?, Object?>{}).on, isFalse, reason: 'off until chosen');
      const BackgroundAlertsStatus declined = BackgroundAlertsStatus(dismissed: true);
      expect(declined.offerOnHome, isTrue, reason: 'never silent');
      expect(declined.opensSetup, isFalse);
      expect(const BackgroundAlertsStatus.unavailable().offerOnHome, isFalse);
    });

    testWidgets('the real channel: names both sides agree on', (tester) async {
      const MethodChannel channel = MethodChannel('io.github.empi69.guardian/background_alerts');
      final List<(String, Object?)> calls = <(String, Object?)>[];
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        calls.add((call.method, call.arguments));
        return switch (call.method) {
          'status' || 'turnOn' => <String, Object?>{'on': true, 'missing': <String>['lockScreen']},
          'takeOpen' => 'conversation:r1',
          'test' || 'testShown' => true,
          _ => null,
        };
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      final AndroidBackgroundAlerts phone = AndroidBackgroundAlerts();
      expect((await phone.status()).missing, <_Step>[_Step.lockScreen]);
      expect((await phone.turnOn()).on, isTrue);
      await phone.request(_Step.autostart);
      await phone.confirm(_Step.popups);
      expect(await phone.takeOpen(), 'conversation:r1');
      expect(await phone.sendTest(), isTrue);
      await phone.cancelTest();
      expect(await phone.testShown(), isTrue);
      expect(calls.map(((String, Object?) c) => '${c.$1} ${c.$2}'), <String>[
        'status {push: false}', 'turnOn null', 'request autostart', 'confirm popups', 'takeOpen null',
        'test null', 'cancelTest null', 'testShown null',
      ]);
    });
  });

  group('The line on a home screen', () {
    testWidgets('says so for as long as something is missing, also after "Not now"', (tester) async {
      final _Phone phone = _Phone(dismissed: true, missing: <_Step>[_Step.notifications]);
      await _pump(tester, phone, const BackgroundAlertsNotice());
      expect(find.text('Alerts can\'t reach you when Guardian is closed.'), findsOneWidget);
      expect(tester.getSize(find.byType(BackgroundAlertsNotice)).height, inInclusiveRange(56, 120),
          reason: 'compact, even with the wide test font');
      await tester.tap(find.text('Fix'));
      await tester.pumpAndSettle();
      expect(find.byType(BackgroundAlertsSetupScreen), findsOneWidget);
    });

    testWidgets('a permission taken away later brings it back, and doesn\'t claim too much', (tester) async {
      final _Phone phone = _Phone(on: true);
      await _pump(tester, phone, const BackgroundAlertsNotice(padding: EdgeInsets.all(24)));
      expect(tester.getSize(find.byType(BackgroundAlertsNotice)).height, 0);

      phone.missing.add(_Step.overlay);
      await _comeBack(tester);
      expect(find.text('Alerts may be missed when Guardian is closed.'), findsOneWidget,
          reason: 'notifications still work');
      phone.missing.insert(0, _Step.notifications);
      await _comeBack(tester);
      expect(find.text('Alerts can\'t reach you when Guardian is closed.'), findsOneWidget);
    });

    testWidgets('no space where it isn\'t available', (tester) async {
      await _pump(tester, null, const BackgroundAlertsNotice(padding: EdgeInsets.all(24)));
      expect(tester.getSize(find.byType(BackgroundAlertsNotice)).height, 0);
    });
  });

  group('The setup screen', () {
    testWidgets('one step after the other, showing what is done, then a test', (tester) async {
      final _Phone phone = _Phone(missing: <_Step>[_Step.notifications, _Step.overlay, _Step.battery]);
      await _pumpSetup(tester, phone);
      expect(phone.calls, isEmpty, reason: 'nothing is turned on by opening it');
      expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
      expect(find.text('Let Guardian stay awake'), findsOneWidget, reason: 'all that is left is listed');

      // One tap turns it on and asks the first question.
      await tester.tap(find.text('Turn on alerts'));
      await tester.pumpAndSettle();
      expect(phone.calls, <String>['on', 'request:notifications']);
      expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
      expect(find.textContaining('Notifications work.'), findsOneWidget, reason: 'it already helps');

      await tester.tap(find.text('Open phone settings'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle_rounded), findsNWidgets(2));
      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(find.text('Alerts now reach you when Guardian is closed'), findsOneWidget);
      expect(find.text(backgroundAlertsLimits), findsOneWidget, reason: 'says what it can\'t do');

      await tester.tap(find.text('Send a test'));
      await tester.pumpAndSettle();
      expect(phone.calls.last, 'test');
      expect(find.text('Now leave Guardian'), findsOneWidget);
      phone.shown = false;
      await _comeBack(tester);
      expect(find.text('Now leave Guardian'), findsOneWidget, reason: 'back before it came');
      phone.shown = true;
      await _comeBack(tester);
      expect(find.text('Did an alert and a message come?'), findsOneWidget);
      await tester.tap(find.text('Test again'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel the test'));
      await tester.pumpAndSettle();
      expect(phone.calls.last, 'cancelTest');
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(BackgroundAlertsSetupScreen), findsNothing);
      expect(phone.calls, isNot(contains('dismiss')));
    });

    testWidgets('closing it calls off a test that hasn\'t come', (tester) async {
      final _Phone phone = _Phone(on: true, steps: <_Step>[_Step.notifications]);
      await _pump(tester, phone, const BackgroundAlertsSettings());
      await tester.tap(find.text('Check or test it'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Send a test'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Done'));
      await tester.pumpAndSettle();
      expect(find.byType(BackgroundAlertsSetupScreen), findsNothing);
      expect(phone.calls.last, 'cancelTest');
    });

    testWidgets('allowed in the phone\'s settings: it moves on by itself', (tester) async {
      final _Phone phone = _Phone(on: true, missing: <_Step>[_Step.overlay, _Step.battery])..allows = false;
      await _pumpSetup(tester, phone);
      await tester.tap(find.text('Open phone settings'));
      await tester.pumpAndSettle();
      expect(find.text('Not allowed yet.'), findsOneWidget);
      phone.missing.remove(_Step.overlay);
      await _comeBack(tester);
      expect(find.text('Not allowed yet.'), findsNothing);
      expect(find.widgetWithText(GuardianButton, 'Allow'), findsOneWidget, reason: 'the next one');
    });

    testWidgets('a step can be left for later by choosing another', (tester) async {
      final _Phone phone = _Phone(on: true, missing: <_Step>[_Step.overlay, _Step.battery]);
      await _pumpSetup(tester, phone);
      await tester.tap(find.text('Let Guardian stay awake'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(phone.calls, <String>['request:battery']);
      expect(find.widgetWithText(GuardianButton, 'Open phone settings'), findsOneWidget);
    });

    testWidgets('looking at one that is done doesn\'t change what comes next', (tester) async {
      final _Phone phone = _Phone(
        on: true, missing: <_Step>[_Step.battery], steps: <_Step>[_Step.notifications, _Step.battery],
      );
      await _pumpSetup(tester, phone);
      await tester.tap(find.text('Allow notifications'));
      await tester.pumpAndSettle();
      expect(find.text('Check it'), findsOneWidget);
      expect(find.text('Send a test'), findsNothing);
      await tester.tap(find.text('Allow'));
      await tester.pumpAndSettle();
      expect(phone.calls, <String>['request:battery']);
    });

    testWidgets('a setting the phone won\'t report can be confirmed, after a visit', (tester) async {
      final _Phone phone = _Phone(on: true, missing: <_Step>[_Step.autostart])..allows = false;
      await _pumpSetup(tester, phone);
      expect(find.text('I\'ve done this'), findsNothing);
      await tester.tap(find.text('Open Autostart'));
      await tester.pumpAndSettle();
      expect(find.text('Open Autostart again'), findsOneWidget);
      await tester.tap(find.text('I\'ve done this'));
      await tester.pumpAndSettle();
      expect(phone.calls, <String>['request:autostart', 'confirm:autostart']);
      expect(find.text('Send a test'), findsOneWidget);
    });

    testWidgets('a test the phone can\'t show is not called sent', (tester) async {
      final _Phone phone = _Phone(on: true)..allows = false;
      await _pumpSetup(tester, phone);
      await tester.tap(find.text('Send a test'));
      await tester.pumpAndSettle();
      expect(find.text('Couldn\'t start the test'), findsOneWidget);
      expect(find.text('Now leave Guardian'), findsNothing);
    });

    testWidgets('every state fits 320x568 with 2x text, with its button in view', (tester) async {
      for (final _Step step in _Step.values) {
        for (final bool on in <bool>[true, false]) {
          await tester.pumpWidget(const SizedBox());
          await _pumpSetup(
            tester, _Phone(on: on, missing: <_Step>[step, _Step.popups], steps: _Step.values),
            size: const Size(320, 568), textScale: 2,
          );
          expect(tester.takeException(), isNull, reason: step.name);
          final Rect main = tester.getRect(find.byType(FilledButton));
          expect(main.bottom, lessThanOrEqualTo(568));
          expect(main.height, greaterThanOrEqualTo(64));
          expect(tester.getSize(find.widgetWithText(GuardianButton, 'Not now')).height, greaterThanOrEqualTo(48));
        }
      }
    });
  });

  group('Setup opens by itself', () {
    final Finder setup = find.byType(BackgroundAlertsSetupScreen);
    FamilyApp app(_Phone phone, {bool asGuardian = false, List<GuardianRelationship>? connections, String? at}) => FamilyApp(
          asGuardian: asGuardian, connections: connections, at: at,
          extra: [backgroundAlertsPlatformProvider.overrideWithValue(phone)],
        );

    testWidgets('on either home, once per start; Back leaves the line on home', (tester) async {
      for (final bool asGuardian in <bool>[true, false]) {
        await tester.pumpWidget(const SizedBox());
        final _Phone phone = _Phone(missing: <_Step>[_Step.notifications]);
        await app(phone, asGuardian: asGuardian).pump(tester);
        expect(setup, findsOneWidget);
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(setup, findsNothing);
        expect(find.text('Fix').hitTestable(), findsOneWidget);
        await _comeBack(tester);
        expect(setup, findsNothing, reason: 'once');
        expect(phone.calls, isEmpty);
      }
    });

    testWidgets('"Not now" is remembered, and home still says it', (tester) async {
      final _Phone phone = _Phone(missing: <_Step>[_Step.notifications]);
      await app(phone).pump(tester);
      await tester.tap(find.text('Not now'));
      await tester.pumpAndSettle();
      expect(phone.calls, <String>['dismiss']);
      await tester.pumpWidget(const SizedBox());
      await app(phone).pump(tester);
      expect(setup, findsNothing);
      expect(find.text('Fix').hitTestable(), findsOneWidget);
    });

    testWidgets('not when ready, with nobody connected, or over what a notification opened', (tester) async {
      for (final FamilyApp a in <FamilyApp>[
        app(_Phone(on: true)),
        app(_Phone(), connections: const <GuardianRelationship>[]),
        app(_Phone(target: 'conversation:r1')),
      ]) {
        await tester.pumpWidget(const SizedBox());
        await a.pump(tester);
        expect(setup, findsNothing);
      }
    });

    testWidgets('waits until they are on a home screen', (tester) async {
      final FamilyApp a = app(_Phone(), at: '/conversation/r1');
      await a.pump(tester);
      expect(setup, findsNothing);
      a.router.go('/protected');
      await tester.pumpAndSettle();
      expect(setup, findsOneWidget);
    });

    testWidgets('an alert is still in front of it, and a tapped test changes nothing', (tester) async {
      final _Phone phone = _Phone();
      final FamilyApp a = app(phone);
      await a.pump(tester);
      phone
        ..target = testTarget
        ..taps.add(null);
      await tester.pumpAndSettle();
      expect(setup, findsOneWidget);
      a.alerts.push(() => a.alerts.alerts['r1'] = <FamilyAlert>[
            FamilyAlert(
              id: 'a1', relationshipId: 'r1', senderUid: guardianUid, message: 'Call me', createdAt: DateTime.now(),
            ),
          ]);
      await tester.pumpAndSettle();
      expect(find.text('Call me').hitTestable(), findsOneWidget);
    });
  });

  group('In Settings', () {
    testWidgets('on and off, saying which', (tester) async {
      final _Phone phone = _Phone(dismissed: true);
      await _pump(tester, phone, const BackgroundAlertsSettings());
      expect(find.textContaining('only while Guardian is open'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.textContaining('It isn\'t an emergency service.'), findsOneWidget);
      expect(find.text('Check or test it'), findsOneWidget);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(phone.calls, <String>['on', 'off']);
      expect(find.textContaining('only while Guardian is open'), findsOneWidget);
    });

    testWidgets('on but not allowed yet never claims to work', (tester) async {
      await _pump(tester, _Phone(on: true, missing: <_Step>[_Step.battery]), const BackgroundAlertsSettings());
      expect(find.text('On, but your phone still has to allow Guardian to stay awake.'), findsOneWidget);
      await tester.tap(find.text('Finish setting up'));
      await tester.pumpAndSettle();
      expect(find.text('Let Guardian stay awake'), findsOneWidget);
    });

    testWidgets('turning it on goes on to what is left', (tester) async {
      await _pump(
        tester, _Phone(missing: <_Step>[_Step.notifications, _Step.overlay]), const BackgroundAlertsSettings(),
      );
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      expect(find.byType(BackgroundAlertsSetupScreen), findsOneWidget);
      expect(find.widgetWithText(GuardianButton, 'Open phone settings'), findsOneWidget);
    });

    testWidgets('nothing on other platforms', (tester) async {
      await _pump(tester, null, const BackgroundAlertsSettings());
      expect(find.byType(Switch), findsNothing);
    });

    testWidgets('fits 320x568 with 2x text', (tester) async {
      for (final _Step step in _Step.values) {
        await tester.pumpWidget(const SizedBox());
        await _pump(
          tester, _Phone(on: true, missing: <_Step>[step]),
          const Column(children: <Widget>[BackgroundAlertsNotice(), BackgroundAlertsSettings()]),
          size: const Size(320, 568), textScale: 2,
        );
        expect(tester.takeException(), isNull, reason: step.name);
      }
    });
  });

  testWidgets('without motion, every change is instant', (tester) async {
    final _Phone phone = _Phone(missing: <_Step>[_Step.battery]);
    await _pumpSetup(tester, phone, reduced: true);
    await tester.tap(find.text('Turn on alerts'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Allow'));
    await tester.pumpAndSettle();
    expect(find.text('Send a test'), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
    phone.missing.add(_Step.battery);
    await _pump(tester, phone, const BackgroundAlertsNotice(), reduced: true);
    phone.missing.clear();
    await _comeBack(tester);
    expect(find.text('Fix'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  group('A tapped notification', () {
    testWidgets('opens its conversation, once, also while Guardian is running', (tester) async {
      final _Phone phone = _Phone(target: 'conversation:r1');
      final FamilyApp app = FamilyApp(
        asGuardian: false, extra: [backgroundAlertsPlatformProvider.overrideWithValue(phone)],
      );
      await app.pump(tester);
      expect(find.byType(ConversationScreen), findsOneWidget);
      // The same one again doesn't stack a second copy.
      phone
        ..target = 'conversation:r1'
        ..taps.add(null);
      await tester.pumpAndSettle();
      app.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsNothing);
      phone.taps.add(null);
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsNothing);
    });

    testWidgets('"Send an alert" opens the page, once, and sends nothing', (tester) async {
      final _Phone phone = _Phone(target: sendAlertTarget);
      final FamilyApp app = FamilyApp(
        asGuardian: false, extra: [backgroundAlertsPlatformProvider.overrideWithValue(phone)],
      );
      await app.pump(tester);
      expect(find.byType(ProtectedAlertScreen), findsOneWidget);
      phone
        ..target = sendAlertTarget
        ..taps.add(null);
      await tester.pumpAndSettle();
      expect(app.alerts.calls, isEmpty);
      app.router.pop();
      await tester.pumpAndSettle();
      expect(find.byType(ProtectedAlertScreen), findsNothing);
    });

    testWidgets('"Send an alert" on a guardian\'s phone is to who they protect', (tester) async {
      final _Phone phone = _Phone(target: sendAlertTarget);
      final FamilyApp app = FamilyApp(extra: [backgroundAlertsPlatformProvider.overrideWithValue(phone)]);
      await app.pump(tester);
      expect(find.byType(AlertPeopleScreen), findsOneWidget);
      // Again: still one, not two.
      phone
        ..target = sendAlertTarget
        ..taps.add(null);
      await tester.pumpAndSettle();
      expect(app.alerts.calls, isEmpty);
      await tester.tap(find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.byType(AlertPeopleScreen), findsNothing);
      expect(find.byType(DashboardScreen), findsOneWidget);
    });

    testWidgets('leads nowhere when it makes no sense', (tester) async {
      for (final String target in <String>['alert', 'conversation:', 'conversation:../x', 'other:r1', 'x']) {
        await tester.pumpWidget(const SizedBox());
        final FamilyApp app = FamilyApp(
          asGuardian: false,
          extra: [backgroundAlertsPlatformProvider.overrideWithValue(_Phone(target: target))],
        );
        await app.pump(tester);
        expect(app.router.routerDelegate.currentConfiguration.last.matchedLocation, '/protected', reason: target);
        expect(tester.takeException(), isNull);
      }
    });
  });

  group('On a desktop, open but not in front', () {
    testWidgets('new alerts and messages are passed on, once, without what they say', (tester) async {
      final _Desktop desktop = _Desktop();
      final FamilyApp app = FamilyApp(extra: [desktopNoticesProvider.overrideWithValue(desktop)]);
      FamilyMessage message(String id, String from, int minute) =>
          FamilyMessage(id: id, senderUid: from, text: 'secret words', sentAt: DateTime(2026, 5, 1, 12, minute));
      app.messages.threads['r1'] = <FamilyMessage>[message('m1', protectedUid, 1)];
      await app.pump(tester);
      expect(desktop.shown, isEmpty, reason: 'what was there at the start is not news');

      // Minimised: no frames are drawn, and it must still get through.
      app.messages.push(() => app.messages.threads['r1'] = <FamilyMessage>[
            message('m2', protectedUid, 2), message('m1', protectedUid, 1),
          ]);
      app.alerts.push(() => app.alerts.alerts['r1'] = <FamilyAlert>[_alert('a1', message: 'secret words')]);
      await tester.idle();
      expect(desktop.shown, unorderedEquals(<String>[
        'New message from Meera|Open Guardian to read it.|conversation:r1|false',
        'Alert from Meera|Open Guardian to see it.|alert|true',
      ]));

      // Their own message, and the same alert again, say nothing.
      desktop.shown.clear();
      app.messages.push(() => app.messages.threads['r1']!.insert(0, message('m3', guardianUid, 3)));
      app.alerts.push(() {});
      await tester.idle();
      expect(desktop.shown, isEmpty);
    });

    testWidgets('a tapped one opens its conversation, over whatever is open', (tester) async {
      final _Desktop desktop = _Desktop();
      final FamilyApp app = FamilyApp(extra: [desktopNoticesProvider.overrideWithValue(desktop)]);
      await app.pump(tester);
      desktop.taps.add('conversation:r1');
      await tester.pumpAndSettle();
      expect(find.byType(ConversationScreen), findsOneWidget);
    });

    testWidgets('the real channel: names both sides agree on', (tester) async {
      const MethodChannel channel = MethodChannel('io.github.empi69.guardian/notices');
      MethodCall? sent;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (MethodCall call) async {
        sent = call;
        return null;
      });
      addTearDown(() => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, null));
      final WindowsNotices notices = WindowsNotices();
      await notices.show(title: 'T', body: 'B', target: 'alert', urgent: true);
      expect(sent!.method, 'show');
      expect(sent!.arguments, <String, Object>{'title': 'T', 'body': 'B', 'target': 'alert', 'urgent': true});
      final Future<String> opened = notices.opened.first;
      await tester.binding.defaultBinaryMessenger.handlePlatformMessage(
        channel.name, channel.codec.encodeMethodCall(const MethodCall('open', 'alert')), (_) {},
      );
      expect(await opened, 'alert');
    });
  });

  group('An alert in front of the app', () {
    Future<FamilyApp> show(WidgetTester tester, {List<FamilyAlert>? alerts}) async {
      final FamilyApp app = FamilyApp();
      app.alerts.alerts['r1'] = alerts ?? <FamilyAlert>[_alert('a1')];
      await app.pump(tester);
      return app;
    }

    final Finder panel = find.byType(IncomingAlertBanner);
    final Finder seen = find.widgetWithText(FilledButton, 'I\'ve seen it');

    testWidgets('is at the bottom with one large action; set aside, a strip at the top', (tester) async {
      await show(tester);
      expect(tester.getRect(panel).bottom, 844);
      expect(tester.getSize(seen).height, greaterThanOrEqualTo(64));

      await tester.tapAt(const Offset(195, 60));
      await tester.pumpAndSettle();
      final Rect strip = tester.getRect(panel);
      expect(strip.top, 0);
      expect(strip.height, lessThan(80));
      expect(find.text('Alert from Meera, 2 minutes ago'), findsOneWidget, reason: 'never lost');
      expect(seen, findsNothing);

      await tester.tap(find.text('Alert from Meera, 2 minutes ago'));
      await tester.pumpAndSettle();
      expect(seen, findsOneWidget);
    });

    testWidgets('a new one comes to the front again', (tester) async {
      final FamilyApp app = await show(tester);
      await tester.tapAt(const Offset(195, 60));
      await tester.pumpAndSettle();
      app.alerts.push(() => app.alerts.alerts['r1']!.insert(0, _alert('a2', message: 'Call me', age: Duration.zero)));
      await tester.pumpAndSettle();
      expect(find.text('Call me'), findsOneWidget);
      expect(find.text('1 more alert after this one.'), findsOneWidget);
    });

    testWidgets('Escape sets it aside, and Enter never answers by accident', (tester) async {
      final FamilyApp app = await show(tester);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(app.alerts.calls, isEmpty);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(seen, findsNothing);
    });

    testWidgets('a tap while it is appearing is not an answer', (tester) async {
      final FamilyApp app = FamilyApp();
      await app.pump(tester);
      app.alerts.push(() => app.alerts.alerts['r1'] = <FamilyAlert>[_alert('a1')]);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(seen, warnIfMissed: false);
      await tester.pumpAndSettle();
      expect(app.alerts.calls, isEmpty);
      expect(seen, findsOneWidget);
    });

    testWidgets('says they know only once the server has it', (tester) async {
      final FamilyApp app = await show(tester);
      app.alerts.gate = Completer<void>();
      await tester.tap(seen);
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Telling them…'), findsOneWidget);
      expect(find.text('Meera knows'), findsNothing);
      app.alerts.gate!.complete();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.text('Meera knows'), findsOneWidget);
      await tester.pumpAndSettle();
      expect(panel, findsNothing);
    });

    testWidgets('unconfirmed is not called sent, and can be set aside', (tester) async {
      final FamilyApp app = await show(tester);
      app.alerts.failWith = WriteFailure.unconfirmed;
      await tester.tap(seen);
      await tester.pumpAndSettle();
      expect(find.textContaining('Not confirmed yet'), findsOneWidget);
      await tester.tap(find.byTooltip('Set aside. It stays at the top.'));
      await tester.pumpAndSettle();
      expect(tester.getRect(panel).top, 0);
    });
  });
}
