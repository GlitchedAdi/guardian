import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/providers/auth_providers.dart';
import '../../family/models/models.dart';
import '../../family/presentation/family_page.dart';
import '../../family/services/confirmed_write.dart';
import '../../location/models/location_models.dart';
import '../../location/presentation/location_text.dart';
import '../../location/providers/location_providers.dart';
import '../../push/push.dart';
import '../alerts.dart';
import 'alert_place.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Sending an alert, from either side of a connection.
// "Sent" is claimed only once the server has confirmed it, and "seen" only
// when the other person says so. A location that can't be found quickly never
// holds the alert back: it goes without, and says so. Red is reserved for the
// send action. Ready-made messages come first and are large: they are what a
// frightened or hurried person can use.
// It fills the page: the choices scroll, and Send stays in view under them, or
// next to them on a phone on its side. Once the server has the alert, the
// button turns into what happened to it: sent, then seen.
// ─────────────────────────────────────────────────────────────────────────────
class AlertComposer extends ConsumerStatefulWidget {
  const AlertComposer({
    super.key,
    required this.recipients,
    required this.suggestions,
    this.initialMessage = '',
    this.includeLocation = false,
    this.title = 'Alert',
    this.bottomClearance = AppSpacing.xl,
  });

  static const String intro = 'It stays on their screen until they\'ve seen it.';

  final String title;

  /// Space kept under the button (the docked Guardian button).
  final double bottomClearance;

  final List<GuardianRelationship> recipients;

  /// Ready-made messages, for when typing isn't possible.
  final List<String> suggestions;
  final String initialMessage;

  /// Whether location starts included: only for someone who already shares
  /// theirs with one of [recipients]. In an emergency it goes to all of them,
  /// and the switch says so.
  final bool includeLocation;

  /// An alert never waits longer than this for a location.
  static const Duration locationLimit = Duration(seconds: 8);

  /// Nobody can know from here how the other phone is set up, so it says when
  /// an alert arrives rather than that it will.
  static const String deliveryNote = pushEnabled
      ? 'In an emergency, call your local emergency services as well.'
      : 'They see it when Guardian is open, or if they turned on alerts for when it\'s '
          'closed. In an emergency, call your local emergency services.';

  @override
  ConsumerState<AlertComposer> createState() => _AlertComposerState();
}

enum _Stage { idle, locating, sending }

class _AlertComposerState extends ConsumerState<AlertComposer> {
  /// The ready-made message chosen; null while they write their own.
  late String? _choice = _firstChoice;
  late final TextEditingController _own =
      TextEditingController(text: _choice == null ? widget.initialMessage : '');
  final ScrollController _scroll = ScrollController();
  final Set<String> _excluded = <String>{};
  bool? _includeLocation;
  _Stage _stage = _Stage.idle;
  _Sent? _sent;
  String? _problem;

  /// On a phone on its side, the button goes next to the choices.
  static const double _besideWidth = 560;
  static const double _besideHeight = 480;

  /// With less height than this for normal text, only what is needed to
  /// choose and send stays in view.
  static const double _roomy = 560;

  /// Of the choices, however much the rest needs.
  static const double _peek = 72;

  String? get _firstChoice =>
      widget.suggestions.contains(widget.initialMessage) ? widget.initialMessage : null;

  bool get _withLocation => _includeLocation ?? widget.includeLocation;

  List<String> get _chosen => <String>[
        for (final GuardianRelationship r in widget.recipients)
          if (!_excluded.contains(r.id)) r.id,
      ];

  String get _message => _choice ?? _own.text.trim();

  void _choose(String message) {
    // One message at a time: what is highlighted is what is sent.
    _own.clear();
    FocusScope.of(context).unfocus();
    setState(() {
      _choice = message;
      _sent = null;
    });
  }

  void _sendAnother() => setState(() {
        _sent = null;
        _choice = _firstChoice;
      });

  @override
  void dispose() {
    _own.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<DeviceLocation?> _locate() async {
    final source = ref.read(deviceLocationSourceProvider);
    try {
      if (await source.requestAccess() != LocationAccess.granted) return null;
      return await source.currentLocation().timeout(AlertComposer.locationLimit);
    } catch (_) {
      return null;
    }
  }

  Future<void> _send() async {
    final String message = _message;
    final String? uid = ref.read(currentAppUserProvider).value?.uid;
    final List<String> to = _chosen;
    if (message.isEmpty || to.isEmpty || uid == null || _stage != _Stage.idle || _sent != null) return;
    final bool wantsLocation = _withLocation;
    final Set<String> before = <String>{
      for (final String id in to)
        for (final FamilyAlert a in ref.read(alertsProvider(id)).value ?? const <FamilyAlert>[]) a.id,
    };
    setState(() {
      _stage = wantsLocation ? _Stage.locating : _Stage.sending;
      _problem = null;
    });
    final DeviceLocation? place = wantsLocation ? await _locate() : null;
    if (!mounted) return;
    setState(() => _stage = _Stage.sending);
    try {
      final AlertRepository alerts = ref.read(alertRepositoryProvider);
      bool attached = place != null;
      try {
        await alerts.send(to, senderUid: uid, message: message, place: place);
      } on WriteException catch (error) {
        // The location itself can be what's refused (e.g. a wrong clock on
        // this device). The alert matters more.
        if (error.failure != WriteFailure.refused || place == null) rethrow;
        await alerts.send(to, senderUid: uid, message: message);
        attached = false;
      }
      if (!mounted) return;
      _own.clear();
      setState(() {
        _stage = _Stage.idle;
        _choice = null;
        _sent = _Sent(
          to: to.toSet(),
          message: message,
          before: before,
          note: wantsLocation && place == null
              ? 'Alert sent, without your location: it couldn\'t be found.'
              : wantsLocation && !attached
                  ? 'Alert sent, without your location: it couldn\'t be included.'
                  : null,
        );
      });
    } on AlertPartlySent catch (partly) {
      _fail('Couldn\'t confirm that everyone was sent your alert. Call them directly: '
          '${_names(<String>[
        for (final GuardianRelationship r in widget.recipients)
          if (partly.missing.contains(r.id)) r.otherPerson(uid),
      ])}.');
    } on WriteException catch (error) {
      _fail(_reason(error.failure));
    } catch (_) {
      _fail(_reason(WriteFailure.failed));
    }
  }

  /// What to do comes before the details: it may be all someone reads.
  static String _reason(WriteFailure failure) => failure == WriteFailure.unconfirmed
      ? 'Couldn\'t confirm it was sent. Don\'t wait: call them, or your local emergency '
          'services. It will go out when you\'re back online.'
      : 'Your alert wasn\'t sent. Try again, or call them directly.';

  void _fail(String problem) {
    if (!mounted) return;
    setState(() {
      _stage = _Stage.idle;
      _problem = problem;
    });
    // Where there is little room, it is at the top of the choices.
    if (_scroll.hasClients && _scroll.offset > 0 && _problemOnTop) _scroll.jumpTo(0);
  }

  bool _problemOnTop = false;

  @override
  Widget build(BuildContext context) {
    final bool busy = _stage != _Stage.idle;
    final int tooLong = _message.length - maxAlertLength;
    final TextStyle? note = context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary);
    final _Sent? sent = _sent;
    final String uid = ref.watch(currentAppUserProvider).value?.uid ?? '';
    final List<(FamilyAlert?, String)> outcome = <(FamilyAlert?, String)>[
      if (sent != null)
        for (final GuardianRelationship r in widget.recipients)
          if (sent.to.contains(r.id))
            (sent.find(ref.watch(alertsProvider(r.id)).value, uid), r.otherPerson(uid)),
    ];
    final bool allSeen =
        outcome.isNotEmpty && outcome.every(((FamilyAlert?, String) o) => o.$1?.acknowledgedAt != null);

    // The button becomes what happened to the alert, and grows to say it.
    final Widget swap = BlurSwitcher(
      stateKey: sent != null,
      alignment: Alignment.bottomCenter,
      child: sent != null
          ? _SentPanel(outcome: outcome, allSeen: allSeen, note: sent.note, onAnother: _sendAnother)
          : GuardianButton(
              label: 'Send alert',
              icon: const Icon(Icons.campaign_rounded),
              variant: GuardianButtonVariant.emergency,
              size: GuardianButtonSize.large,
              expanded: true,
              isLoading: busy,
              onPressed: _message.isEmpty || tooLong > 0 || _chosen.isEmpty ? null : _send,
            ),
    );
    final Widget action = SuccessPulse(
      trigger: sent == null ? null : allSeen ? 'seen' : 'sent',
      borderRadius: AppBorderRadius.card,
      child: AppMotion.reduced(context)
          ? swap
          : AnimatedSize(
              duration: AppMotion.standard,
              curve: AppMotion.enter,
              alignment: Alignment.bottomCenter,
              clipBehavior: Clip.none,
              child: swap,
            ),
    );
    final Widget working = Semantics(
      liveRegion: true,
      child: Text(_stage == _Stage.locating ? 'Finding your location…' : 'Sending…', style: note),
    );
    final Widget delivery = Text(AlertComposer.deliveryNote, style: note);
    final Widget? problem = _problem == null || busy || sent != null
        ? null
        : FamilyNotice(message: _problem!, isError: true);

    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: LayoutBuilder(
        builder: (BuildContext context, BoxConstraints space) {
          // The keyboard hides the docked button. The page around this has
          // already taken the keyboard out of MediaQuery.
          final double clearance =
              View.of(context).viewInsets.bottom > 0 ? AppSpacing.sm : widget.bottomClearance;
          final bool beside = space.maxWidth >= _besideWidth && space.maxHeight < _besideHeight;
          final bool tight =
              space.maxHeight / (MediaQuery.textScalerOf(context).scale(16) / 16) < _roomy;
          _problemOnTop = tight && !beside;

          final Widget? status = busy
              ? working
              : _problemOnTop || sent != null
                  ? null
                  : problem ?? delivery;
          final Widget choices = SingleChildScrollView(
            controller: _scroll,
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
              AppSpacing.xl,
              tight ? AppSpacing.md : AppSpacing.xl,
              beside ? AppSpacing.md : AppSpacing.xl,
              beside ? clearance : AppSpacing.md,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (tight)
                  // Room for the first message, not for a bigger title.
                  MediaQuery.withClampedTextScaling(
                    maxScaleFactor: 1.2,
                    child: PageHeader(title: widget.title),
                  )
                else
                  PageHeader(title: widget.title, subtitle: AlertComposer.intro),
                SizedBox(height: tight ? AppSpacing.sm : AppSpacing.xl),
                if (_problemOnTop && problem != null) ...<Widget>[
                  problem,
                  const SizedBox(height: AppSpacing.md),
                ],
                ..._choices(busy: busy, tooLong: tooLong, note: note, tight: tight),
                if (_problemOnTop || sent != null)
                  Padding(padding: const EdgeInsets.only(top: AppSpacing.md), child: delivery),
                AlertHistory(
                  connections: widget.recipients,
                  except: <String>{for (final (FamilyAlert? a, _) in outcome) ?a?.id},
                ),
              ],
            ),
          );
          final Widget footer = SingleChildScrollView(
            // If even this doesn't fit, the button is what stays in view.
            reverse: !beside,
            padding: EdgeInsets.fromLTRB(
              beside ? AppSpacing.md : AppSpacing.xl,
              beside ? AppSpacing.xl : AppSpacing.sm,
              AppSpacing.xl,
              clearance,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (!beside && status != null) ...<Widget>[status, const SizedBox(height: AppSpacing.sm)],
                KeyedSubtree(key: const ValueKey<String>('action'), child: action),
                if (beside && status != null) ...<Widget>[const SizedBox(height: AppSpacing.sm), status],
              ],
            ),
          );
          return Flex(
            direction: beside ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(child: choices),
              if (beside)
                Expanded(child: footer)
              else
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: math.max(0, space.maxHeight - _peek)),
                  child: footer,
                ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _choices({
    required bool busy,
    required int tooLong,
    required TextStyle? note,
    required bool tight,
  }) {
    final TextTheme textTheme = context.textTheme;
    final bool own = _choice == null && _own.text.trim().isNotEmpty;
    // No outline: it is one more message to pick, not a form.
    const OutlineInputBorder border = OutlineInputBorder(
      borderRadius: AppBorderRadius.card,
      borderSide: BorderSide.none,
      gapPadding: 0,
    );
    return <Widget>[
      Wrap(
        spacing: AppSpacing.xs,
        runSpacing: AppSpacing.xs,
        children: <Widget>[
          for (final GuardianRelationship r in widget.recipients)
            _Recipient(
              name: _name(r),
              avatarName: r.otherPersonName(_me(r)),
              chosen: !_excluded.contains(r.id),
              // Alone, there is nothing to choose.
              onChanged: widget.recipients.length == 1
                  ? null
                  : (bool on) {
                      if (busy) return;
                      setState(() => on ? _excluded.remove(r.id) : _excluded.add(r.id));
                    },
            ),
        ],
      ),
      SizedBox(height: tight ? AppSpacing.sm : AppSpacing.lg),
      for (final (int i, String s) in widget.suggestions.indexed) ...<Widget>[
        _QuickMessage(
          text: s,
          // The likeliest one leads.
          large: i == 0,
          chosen: _choice == s,
          onTap: busy ? null : () => _choose(s),
        ),
        const SizedBox(height: AppSpacing.xs),
      ],
      TextField(
        // Keeps what is being typed when a notice appears above it.
        key: const ValueKey<String>('own'),
        controller: _own,
        minLines: 1,
        maxLines: 5,
        enabled: !busy,
        textCapitalization: TextCapitalization.sentences,
        style: textTheme.titleMedium,
        decoration: InputDecoration(
          hintText: 'Or write your own',
          hintStyle: textTheme.titleMedium?.copyWith(color: AppColors.textSecondary),
          fillColor: own ? AppColors.surfaceContainerHighest : AppColors.surfaceContainer,
          border: border,
          enabledBorder: border,
          disabledBorder: border,
          focusedBorder: border.copyWith(
            borderSide: const BorderSide(color: AppColors.focus, width: AppColors.focusRingWidth),
          ),
          contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: 18),
        ),
        onChanged: (String text) => setState(() {
          if (text.isNotEmpty) _choice = null;
          _sent = null;
        }),
      ),
      if (tooLong > 0) ...<Widget>[
        const SizedBox(height: AppSpacing.xs),
        Text(
          'Shorten your message by $tooLong characters to send it.',
          style: textTheme.bodyMedium?.copyWith(color: AppColors.error),
        ),
      ],
      const SizedBox(height: AppSpacing.xs),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: Text('Include my location', style: textTheme.titleSmall),
        subtitle: Text(
          widget.recipients.length == 1
              ? 'Sent once, with this alert only.'
              : 'Sent once, with this alert, to everyone chosen above.',
          style: note,
        ),
        value: _withLocation,
        onChanged: busy ? null : (bool on) => setState(() => _includeLocation = on),
      ),
    ];
  }

  String _me(GuardianRelationship r) =>
      ref.watch(currentAppUserProvider).value?.uid ?? r.guardianUid;

  String _name(GuardianRelationship r) => r.otherPerson(_me(r));
}

/// An alert the server has: what it said and who it went to.
class _Sent {
  const _Sent({required this.to, required this.message, required this.before, required this.note});

  final Set<String> to;
  final String message;

  /// The alerts that were already there.
  final Set<String> before;
  final String? note;

  FamilyAlert? find(List<FamilyAlert>? alerts, String uid) => alerts
      ?.where((FamilyAlert a) => a.senderUid == uid && a.message == message && !before.contains(a.id))
      .firstOrNull;
}

/// What the send button turns into: sent, and then who has seen it.
class _SentPanel extends ConsumerWidget {
  const _SentPanel({
    required this.outcome,
    required this.allSeen,
    required this.note,
    required this.onAnother,
  });

  final List<(FamilyAlert?, String)> outcome;
  final bool allSeen;
  final String? note;
  final VoidCallback onAnother;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextTheme textTheme = context.textTheme;
    final DateTime now = ref.watch(locationClockProvider)();
    final DateTime? at = outcome.map(((FamilyAlert?, String) o) => o.$1?.createdAt).nonNulls.firstOrNull;
    final List<String> waiting = <String>[
      for (final (FamilyAlert? a, String name) in outcome)
        if (a?.acknowledgedAt == null) name,
    ];
    final List<String> seen = <String>[
      for (final (FamilyAlert? a, String name) in outcome)
        if (a != null && a.acknowledgedAt != null) '$name saw it at ${_clock(a.acknowledgedAt!, now)}.',
    ];
    final String status = <String>[
      ...seen,
      if (seen.isEmpty) 'Not seen yet.' else if (waiting.isNotEmpty) 'Not seen yet by ${_names(waiting)}.',
    ].join(' ');

    return Material(
      color: AppColors.surfaceContainerHigh,
      borderRadius: AppBorderRadius.card,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(AppSpacing.md, AppSpacing.md, AppSpacing.md, AppSpacing.xxs),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const ExcludeSemantics(
              child: Icon(Icons.check_circle_rounded, size: 28, color: AppColors.safe),
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  MergeSemantics(
                    child: Semantics(
                      liveRegion: true,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          BlurSwitcher(
                            stateKey: allSeen,
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              allSeen ? 'Seen' : 'Sent',
                              style: textTheme.titleLarge?.copyWith(color: AppColors.safe),
                            ),
                          ),
                          Text(
                            'To ${_names(<String>[for (final (_, String name) in outcome) name])}'
                            '${at == null ? '' : ' at ${_clock(at, now)}'}.',
                            style: textTheme.bodyLarge,
                          ),
                          BlurSwitcher(
                            stateKey: status,
                            alignment: AlignmentDirectional.topStart,
                            child: Text(status, style: textTheme.bodyLarge),
                          ),
                          if (note != null) Text(note!, style: textTheme.bodyLarge),
                        ],
                      ),
                    ),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      // The words line up with those above.
                      padding: EdgeInsets.zero,
                    ),
                    onPressed: onAnother,
                    child: const Text('Send another'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// "Meera", "Meera and Dev", "Meera, Dev and Asha".
String _names(List<String> names) => names.length < 2
    ? names.join()
    : '${names.take(names.length - 1).join(', ')} and ${names.last}';

String _clock(DateTime at, DateTime now) => DateUtils.isSameDay(at, now)
    ? DateFormat.jm().format(at)
    : '${DateFormat.jm().format(at)}, ${DateFormat.MMMd().format(at)}';

/// Who gets the alert. With several people, tapping one leaves them out.
class _Recipient extends StatelessWidget {
  const _Recipient({
    required this.name,
    required this.avatarName,
    required this.chosen,
    required this.onChanged,
  });

  final String name;
  final String? avatarName;
  final bool chosen;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final ValueChanged<bool>? onChanged = this.onChanged;
    final Widget person = Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        PersonAvatar(name: avatarName, size: PersonAvatar.small),
        const SizedBox(width: AppSpacing.sm),
        Flexible(
          child: Text(
            name,
            style: context.textTheme.titleLarge?.copyWith(
              fontSize: onChanged == null ? null : 18,
              color: chosen ? null : AppColors.textSecondary,
            ),
          ),
        ),
        if (onChanged != null) ...<Widget>[
          const SizedBox(width: AppSpacing.xs),
          BlurSwitcher(
            stateKey: chosen,
            child: Icon(
              chosen ? Icons.check_circle_rounded : Icons.circle_outlined,
              size: 24,
              color: chosen ? AppColors.primary : AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
    if (onChanged == null) return person;
    return MergeSemantics(
      child: Semantics(
        checked: chosen,
        child: FocusRing(
          borderRadius: AppBorderRadius.sheet,
          child: Material(
            color: chosen ? AppColors.surfaceContainerHighest : AppColors.surface,
            borderRadius: AppBorderRadius.sheet,
            child: InkWell(
              borderRadius: AppBorderRadius.sheet,
              onTap: () => onChanged(!chosen),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(AppSpacing.xxs, AppSpacing.xxs, AppSpacing.sm, AppSpacing.xxs),
                child: person,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A ready-made message: one large target, one press.
class _QuickMessage extends StatelessWidget {
  const _QuickMessage({
    required this.text,
    required this.large,
    required this.chosen,
    required this.onTap,
  });

  final String text;
  final bool large;
  final bool chosen;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        button: true,
        selected: chosen,
        child: FocusRing(
          borderRadius: AppBorderRadius.card,
          child: Material(
            // Set apart, but quieter than the one button that sends it.
            color: chosen ? AppColors.surfaceContainerHighest : AppColors.surfaceContainer,
            borderRadius: AppBorderRadius.card,
            child: InkWell(
              borderRadius: AppBorderRadius.card,
              onTap: onTap,
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: large ? 76 : 60),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.sm),
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          text,
                          style: (large ? context.textTheme.titleLarge : context.textTheme.titleMedium)
                              ?.copyWith(color: chosen ? AppColors.primary : null),
                        ),
                      ),
                      BlurSwitcher(
                        stateKey: chosen,
                        child: chosen
                            ? const Icon(Icons.check_circle_rounded, size: 24, color: AppColors.primary)
                            : const SizedBox.square(dimension: 24),
                      ),
                    ],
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

/// Recent alerts: whether the ones they sent were seen, and where the people
/// who alerted them were, which stays reachable after "I've seen it".
class AlertHistory extends ConsumerWidget {
  const AlertHistory({super.key, required this.connections, this.except = const <String>{}});

  final List<GuardianRelationship> connections;

  /// Alerts already shown elsewhere on the page.
  final Set<String> except;

  /// Of each kind. Enough to see what became of the last one.
  static const int shown = 3;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? uid = ref.watch(currentAppUserProvider).value?.uid;
    if (uid == null) return const SizedBox.shrink();
    final DateTime now = ref.watch(locationClockProvider)();
    final List<(FamilyAlert, String)> all = <(FamilyAlert, String)>[
      for (final GuardianRelationship r in connections)
        for (final FamilyAlert a in ref.watch(alertsProvider(r.id)).value ?? const <FamilyAlert>[])
          if (!except.contains(a.id)) (a, r.otherPerson(uid)),
    ]..sort((a, b) => (b.$1.createdAt ?? now).compareTo(a.$1.createdAt ?? now));
    // An unanswered one is on the alert itself, in front of every screen.
    final Iterable<(FamilyAlert, String)> received = all
        .where(((FamilyAlert, String) x) => x.$1.senderUid != uid && x.$1.acknowledgedAt != null)
        .take(shown);
    final Iterable<(FamilyAlert, String)> sent =
        all.where(((FamilyAlert, String) x) => x.$1.senderUid == uid).take(shown);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (received.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xxl),
          const SectionHeader(title: 'Alerts you received'),
          for (final (FamilyAlert a, String who) in received) ...<Widget>[
            _PastAlert(
              message: a.message,
              detail: 'From $who, ${LocationText.age(a.createdAt!, now)}. You\'ve seen it.',
            ),
            if (a.place != null) AlertPlaceButton(alert: a, from: who),
          ],
        ],
        if (sent.isNotEmpty) ...<Widget>[
          const SizedBox(height: AppSpacing.xxl),
          const SectionHeader(title: 'Alerts you sent'),
          for (final (FamilyAlert a, String who) in sent)
            _PastAlert(
              message: a.message,
              detail: a.createdAt == null
                  ? 'To $who. Not confirmed yet.'
                  : a.acknowledgedAt == null
                      ? 'To $who, ${LocationText.age(a.createdAt!, now)}. Not seen yet.'
                      : '$who saw it at ${_clock(a.acknowledgedAt!, now)}.',
            ),
        ],
      ],
    );
  }
}

class _PastAlert extends StatelessWidget {
  const _PastAlert({required this.message, required this.detail});

  final String message;
  final String detail;

  @override
  Widget build(BuildContext context) => MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(message, style: context.textTheme.titleSmall),
              Text(
                detail,
                style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
            ],
          ),
        ),
      );
}
