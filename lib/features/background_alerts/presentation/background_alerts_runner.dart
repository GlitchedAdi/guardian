import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../alerts/presentation/incoming_alert_banner.dart';
import '../../auth/providers/auth_providers.dart';
import '../../dashboard/presentation/pages/sos_page.dart';
import '../../family/models/models.dart';
import '../../family/providers/family_providers.dart';
import '../background_alerts.dart';
import '../desktop_notices.dart';
import 'background_alerts_setup.dart';

/// Shows nothing. Around the signed-in screens (FamilyShell), it keeps the
/// background service matched to the account, takes a tapped notification to
/// the right place, and opens the setup screen once per start until alerts can
/// reach this phone or the person says not now.
class BackgroundAlertsRunner extends ConsumerStatefulWidget {
  const BackgroundAlertsRunner({super.key});

  @override
  ConsumerState<BackgroundAlertsRunner> createState() => _BackgroundAlertsRunnerState();
}

class _BackgroundAlertsRunnerState extends ConsumerState<BackgroundAlertsRunner> {
  static final RegExp _id = RegExp(r'^[A-Za-z0-9_-]{1,128}$');

  StreamSubscription<void>? _opened;
  StreamSubscription<String>? _openedOnDesktop;

  /// Whether setup may still open by itself. Not before it's known that
  /// nothing else was asked for, and only once.
  bool _mayOffer = false;
  bool _offerQueued = false;
  GoRouter? _router;

  @override
  void initState() {
    super.initState();
    _opened = ref.read(backgroundAlertsPlatformProvider)?.opened.listen((_) => _open());
    _openedOnDesktop = ref.read(desktopNoticesProvider)?.opened.listen(_go);
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final bool opened = await _open();
      if (!mounted || opened) return;
      _mayOffer = true;
      _offerSetup();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final GoRouter? router = GoRouter.maybeOf(context);
    if (router == _router) return;
    _router?.routerDelegate.removeListener(_offerSetup);
    _router = router?..routerDelegate.addListener(_offerSetup);
  }

  /// Over home only, and only once someone is connected: never in the middle
  /// of adding them.
  void _offerSetup() {
    if (!_mayOffer || _offerQueued) return;
    _offerQueued = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _offerQueued = false;
      if (!mounted || !_mayOffer) return;
      final BackgroundAlertsStatus? status = ref.read(backgroundAlertsProvider).value;
      if (status == null || !status.opensSetup) return;
      final bool connected = (ref.read(guardianRelationshipsProvider).value?.isNotEmpty ?? false) ||
          (ref.read(myGuardiansProvider).value?.isNotEmpty ?? false);
      final RouteMatchList? at = _router?.routerDelegate.currentConfiguration;
      final bool home = at != null &&
          at.isNotEmpty &&
          const <String>{'/user', '/protected'}.contains(at.last.matchedLocation);
      if (!connected || !home || !(ModalRoute.of(context)?.isCurrent ?? true)) return;
      _mayOffer = false;
      unawaited(BackgroundAlertsSetupScreen.open(context));
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _router?.routerDelegate.removeListener(_offerSetup);
    _opened?.cancel();
    _openedOnDesktop?.cancel();
    super.dispose();
  }

  /// Whether a notification was tapped.
  Future<bool> _open() async {
    final BackgroundAlertsPlatform? platform = ref.read(backgroundAlertsPlatformProvider);
    if (platform == null || !mounted) return false;
    final String? target;
    try {
      target = await platform.takeOpen();
    } catch (_) {
      return false; // Guardian is open, just not at that place.
    }
    if (target != null) await _go(target);
    return target != null;
  }

  Future<void> _go(String target) async {
    if (!mounted || target == testTarget) return;
    // An alert is in front of every screen already.
    if (target == 'alert') return _showScreens();
    if (target == sendAlertTarget) return _sendAlert();
    final int colon = target.indexOf(':');
    final String id = target.substring(colon + 1);
    if (!_id.hasMatch(id)) return;
    final GoRouter router = GoRouter.of(context);
    _showScreens();
    switch (target.substring(0, colon < 0 ? 0 : colon)) {
      case 'conversation':
        if (router.routerDelegate.currentConfiguration.last.matchedLocation == '/conversation/$id') return;
        unawaited(router.pushNamed('conversation', pathParameters: <String, String>{'id': id}));
      case 'photo':
        router.goNamed('protected');
    }
  }

  /// Closes what is open on top of the routed screens, such as a dialog: the
  /// place being opened would be hidden under it.
  void _showScreens() => Navigator.of(context).popUntil((Route<Object?> r) => r.settings is Page || r.isFirst);

  Future<void> _sendAlert() async {
    Future<bool> any(Future<List<GuardianRelationship>> people) async {
      try {
        return (await people.timeout(const Duration(seconds: 2))).isNotEmpty;
      } catch (_) {
        return false; // The page itself says what is wrong.
      }
    }

    // Whoever protects them comes first; a guardian alerts who they protect.
    final bool onlyProtects = !await any(ref.read(myGuardiansProvider.future)) &&
        mounted &&
        await any(ref.read(guardianRelationshipsProvider.future));
    if (!mounted) return;
    _showScreens();
    if (onlyProtects) {
      unawaited(Navigator.of(context).push(MaterialPageRoute<void>(builder: (_) => const AlertPeopleScreen())));
      return;
    }
    final GoRouter router = GoRouter.of(context);
    if (router.routerDelegate.currentConfiguration.last.matchedLocation == '/alert') return;
    unawaited(router.pushNamed('alert'));
  }

  @override
  Widget build(BuildContext context) {
    // Alive for as long as someone is signed in.
    if (ref.watch(currentAppUserProvider).value != null) {
      ref.listen(backgroundAlertsProvider, (_, _) => _offerSetup());
      ref.listen(guardianRelationshipsProvider, (_, _) => _offerSetup());
      ref.listen(myGuardiansProvider, (_, _) => _offerSetup());
    }
    return const DesktopNoticesRunner();
  }
}

/// A guardian alerts the people they protect, opened from outside Guardian.
/// On their home this is a page of the wheel, which has no route of its own.
class AlertPeopleScreen extends StatelessWidget {
  const AlertPeopleScreen({super.key});

  @override
  Widget build(BuildContext context) => WithIncomingAlerts(
        // 48dp controls on every platform.
        child: Theme(
          data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
          child: Scaffold(
            appBar: AppBar(leading: BackButton(style: IconButton.styleFrom(minimumSize: const Size(48, 48)))),
            body: const AlertPage(),
          ),
        ),
      );
}
