import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/providers/auth_providers.dart';
import '../../family/models/models.dart';
import '../../family/services/confirmed_write.dart';
import '../../location/models/location_models.dart';
import '../../location/presentation/family_map.dart';
import '../../location/presentation/location_text.dart';
import '../../location/providers/location_providers.dart';
import '../alerts.dart';
import 'alert_place.dart';

// ─────────────────────────────────────────────────────────────────────────────
// An alert someone sent you, in front of whatever you were doing. It arrives
// staged: the screen behind it is dimmed, and there is one large action under
// the thumb. Set aside, the same panel shrinks to a strip along the top and
// stays there until you say you've seen it, so nobody is stuck behind it when
// that can't be sent. It looks the same outside the app: see AlertView.kt.
// ─────────────────────────────────────────────────────────────────────────────

/// [child] with any incoming alert in front of it.
class WithIncomingAlerts extends ConsumerStatefulWidget {
  const WithIncomingAlerts({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<WithIncomingAlerts> createState() => _WithIncomingAlertsState();
}

class _WithIncomingAlertsState extends ConsumerState<WithIncomingAlerts> with TickerProviderStateMixin {
  /// 0 gone, 1 there.
  late final AnimationController _present = AnimationController(
    vsync: this,
    duration: AppMotion.emphasized,
    reverseDuration: AppMotion.emphasizedExit,
  );

  /// 0 a strip along the top, 1 the panel in front of a dimmed screen.
  late final AnimationController _stage = AnimationController(vsync: this, duration: AppMotion.emphasized, value: 1);

  /// How long "they know" stays. Not motion, so it runs under reduced motion.
  late final AnimationController _confirmed = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
    animationBehavior: AnimationBehavior.preserve,
  );

  final FocusScopeNode _panelFocus = FocusScopeNode(debugLabel: 'Incoming alert');
  final ScrollController _scroll = ScrollController();
  final Set<String> _announced = <String>{};
  List<IncomingAlert> _incoming = const <IncomingAlert>[];
  IncomingAlert? _shown;
  bool _listening = false;
  bool _staged = true;
  AlertAnswer _answer = AlertAnswer.none;

  /// The full map of [_shown], while it is open.
  Route<void>? _map;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_listening) return;
    _listening = true;
    ref.listenManual(incomingAlertsProvider, (_, List<IncomingAlert> next) => setState(() => _take(next)));
    _take(ref.read(incomingAlertsProvider));
  }

  @override
  void dispose() {
    _present.dispose();
    _stage.dispose();
    _confirmed.dispose();
    _panelFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _take(List<IncomingAlert> incoming) {
    _incoming = incoming;
    // The one being answered stays until that has an outcome.
    if (_answer == AlertAnswer.sending || _answer == AlertAnswer.confirmed) return;
    final IncomingAlert? next = incoming.firstOrNull;
    if (next == null) {
      if (_shown == null) return;
      _run(_present, 0).whenComplete(() {
        if (mounted && _incoming.isEmpty) setState(() => _shown = null);
      });
      return;
    }
    if (next.alert.id != _shown?.alert.id) _answer = AlertAnswer.none;
    _shown = next;
    if (_announced.add(next.alert.id)) {
      HapticFeedback.heavyImpact();
      // The map covers this widget, and so would hide a new alert.
      if (_map case final Route<void> map? when map.isActive) map.navigator?.removeRoute(map);
      _setStaged(true);
    }
    _run(_present, 1);
  }

  TickerFuture _run(AnimationController controller, double to) => controller.animateTo(
        to,
        duration: AppMotion.of(context, to == 1 ? AppMotion.emphasized : AppMotion.emphasizedExit),
        curve: to == 1 ? AppMotion.enter : AppMotion.change,
      );

  void _setStaged(bool staged) {
    _staged = staged;
    // Out of sight there is nothing to move from.
    if (_present.isDismissed) {
      _stage.value = staged ? 1 : 0;
    } else {
      _run(_stage, staged ? 1 : 0);
    }
    // For the keyboard and screen readers. No button is focused: someone in
    // the middle of typing must not answer by pressing Enter.
    if (staged) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && _staged && _shown != null) _panelFocus.requestFocus();
      });
    }
  }

  void _toggle(bool staged) {
    // Appearing under a finger that was already on its way.
    if (!_present.isCompleted || staged == _staged) return;
    setState(() => _setStaged(staged));
  }

  void _openMap(FamilyAlert alert, String from) {
    final Route<void> map = AlertPlaceScreen.route(alert, from);
    _map = map;
    Navigator.of(context).push(map);
  }

  /// Back sets the alert aside, instead of acting on the page hidden behind it.
  Future<bool> _onBack(bool inFront) async {
    if (inFront) _toggle(false);
    return inFront;
  }

  Future<void> _acknowledge(FamilyAlert alert) async {
    setState(() => _answer = AlertAnswer.sending);
    AlertAnswer answer = AlertAnswer.confirmed;
    try {
      await ref.read(alertRepositoryProvider).acknowledge(alert);
    } on WriteException catch (error) {
      answer = error.failure == WriteFailure.unconfirmed ? AlertAnswer.unconfirmed : AlertAnswer.failed;
    } catch (_) {
      answer = AlertAnswer.failed;
    }
    if (!mounted) return;
    setState(() => _answer = answer);
    if (answer == AlertAnswer.confirmed) {
      await _confirmed.forward(from: 0).orCancel.onError<TickerCanceled>((_, _) {});
      if (!mounted) return;
      setState(() {
        _answer = AlertAnswer.none;
        // The server has it, even if this device's list isn't updated yet.
        _take(<IncomingAlert>[
          for (final IncomingAlert i in _incoming)
            if (i.alert.id != alert.id) i,
        ]);
      });
    } else if (!_incoming.any((IncomingAlert i) => i.alert.id == alert.id)) {
      setState(() => _take(_incoming));
    }
  }

  @override
  Widget build(BuildContext context) {
    final IncomingAlert? shown = _shown;
    final bool inFront = shown != null && _staged;
    final String uid = ref.watch(currentAppUserProvider).value?.uid ?? '';
    final DateTime now = ref.watch(locationClockProvider)();
    // Something above this, such as the map, takes Back first.
    final bool takesBack = inFront && (ModalRoute.isCurrentOf(context) ?? true);

    return BackButtonListener(
      onBackButtonPressed: () => _onBack(takesBack),
      // Tells Android that Back does something here, even on the home page.
      child: PopScope(canPop: !takesBack, child: _layout(context, shown, inFront, uid, now)),
    );
  }

  Widget _layout(
    BuildContext context,
    IncomingAlert? shown,
    bool inFront,
    String uid,
    DateTime now,
  ) {
    return CustomMultiChildLayout(
      delegate: _AlertLayout(stage: _stage, present: _present, hasMap: shown?.alert.place != null),
      children: <Widget>[
        LayoutId(
          id: _Part.page,
          child: ExcludeFocus(
            excluding: inFront,
            child: ExcludeSemantics(
              excluding: inFront,
              child: MediaQuery.removePadding(
                context: context,
                // The strip covers the status bar.
                removeTop: shown != null && !_staged,
                child: widget.child,
              ),
            ),
          ),
        ),
        if (shown != null) ...<Widget>[
          LayoutId(
            id: _Part.scrim,
            child: ExcludeSemantics(
              child: IgnorePointer(
                ignoring: !_staged,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _toggle(false),
                  child: FadeTransition(
                    opacity: _present,
                    child: FadeTransition(
                      opacity: _stage,
                      child: ColoredBox(color: AppColors.scrim.withValues(alpha: 0.82)),
                    ),
                  ),
                ),
              ),
            ),
          ),
          LayoutId(
            id: _Part.alert,
            child: AnimatedBuilder(
              animation: _present,
              builder: (BuildContext context, Widget? child) =>
                  AbsorbPointer(absorbing: !_present.isCompleted, child: child),
              child: CallbackShortcuts(
                bindings: <ShortcutActivator, VoidCallback>{
                  const SingleActivator(LogicalKeyboardKey.escape): () => _toggle(false),
                },
                child: FocusScope(
                  node: _panelFocus,
                  child: WipeTransition(
                    progress: _present,
                    direction: _staged ? AxisDirection.up : AxisDirection.down,
                    child: IncomingAlertBanner(
                      alert: shown.alert,
                      from: shown.connection.otherPerson(uid),
                      now: now,
                      others: _incoming.where((IncomingAlert i) => i.alert.id != shown.alert.id).length,
                      answer: _answer,
                      stage: _stage,
                      scroll: _scroll,
                      onStage: () => _toggle(!_staged),
                      onSeen: () => _acknowledge(shown.alert),
                      onMap: () => _openMap(shown.alert, shown.connection.otherPerson(uid)),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

enum _Part { page, scrim, alert }

/// The panel sits at the bottom when staged and moves to the top as it
/// shrinks, where the page makes room for it.
class _AlertLayout extends MultiChildLayoutDelegate {
  _AlertLayout({required this.stage, required this.present, required this.hasMap})
      : super(relayout: Listenable.merge(<Listenable>[stage, present]));

  final Animation<double> stage;
  final Animation<double> present;
  final bool hasMap;

  @override
  void performLayout(Size size) {
    double top = 0;
    if (hasChild(_Part.alert)) {
      final double limit = math.min(size.height, math.max(300, size.height * (hasMap ? 0.64 : 0.49)));
      final Size alert = layoutChild(
        _Part.alert,
        BoxConstraints(minWidth: size.width, maxWidth: size.width, maxHeight: limit),
      );
      positionChild(_Part.alert, Offset(0, (size.height - alert.height) * stage.value));
      top = alert.height * (1 - stage.value) * present.value;
      layoutChild(_Part.scrim, BoxConstraints.tight(size));
      positionChild(_Part.scrim, Offset.zero);
    }
    layoutChild(_Part.page, BoxConstraints.tight(Size(size.width, math.max(0, size.height - top))));
    positionChild(_Part.page, Offset(0, top));
  }

  @override
  bool shouldRelayout(_AlertLayout old) => old.stage != stage || old.present != present || old.hasMap != hasMap;
}

enum AlertAnswer { none, sending, unconfirmed, failed, confirmed }

/// One alert: who and when, and below it, uncovered by [stage], what they
/// said and the answer. The one place a solid emergency fill is not a button.
class IncomingAlertBanner extends StatelessWidget {
  const IncomingAlertBanner({
    super.key,
    required this.alert,
    required this.from,
    required this.now,
    required this.others,
    required this.answer,
    required this.stage,
    required this.scroll,
    required this.onStage,
    required this.onSeen,
    required this.onMap,
  });

  final FamilyAlert alert;
  final String from;
  final DateTime now;

  /// How many more are waiting.
  final int others;
  final AlertAnswer answer;
  final Animation<double> stage;
  final ScrollController scroll;
  final VoidCallback onStage;
  final VoidCallback onSeen;

  /// Opens the place they sent, on the full map.
  final VoidCallback onMap;

  static const Color _ink = AppColors.onEmergency;

  String? get _note => switch (answer) {
        AlertAnswer.failed => 'Couldn\'t tell them you\'ve seen it. Try again.',
        AlertAnswer.unconfirmed => 'Not confirmed yet. It\'s sent once you\'re online.',
        _ when others > 0 => '$others more ${others == 1 ? 'alert' : 'alerts'} after this one.',
        _ => null,
      };

  @override
  Widget build(BuildContext context) {
    final EdgeInsets safe = MediaQuery.paddingOf(context);
    return AnimatedBuilder(
      animation: stage,
      builder: (BuildContext context, _) {
        final double t = stage.value;
        return Material(
          color: AppColors.emergency,
          clipBehavior: Clip.antiAlias,
          borderRadius: BorderRadius.vertical(top: Radius.circular(AppBorderRadius.radiusSheet * t)),
          child: Center(
            heightFactor: 1,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 640),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  AppSpacing.xl + safe.left,
                  lerpDouble(safe.top + AppSpacing.xxs, AppSpacing.md, t)!,
                  AppSpacing.xl + safe.right,
                  lerpDouble(AppSpacing.xxs, safe.bottom + AppSpacing.xl, t)!,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (t == 0) _heading(context, t),
                    if (t > 0)
                      Flexible(
                        // A long message scrolls, visibly so; the button
                        // stays in view.
                        child: RawScrollbar(
                          controller: scroll,
                          thumbVisibility: t == 1,
                          thumbColor: _ink.withValues(alpha: 0.7),
                          thickness: 4,
                          radius: const Radius.circular(2),
                          crossAxisMargin: -AppSpacing.md,
                          child: SingleChildScrollView(
                            controller: scroll,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[_heading(context, t), _uncovered(_message(context))],
                            ),
                          ),
                        ),
                      ),
                    if (t > 0) _uncovered(_button(context)),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  /// Grows from nothing with [stage].
  Widget _uncovered(Widget child) => ClipRect(
        clipBehavior: stage.isCompleted ? Clip.none : Clip.hardEdge,
        child: Align(alignment: AlignmentDirectional.topStart, heightFactor: stage.value, child: child),
      );

  /// These sizes are already large. Where the person's own text size makes
  /// them larger still, they give way, so the message is in view and not only
  /// who it's from. Everything stays bigger than the text around it.
  static double _room(BuildContext context) =>
      1 / (MediaQuery.textScalerOf(context).scale(20) / 20 / 1.3).clamp(1, 1.5);

  Widget _heading(BuildContext context, double t) {
    final double k = _room(context);
    final TextStyle small =
        context.textTheme.titleMedium!.copyWith(color: _ink, fontSize: lerpDouble(16, 18, t)! * k, height: 1.3);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Expanded(
          child: GestureDetector(
            // The whole strip opens it; the arrow says so to everyone else.
            onTap: t == 0 ? onStage : null,
            excludeFromSemantics: true,
            behavior: HitTestBehavior.opaque,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 48),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Semantics(
                  liveRegion: true,
                  child: Text.rich(
                    TextSpan(
                      style: small,
                      children: <InlineSpan>[
                        TextSpan(text: t == 0 ? 'Alert from ' : 'Alert from\n'),
                        TextSpan(
                          text: from,
                          style: TextStyle(
                            fontSize: lerpDouble(16, 36 * k, t)! * k,
                            fontWeight: FontWeight.w700,
                            height: lerpDouble(1.3, 1.15, t),
                          ),
                        ),
                        TextSpan(text: '${t == 0 ? ', ' : '\n'}${LocationText.age(alert.createdAt!, now)}'),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        IconButton(
          tooltip: t == 0 ? 'Show the alert' : 'Set aside. It stays at the top.',
          style: IconButton.styleFrom(
            foregroundColor: _ink,
            minimumSize: const Size(48, 48),
            visualDensity: VisualDensity.standard,
          ),
          onPressed: onStage,
          icon: RotationTransition(
            turns: stage.drive(Tween<double>(begin: 0, end: -0.5)),
            child: const Icon(Icons.expand_more_rounded, size: 28),
          ),
        ),
      ],
    );
  }

  Widget _message(BuildContext context) {
    final SharedLocation? place = alert.place;
    final Widget words = _words(context);
    if (place == null) return words;
    final Widget map = SizedBox(
      height: 132,
      child: FamilyMap.preview(
        key: ValueKey<String>(alert.id),
        people: <MapPerson>[MapPerson(id: from, name: from, place: place)],
        onTap: onMap,
      ),
    );
    // Next to the words on a phone on its side: under them it would be cut.
    return MediaQuery.sizeOf(context).width >= 560
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Expanded(child: words),
              const SizedBox(width: AppSpacing.md),
              Expanded(child: map),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[words, const SizedBox(height: AppSpacing.sm), map],
          );
  }

  Widget _words(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          const SizedBox(height: AppSpacing.xs),
          Semantics(
            liveRegion: true,
            child: Text(
              alert.message,
              style: context.textTheme.headlineMedium?.copyWith(color: _ink, fontSize: 28 * _room(context)),
            ),
          ),
          // The time above is the alert's. A place found earlier says so.
          if (alert.place case final SharedLocation place?
              when alert.createdAt!.difference(place.recordedAt).inMinutes >= 2) ...<Widget>[
            const SizedBox(height: AppSpacing.xxs),
            Text(
              'Their location is from ${LocationText.age(place.recordedAt, now)}.',
              style: context.textTheme.bodyLarge?.copyWith(color: _ink),
            ),
          ],
          if (_note case final String note) ...<Widget>[
            const SizedBox(height: AppSpacing.sm),
            Semantics(
              liveRegion: true,
              child: Text(note, style: context.textTheme.bodyLarge?.copyWith(color: _ink)),
            ),
          ],
        ],
      );

  Widget _button(BuildContext context) {
    final bool idle = answer == AlertAnswer.none || answer == AlertAnswer.failed;
    final bool done = answer == AlertAnswer.confirmed;
    final String label = switch (answer) {
      AlertAnswer.confirmed => '$from knows',
      AlertAnswer.sending => 'Telling them…',
      _ => 'I\'ve seen it',
    };
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xl),
      child: SuccessPulse(
        trigger: done,
        color: _ink,
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: _ink,
            foregroundColor: AppColors.emergency,
            disabledBackgroundColor: done ? _ink : _ink.withValues(alpha: 0.7),
            disabledForegroundColor: AppColors.emergency,
            minimumSize: const Size(double.infinity, 64),
            visualDensity: VisualDensity.standard,
            textStyle: context.textTheme.titleLarge?.copyWith(fontSize: 22 * _room(context)),
          ),
          onPressed: idle ? onSeen : null,
          child: Semantics(
            liveRegion: done,
            child: BlurSwitcher(
              stateKey: label,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (done) ...<Widget>[
                    const Icon(Icons.check_rounded, size: 28),
                    const SizedBox(width: AppSpacing.xs),
                  ],
                  Flexible(child: Text(label, textAlign: TextAlign.center)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
