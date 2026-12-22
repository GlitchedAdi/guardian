import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../alerts/presentation/incoming_alert_banner.dart';
import '../background_alerts.dart';

/// What this can't do, wherever it is on or offered.
const String backgroundAlertsLimits =
    'This works while your phone is on and online, and your phone may still stop it. '
    'It isn\'t an emergency service.';

/// The words for one thing the phone has to allow. `what` completes "Your
/// phone still has to allow…".
({String title, String what, String why, String action}) _words(BackgroundAlertsStep step) => switch (step) {
      BackgroundAlertsStep.notifications => (
          what: 'notifications',
          title: 'Allow notifications',
          why: 'Without them, nothing can reach you while Guardian is closed.',
          action: 'Allow',
        ),
      BackgroundAlertsStep.overlay => (
          what: 'alerts on top of other apps',
          title: 'Show alerts on top of other apps',
          why: 'In the list that opens, choose Guardian and allow it.',
          action: 'Open phone settings',
        ),
      BackgroundAlertsStep.lockScreen => (
          what: 'alerts on the lock screen',
          title: 'Show alerts on the lock screen',
          why: 'Allow full screen notifications for Guardian.',
          action: 'Open phone settings',
        ),
      BackgroundAlertsStep.battery => (
          what: 'Guardian to stay awake',
          title: 'Let Guardian stay awake',
          why: 'Otherwise alerts come late or not at all. Uses more battery.',
          action: 'Allow',
        ),
      BackgroundAlertsStep.autostart => (
          what: 'Autostart',
          title: 'Turn on Autostart',
          why: 'Find Guardian in the list and switch it on, or your phone stops it.',
          action: 'Open Autostart',
        ),
      BackgroundAlertsStep.popups => (
          what: 'pop-ups',
          title: 'Allow pop-ups while Guardian is closed',
          why: 'In the list that opens, allow "Show on Lock screen" and '
              '"Display pop-up windows while running in the background".',
          action: 'Open permissions',
        ),
    };

/// For a home screen, for as long as something is missing: that alerts can't
/// reach them, and the way to fix it. Says so whatever they answered before,
/// and takes no space once it's set up or where it isn't available.
///
/// [padding] is around the row and goes with it.
class BackgroundAlertsNotice extends ConsumerWidget {
  const BackgroundAlertsNotice({super.key, this.padding = EdgeInsets.zero});

  final EdgeInsets padding;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final BackgroundAlertsStatus status =
        ref.watch(backgroundAlertsProvider).value ?? const BackgroundAlertsStatus.unavailable();
    return _Resizing(
      child: !status.offerOnHome
          ? const SizedBox(width: double.infinity)
          : Padding(
              padding: padding,
              child: MergeSemantics(
                child: Semantics(
                  button: true,
                  child: FocusRing(
                    borderRadius: AppBorderRadius.card,
                    child: Material(
                      color: AppColors.surfaceContainer,
                      borderRadius: AppBorderRadius.card,
                      child: InkWell(
                        borderRadius: AppBorderRadius.card,
                        onTap: () => BackgroundAlertsSetupScreen.open(context),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(minHeight: 56),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                            child: Row(
                              children: <Widget>[
                                const ExcludeSemantics(
                                  child: Icon(Icons.notifications_off_outlined, size: 24, color: AppColors.caution),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Expanded(
                                  child: Text(
                                    status.notifies
                                        ? 'Alerts may be missed when Guardian is closed.'
                                        : 'Alerts can\'t reach you when Guardian is closed.',
                                    style: context.textTheme.bodyLarge,
                                  ),
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  'Fix',
                                  style: context.textTheme.titleMedium?.copyWith(color: AppColors.primary),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
    );
  }
}

/// Everything the phone needs for alerts to arrive while Guardian is closed,
/// on one screen: what is done, what is left, and one large button for the
/// next thing. It moves on by itself when they come back from the phone's
/// settings, and ends with a test they can see.
class BackgroundAlertsSetupScreen extends ConsumerStatefulWidget {
  const BackgroundAlertsSetupScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute<void>(builder: (_) => const WithIncomingAlerts(child: BackgroundAlertsSetupScreen())),
      );

  @override
  ConsumerState<BackgroundAlertsSetupScreen> createState() => _BackgroundAlertsSetupScreenState();
}

enum _Test { none, waiting, back, refused }

class _BackgroundAlertsSetupScreenState extends ConsumerState<BackgroundAlertsSetupScreen> {
  /// The step they opened themselves; otherwise the first one left.
  BackgroundAlertsStep? _chosen;

  /// Has been to the phone's settings for this step.
  BackgroundAlertsStep? _tried;
  bool _busy = false;

  _Test _test = _Test.none;
  bool _left = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onHide: () => _left = true,
      onResume: () async {
        if (!_left || _test != _Test.waiting) return;
        // Back too early: it still comes the next time they leave.
        final bool shown = await _controller.testShown();
        if (shown && mounted && _test == _Test.waiting) setState(() => _test = _Test.back);
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  BackgroundAlertsController get _controller => ref.read(backgroundAlertsProvider.notifier);

  Future<void> _while(Future<void> Function() work) async {
    if (_busy) return;
    setState(() => _busy = true);
    await work();
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _turnOn() => _while(() async {
        await _controller.turnOn();
        _tried = BackgroundAlertsStep.notifications;
      });

  Future<void> _request(BackgroundAlertsStep step) => _while(() async {
        await _controller.request(step);
        _tried = step;
      });

  Future<void> _sendTest() => _while(() async {
        final bool armed = await _controller.sendTest();
        _left = false;
        _test = armed ? _Test.waiting : _Test.refused;
      });

  Future<void> _cancelTest() => _while(() async {
        await _controller.cancelTest();
        _test = _Test.none;
      });

  void _close() => Navigator.of(context).pop();

  /// However it closes, a test that hasn't come must not surprise them later.
  void _closed() {
    if (_test == _Test.waiting) unawaited(_controller.cancelTest());
  }

  Future<void> _later() async {
    final NavigatorState navigator = Navigator.of(context);
    await _controller.dismiss();
    if (mounted) navigator.pop();
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(backgroundAlertsProvider, (AsyncValue<BackgroundAlertsStatus>? before, AsyncValue<BackgroundAlertsStatus> now) {
      if (!listEquals(before?.value?.missing, now.value?.missing) || before?.value?.on != now.value?.on) {
        setState(() {
          _chosen = null;
          _tried = null;
        });
      }
    });
    final BackgroundAlertsStatus status =
        ref.watch(backgroundAlertsProvider).value ?? const BackgroundAlertsStatus.unavailable();
    final BackgroundAlertsStep? current = _chosen ?? status.missing.firstOrNull;
    // Looking at one that is done doesn't change what comes next.
    final BackgroundAlertsStep? next = status.missing.contains(current) ? current : status.missing.firstOrNull;

    final (String title, String why) = status.ready
        ? ('Alerts now reach you when Guardian is closed', backgroundAlertsLimits)
        : (
            'Get alerts when Guardian is closed',
            status.notifies
                ? 'Notifications work. Finish these so alerts always get through.'
                : 'Right now, no alert or message can reach you unless Guardian is open.',
          );

    final (String label, VoidCallback onPressed) = !status.on
        ? ('Turn on alerts', _turnOn)
        : next != null
            ? next.canConfirm && _tried == next
                ? ('I\'ve done this', () => _while(() => _controller.confirm(next)))
                : (_words(next).action, () => _request(next))
            : switch (_test) {
                _Test.waiting => ('Cancel the test', _cancelTest),
                _Test.back => ('Yes, both came', _close),
                _ => ('Send a test', _sendTest),
              };

    return PopScope<void>(
      onPopInvokedWithResult: (bool popped, _) {
        if (popped) _closed();
      },
      child: Theme(
        data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
        child: Scaffold(
          body: SafeArea(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: AppSpacing.xxs),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(minHeight: 48),
                      child: status.ready
                          ? GuardianButton(label: 'Done', variant: GuardianButtonVariant.text, onPressed: _close)
                          : GuardianButton(label: 'Not now', variant: GuardianButtonVariant.text, onPressed: _later),
                    ),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(AppSpacing.xl, 0, AppSpacing.xl, AppSpacing.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.4,
                          child: Semantics(
                            header: true,
                            child: Text(title, style: context.textTheme.headlineMedium),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.xs),
                        Text(why, style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary)),
                        const SizedBox(height: AppSpacing.lg),
                        if (status.ready && _test != _Test.none) ...<Widget>[
                          _TestNote(
                            test: _test,
                            canFloat: status.steps.contains(BackgroundAlertsStep.popups),
                            onAgain: _sendTest,
                          ),
                          const SizedBox(height: AppSpacing.md),
                        ],
                        SuccessPulse(
                          trigger: status.ready,
                          borderRadius: AppBorderRadius.card,
                          child: Material(
                            color: AppColors.surfaceContainer,
                            borderRadius: AppBorderRadius.card,
                            clipBehavior: Clip.antiAlias,
                            child: Column(
                              children: <Widget>[
                                for (final (int i, BackgroundAlertsStep step) in status.steps.indexed)
                                  _StepRow(
                                    key: ValueKey<BackgroundAlertsStep>(step),
                                    number: i + 1,
                                    step: step,
                                    done: !status.missing.contains(step),
                                    // Nothing is asked for until it's on.
                                    open: status.on && step == current,
                                    note: _tried == step && !step.canConfirm ? 'Not allowed yet.' : null,
                                    again: _tried == step || !status.missing.contains(step),
                                    onAgain: () => _request(step),
                                    onTap: status.on ? () => setState(() => _chosen = step) : null,
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xs, AppSpacing.xl, AppSpacing.md),
                  child: GuardianButton(
                    label: label,
                    size: GuardianButtonSize.large,
                    expanded: true,
                    onPressed: onPressed,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// One line of the checklist: done, next or still to come. The open one also
/// says why, and what to look for.
class _StepRow extends StatelessWidget {
  const _StepRow({
    super.key,
    required this.number,
    required this.step,
    required this.done,
    required this.open,
    required this.note,
    required this.again,
    required this.onAgain,
    required this.onTap,
  });

  /// Under the title: the row's padding, the 28 mark and the gap.
  static const double _textInset = AppSpacing.md + 28 + AppSpacing.sm;

  final int number;
  final BackgroundAlertsStep step;
  final bool done;
  final bool open;
  final String? note;

  /// They have been there; offer to open it once more.
  final bool again;
  final VoidCallback onAgain;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final (:String title, what: _, :String why, :String action) = _words(step);
    final TextStyle? quiet = context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);
    return Material(
      color: open && !done ? AppColors.surfaceContainerHigh : Colors.transparent,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          MergeSemantics(
            child: Semantics(
              button: onTap != null,
              expanded: onTap == null ? null : open,
              value: done ? 'Done' : 'Not done',
              child: InkWell(
                onTap: onTap,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 52),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.sm),
                    child: Row(
                      children: <Widget>[
                        ExcludeSemantics(
                          child: BlurSwitcher(
                            stateKey: done,
                            child: done
                                ? const Icon(Icons.check_circle_rounded, size: 28, color: AppColors.safe)
                                : Container(
                                    width: 28,
                                    height: 28,
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: open ? AppColors.primary : AppColors.surfaceContainerHighest,
                                    ),
                                    child: Text(
                                      '$number',
                                      textScaler: TextScaler.noScaling,
                                      style: context.textTheme.labelLarge?.copyWith(
                                        color: open ? AppColors.onPrimary : AppColors.textPrimary,
                                      ),
                                    ),
                                  ),
                          ),
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            title,
                            style: open
                                ? context.textTheme.titleMedium
                                : context.textTheme.bodyLarge?.copyWith(color: done ? AppColors.textSecondary : null),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          _Resizing(
            child: !open
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(_textInset, 0, AppSpacing.md, AppSpacing.sm),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: <Widget>[
                        Semantics(liveRegion: true, child: Text(why, style: quiet)),
                        if (note != null && !done)
                          Semantics(
                            liveRegion: true,
                            child: Text(note!, style: quiet?.copyWith(color: AppColors.caution)),
                          ),
                        if (done || (again && step.canConfirm))
                          Padding(
                            padding: const EdgeInsets.only(top: AppSpacing.xs),
                            child: GuardianButton(
                              label: done ? 'Check it' : '$action again',
                              variant: GuardianButtonVariant.outlined,
                              onPressed: onAgain,
                            ),
                          ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}

/// What to do for the test, and what if it didn't come.
class _TestNote extends StatelessWidget {
  const _TestNote({required this.test, required this.canFloat, required this.onAgain});

  final _Test test;

  /// This phone (Xiaomi) has its own switch for notifications that pop up.
  final bool canFloat;
  final VoidCallback onAgain;

  @override
  Widget build(BuildContext context) {
    final (String title, String body) = switch (test) {
      _Test.waiting => (
          'Now leave Guardian',
          'Go to your home screen or lock your phone. A test alert and a test message come within 10 seconds.',
        ),
      _Test.back => (
          'Did an alert and a message come?',
          'If not, tap a step below to check it, then test again.'
              '${canFloat ? ' If the message didn\'t pop up, tap step 1 and turn on floating notifications.' : ''}',
        ),
      _ => (
          'Couldn\'t start the test',
          'Close Guardian, open it and try again.',
        ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          liveRegion: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(title, style: context.textTheme.titleLarge),
              const SizedBox(height: AppSpacing.xxs),
              Text(body, style: context.textTheme.bodyLarge),
            ],
          ),
        ),
        if (test == _Test.back)
          Padding(
            padding: const EdgeInsets.only(top: AppSpacing.sm),
            child: GuardianButton(label: 'Test again', variant: GuardianButtonVariant.tonal, onPressed: onAgain),
          ),
      ],
    );
  }
}

/// For Settings: the switch, what it does, and the way to finish or
/// test it.
/// Shows nothing where it isn't available.
class BackgroundAlertsSettings extends ConsumerWidget {
  const BackgroundAlertsSettings({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final BackgroundAlertsStatus status =
        ref.watch(backgroundAlertsProvider).value ?? const BackgroundAlertsStatus.unavailable();
    if (!status.supported) return const SizedBox.shrink();
    final BackgroundAlertsController controller = ref.read(backgroundAlertsProvider.notifier);

    return Material(
      color: AppColors.surfaceContainer,
      borderRadius: AppBorderRadius.card,
      clipBehavior: Clip.antiAlias,
      child: _Resizing(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            // The other rows' layout: 24 icon, 16 gap, 20 at the sides.
            ListTileTheme.merge(
              horizontalTitleGap: AppSpacing.md,
              minLeadingWidth: 24,
              minVerticalPadding: AppSpacing.sm,
              child: SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
                // With large text the words need its room.
                secondary: MediaQuery.textScalerOf(context).scale(1) > 1.5
                    ? null
                    : const Icon(Icons.notifications_outlined, size: 24, color: AppColors.textPrimary),
                title: Text('Alerts when Guardian is closed', style: context.textTheme.titleMedium),
                subtitle: Text(
                  status.ready
                      ? 'On. $backgroundAlertsLimits'
                      : status.on
                          ? 'On, but your phone still has to allow ${_words(status.missing.first).what}.'
                          : 'Off. Alerts and messages reach you only while Guardian is open.',
                  style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
                ),
                value: status.on,
                onChanged: (bool on) async {
                  if (!on) return controller.turnOff();
                  await controller.turnOn();
                  // The rest is done there, one thing at a time.
                  if (context.mounted && !(ref.read(backgroundAlertsProvider).value?.ready ?? true)) {
                    await BackgroundAlertsSetupScreen.open(context);
                  }
                },
              ),
            ),
            if (status.on)
              Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.lg, 0, AppSpacing.lg, AppSpacing.sm),
                child: GuardianButton(
                  label: status.ready ? 'Check or test it' : 'Finish setting up',
                  variant: GuardianButtonVariant.tonal,
                  expanded: true,
                  onPressed: () => BackgroundAlertsSetupScreen.open(context),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Grows and shrinks with what is in it. Without motion there is nothing to
/// animate, and [AnimatedSize] can't handle no duration.
class _Resizing extends StatelessWidget {
  const _Resizing({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => AppMotion.reduced(context)
      ? child
      : AnimatedSize(
          duration: AppMotion.standard,
          curve: AppMotion.change,
          alignment: Alignment.topCenter,
          child: child,
        );
}
