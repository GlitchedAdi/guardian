import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../alerts/alerts.dart';
import '../auth/providers/auth_providers.dart';
import '../family/models/models.dart';
import '../messaging/messaging.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Being noticed on Windows while Guardian is open but not in front: an alert
// makes a sound and brings the window forward, and both alerts and messages
// show a notification. windows/runner/notices.cpp does the showing. Who it's
// from, never what they wrote: it can show in front of anyone.
// ─────────────────────────────────────────────────────────────────────────────

abstract class DesktopNotices {
  /// [urgent] also sounds and comes forward when Guardian is in front.
  /// [target] is what a tap opens, as in BackgroundAlertsPlatform.takeOpen.
  Future<void> show({required String title, required String body, required String target, required bool urgent});

  /// Targets of tapped notifications.
  Stream<String> get opened;
}

class WindowsNotices implements DesktopNotices {
  WindowsNotices() {
    _channel.setMethodCallHandler((MethodCall call) async {
      final Object? target = call.arguments;
      if (call.method == 'open' && target is String) _opened.add(target);
    });
  }

  static const MethodChannel _channel = MethodChannel('io.github.empi69.guardian/notices');
  final StreamController<String> _opened = StreamController<String>.broadcast();

  @override
  Future<void> show({required String title, required String body, required String target, required bool urgent}) =>
      _channel.invokeMethod<void>('show', <String, Object>{
        'title': title,
        'body': body,
        'target': target,
        'urgent': urgent,
      });

  @override
  Stream<String> get opened => _opened.stream;
}

/// Null on platforms without it.
final desktopNoticesProvider = Provider<DesktopNotices?>((ref) {
  return !kIsWeb && defaultTargetPlatform == TargetPlatform.windows ? WindowsNotices() : null;
});

/// Shows nothing itself. Passes on what is new for whoever is signed in.
class DesktopNoticesRunner extends ConsumerStatefulWidget {
  const DesktopNoticesRunner({super.key});

  @override
  ConsumerState<DesktopNoticesRunner> createState() => _DesktopNoticesRunnerState();
}

class _DesktopNoticesRunnerState extends ConsumerState<DesktopNoticesRunner> {
  final Set<String> _announced = <String>{};

  Future<void> _show(DesktopNotices notices, String title, String body, String target, {bool urgent = false}) async {
    try {
      await notices.show(title: title, body: body, target: target, urgent: urgent);
    } catch (error) {
      if (kDebugMode) debugPrint('Desktop notice: $error');
    }
  }

  @override
  Widget build(BuildContext context) {
    final DesktopNotices? notices = ref.watch(desktopNoticesProvider);
    final String? uid = ref.watch(currentAppUserProvider).value?.uid;
    if (notices == null || uid == null) return const SizedBox.shrink();

    DateTime? newest(List<FamilyMessage>? messages) =>
        messages?.where((FamilyMessage m) => m.senderUid != uid && m.sentAt != null).firstOrNull?.sentAt;

    for (final GuardianRelationship r in ref.watch(allConnectionsProvider)) {
      final String who = r.otherPersonName(uid) ?? (r.isGuardian(uid) ? 'someone you protect' : 'your guardian');
      // Straight from each connection, so it doesn't depend on a frame being
      // drawn: a minimised window draws none.
      ref.listen(alertsProvider(r.id), (_, AsyncValue<List<FamilyAlert>> next) {
        for (final FamilyAlert a in next.value ?? const <FamilyAlert>[]) {
          if (a.senderUid == uid || a.acknowledgedAt != null || a.createdAt == null || !_announced.add(a.id)) continue;
          _show(notices, 'Alert from $who', 'Open Guardian to see it.', 'alert', urgent: true);
        }
      });
      ref.listen(messagesProvider((relationshipId: r.id, limit: messagePageSize)), (before, next) {
        // What was there at the start isn't news.
        if (!(before?.hasValue ?? false)) return;
        final DateTime? was = newest(before!.value);
        final DateTime? now = newest(next.value);
        if (now == null || (was != null && !now.isAfter(was))) return;
        _show(notices, 'New message from $who', 'Open Guardian to read it.', 'conversation:${r.id}');
      });
    }
    return const SizedBox.shrink();
  }
}
