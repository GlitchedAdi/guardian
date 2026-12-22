import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../auth/providers/auth_providers.dart';
import '../push/push.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Alerts and messages while Guardian is closed, on Android. A service the
// person turns on keeps listening on this phone (android/…/background), so no
// server has to send anything. This is the app's side of it: whether it's on,
// what the phone still has to allow, and where a tapped notification leads.
// ─────────────────────────────────────────────────────────────────────────────

/// Where a notification or the app's shortcut can lead besides something that
/// arrived: the page an alert is sent from. Sending still takes a tap there.
const String sendAlertTarget = 'send-alert';

/// A tapped test: Guardian just comes back to where it was.
const String testTarget = 'test';

/// What the phone has to allow, in the order it is asked for.
enum BackgroundAlertsStep {
  notifications,
  overlay,
  lockScreen,
  battery,

  // Xiaomi, Redmi and POCO only. These phones may not say whether it's
  // allowed, so the person can also say it's done.
  autostart,
  popups;

  bool get canConfirm => this == autostart || this == popups;
}

@immutable
class BackgroundAlertsStatus {
  const BackgroundAlertsStatus({
    this.on = false,
    this.dismissed = false,
    this.missing = const <BackgroundAlertsStep>[],
    List<BackgroundAlertsStep>? steps,
  })  : supported = true,
        steps = steps ?? missing;

  /// Not on this device, or push notifications do this job in this build.
  const BackgroundAlertsStatus.unavailable()
      : supported = false,
        on = false,
        dismissed = true,
        missing = const <BackgroundAlertsStep>[],
        steps = const <BackgroundAlertsStep>[];

  factory BackgroundAlertsStatus.fromMap(Map<Object?, Object?> map) {
    List<BackgroundAlertsStep> read(Object? names) => <BackgroundAlertsStep>[
          if (names is List)
            for (final BackgroundAlertsStep step in BackgroundAlertsStep.values)
              if (names.contains(step.name)) step,
        ];
    final List<BackgroundAlertsStep> missing = read(map['missing']);
    return BackgroundAlertsStatus(
      on: map['on'] == true,
      dismissed: map['dismissed'] == true,
      missing: missing,
      steps: map['steps'] == null ? missing : read(map['steps']),
    );
  }

  final bool supported;
  final bool on;

  /// They said "Not now", or turned it off: setup no longer opens by itself.
  final bool dismissed;
  final List<BackgroundAlertsStep> missing;

  /// Everything this phone asks for, done or not.
  final List<BackgroundAlertsStep> steps;

  bool get ready => on && missing.isEmpty;

  /// Something can reach them, even if the rest isn't done: starting needs
  /// only this.
  bool get notifies => on && !missing.contains(BackgroundAlertsStep.notifications);

  /// Whether a home screen says so. Never silent, whatever they answered.
  bool get offerOnHome => supported && !ready;

  /// Whether setup opens by itself when Guardian starts.
  bool get opensSetup => offerOnHome && !dismissed;
}

/// The phone's side. Every call is about whoever is signed in there.
abstract class BackgroundAlertsPlatform {
  /// Also starts, checks or stops the service to match.
  Future<BackgroundAlertsStatus> status();
  Future<BackgroundAlertsStatus> turnOn();
  Future<BackgroundAlertsStatus> turnOff();
  Future<void> dismiss();

  /// Shows the system's question or settings page for [step].
  Future<void> request(BackgroundAlertsStep step);

  /// They say a [BackgroundAlertsStep.canConfirm] step is done.
  Future<void> confirm(BackgroundAlertsStep step);

  /// Shows a sample alert and message a few seconds after they leave
  /// Guardian. Nothing is sent. False when the phone can't show them.
  Future<bool> sendTest();
  Future<void> cancelTest();

  /// Whether both have been shown since [sendTest].
  Future<bool> testShown();

  /// The notification Guardian was opened with, once: `alert`,
  /// `conversation:{id}`, `photo:{id}`, [testTarget] or [sendAlertTarget].
  Future<String?> takeOpen();

  /// A notification was tapped while Guardian was already running.
  Stream<void> get opened;
}

class AndroidBackgroundAlerts implements BackgroundAlertsPlatform {
  AndroidBackgroundAlerts() {
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'open') _opened.add(null);
    });
  }

  static const MethodChannel _channel = MethodChannel('io.github.empi69.guardian/background_alerts');
  final StreamController<void> _opened = StreamController<void>.broadcast();

  Future<BackgroundAlertsStatus> _status(String method, [Object? arguments]) async =>
      BackgroundAlertsStatus.fromMap(await _channel.invokeMapMethod<Object?, Object?>(method, arguments) ?? const {});

  @override
  Future<BackgroundAlertsStatus> status() async {
    // With push notifications the service must not run as well: everything
    // would arrive twice.
    final BackgroundAlertsStatus status = await _status('status', <String, Object?>{'push': pushEnabled});
    return pushEnabled ? const BackgroundAlertsStatus.unavailable() : status;
  }

  @override
  Future<BackgroundAlertsStatus> turnOn() => _status('turnOn');
  @override
  Future<BackgroundAlertsStatus> turnOff() => _status('turnOff');
  @override
  Future<void> dismiss() => _channel.invokeMethod<void>('dismiss');
  @override
  Future<void> request(BackgroundAlertsStep step) => _channel.invokeMethod<void>('request', step.name);
  @override
  Future<void> confirm(BackgroundAlertsStep step) => _channel.invokeMethod<void>('confirm', step.name);
  @override
  Future<bool> sendTest() async => await _channel.invokeMethod<bool>('test') ?? false;
  @override
  Future<void> cancelTest() => _channel.invokeMethod<void>('cancelTest');
  @override
  Future<bool> testShown() async => await _channel.invokeMethod<bool>('testShown') ?? false;
  @override
  Future<String?> takeOpen() => _channel.invokeMethod<String>('takeOpen');
  @override
  Stream<void> get opened => _opened.stream;
}

/// Null on platforms without it.
final backgroundAlertsPlatformProvider = Provider<BackgroundAlertsPlatform?>((ref) {
  return !kIsWeb && defaultTargetPlatform == TargetPlatform.android ? AndroidBackgroundAlerts() : null;
});

/// Kept current for whoever is signed in, also after a trip to the phone's
/// settings.
final backgroundAlertsProvider =
    AsyncNotifierProvider<BackgroundAlertsController, BackgroundAlertsStatus>(BackgroundAlertsController.new);

class BackgroundAlertsController extends AsyncNotifier<BackgroundAlertsStatus> {
  BackgroundAlertsPlatform? get _platform => ref.read(backgroundAlertsPlatformProvider);

  @override
  Future<BackgroundAlertsStatus> build() async {
    final BackgroundAlertsPlatform? platform = ref.watch(backgroundAlertsPlatformProvider);
    final String? uid = ref.watch(currentAppUserProvider.select((user) => user.value?.uid));
    if (platform == null || uid == null) return const BackgroundAlertsStatus.unavailable();
    final AppLifecycleListener lifecycle = AppLifecycleListener(onResume: refresh);
    ref.onDispose(lifecycle.dispose);
    try {
      return await platform.status();
    } catch (error) {
      _log(error);
      return const BackgroundAlertsStatus.unavailable();
    }
  }

  void _log(Object error) {
    if (error is MissingPluginException) return; // Tests, or another embedder.
    if (kDebugMode) debugPrint('Background alerts: $error');
  }

  /// Runs [read] and shows its result; what was known stays if it fails.
  Future<void> _update(Future<BackgroundAlertsStatus> Function(BackgroundAlertsPlatform platform) read) async {
    final BackgroundAlertsPlatform? platform = _platform;
    if (platform == null || !(state.value?.supported ?? false)) return;
    try {
      final BackgroundAlertsStatus status = await read(platform);
      if (ref.mounted) state = AsyncData<BackgroundAlertsStatus>(status);
    } catch (error) {
      _log(error);
    }
  }

  Future<void> refresh() => _update((BackgroundAlertsPlatform p) => p.status());

  /// Turns it on and goes straight to the first question.
  Future<void> turnOn() async {
    await _update((BackgroundAlertsPlatform p) => p.turnOn());
    if (state.value?.missing.firstOrNull == BackgroundAlertsStep.notifications) {
      await request(BackgroundAlertsStep.notifications);
    }
  }

  Future<void> turnOff() => _update((BackgroundAlertsPlatform p) => p.turnOff());

  Future<bool> sendTest() async {
    try {
      return await _platform?.sendTest() ?? false;
    } catch (error) {
      _log(error);
      return false;
    }
  }

  Future<void> cancelTest() async {
    try {
      await _platform?.cancelTest();
    } catch (error) {
      _log(error);
    }
  }

  Future<bool> testShown() async {
    try {
      return await _platform?.testShown() ?? false;
    } catch (error) {
      _log(error);
      return false;
    }
  }

  /// "Not now": setup stops opening by itself. Home still says it's off.
  Future<void> dismiss() => _update((BackgroundAlertsPlatform p) async {
        await p.dismiss();
        return p.status();
      });

  Future<void> request(BackgroundAlertsStep step) => _update((BackgroundAlertsPlatform p) async {
        await p.request(step);
        return p.status();
      });

  Future<void> confirm(BackgroundAlertsStep step) => _update((BackgroundAlertsPlatform p) async {
        await p.confirm(step);
        return p.status();
      });
}
