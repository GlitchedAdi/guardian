import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../auth/providers/auth_providers.dart';
import '../../dashboard/presentation/widgets/page_active.dart';
import '../../family/presentation/family_page.dart';
import '../../family/services/confirmed_write.dart';
import '../messaging.dart';

// ─────────────────────────────────────────────────────────────────────────────
// One conversation: the thread (newest at the bottom) and the message field.
// A message counts as sent only once the server has it; until then it says
// "Sending…". There are no read receipts, typing or presence indicators.
// ─────────────────────────────────────────────────────────────────────────────
class ConversationView extends ConsumerStatefulWidget {
  const ConversationView({
    super.key,
    required this.relationshipId,
    required this.otherPerson,
    this.bottomClearance = AppSpacing.md,
  });

  final String relationshipId;
  final String otherPerson;

  /// Space kept under the message field (the docked Guardian button).
  final double bottomClearance;

  @override
  ConsumerState<ConversationView> createState() => _ConversationViewState();
}

class _ConversationViewState extends ConsumerState<ConversationView> {
  final TextEditingController _text = TextEditingController();
  final FocusNode _focus = FocusNode(debugLabel: 'Message');
  static const double _shortestThread = 96;

  int _limit = messagePageSize;
  bool _marking = false;

  /// The last time tried in this visit, so a failure isn't retried forever.
  DateTime? _markedUpTo;
  String? _problem;

  /// Kept while a longer page loads, so the thread doesn't blink.
  List<FamilyMessage>? _shown;

  @override
  void dispose() {
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final String text = _text.text.trim();
    final String? uid = ref.read(currentAppUserProvider).value?.uid;
    if (text.isEmpty || uid == null) return;
    _text.clear();
    setState(() => _problem = null);
    try {
      await ref.read(messageRepositoryProvider).send(widget.relationshipId, senderUid: uid, text: text);
    } on WriteException catch (error) {
      // Unconfirmed messages stay in the thread, marked as sending.
      if (error.failure == WriteFailure.unconfirmed || !mounted) return;
      _notSent(text);
    } catch (_) {
      if (mounted) _notSent(text);
    }
  }

  void _notSent(String text) {
    // Nothing typed is lost, and nothing typed since is overwritten.
    final String since = _text.text;
    _text.text = since.isEmpty ? text : '$text\n$since';
    setState(() => _problem = 'Your message wasn\'t sent. It\'s back in the message field.');
  }

  /// Only when this page is really in view.
  void _markReadIfSeen() {
    final bool active = PageActive.of(context);
    final int unread = ref.watch(unreadMessagesProvider(widget.relationshipId));
    if (!active) _markedUpTo = null;
    if (_marking || !active || unread == 0) return;
    final String? uid = ref.read(currentAppUserProvider).value?.uid;
    final DateTime? upTo = _shown
        ?.where((FamilyMessage m) => m.senderUid != uid && m.sentAt != null)
        .firstOrNull
        ?.sentAt;
    if (uid == null || upTo == null || !(_markedUpTo?.isBefore(upTo) ?? true)) return;
    _marking = true;
    _markedUpTo = upTo;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      try {
        await ref.read(messageRepositoryProvider).markRead(widget.relationshipId, uid, upTo);
      } catch (_) {
        // Stays unread; the next message or visit tries again.
      }
      _marking = false;
      if (mounted) setState(() {}); // Something newer may have arrived.
    });
  }

  @override
  Widget build(BuildContext context) {
    final String? uid = ref.watch(currentAppUserProvider).value?.uid;
    final key = (relationshipId: widget.relationshipId, limit: _limit);
    final AsyncValue<List<FamilyMessage>> messages = ref.watch(messagesProvider(key));
    _shown = messages.value ?? _shown;
    _markReadIfSeen();

    final List<FamilyMessage>? list = _shown;
    final Widget thread;
    if (list == null) {
      thread = messages.hasError
          ? Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: ErrorState(
                  title: 'Couldn\'t load messages',
                  message: 'Check your connection and try again.',
                  onRetry: () => ref.invalidate(messagesProvider(key)),
                ),
              ),
            )
          : Center(
              child: Text(
                'Loading messages…',
                style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
              ),
            );
    } else if (list.isEmpty) {
      thread = Center(
        child: SingleChildScrollView(
          child: EmptyState(
            icon: Icons.chat_bubble_outline_rounded,
            title: 'No messages yet',
            message: 'What you write here is shared with ${widget.otherPerson}.',
          ),
        ),
      );
    } else {
      final bool more = list.length >= _limit;
      thread = ListView.builder(
        reverse: true,
        // A short thread gives way at its edge too.
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.xl, vertical: AppSpacing.md),
        itemCount: list.length + (more ? 1 : 0),
        itemBuilder: (BuildContext context, int i) {
          if (i == list.length) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() => _limit += messagePageSize),
                child: const Text('Show earlier messages'),
              ),
            );
          }
          final FamilyMessage m = list[i];
          final FamilyMessage? older = i + 1 < list.length ? list[i + 1] : null;
          final FamilyMessage? newer = i > 0 ? list[i - 1] : null;
          return Column(
            key: ValueKey<String>(m.id),
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              if (older == null ? !more : !_sameDay(m, older)) _DayLabel(day: m.sentAt ?? DateTime.now()),
              _Bubble(
                message: m,
                mine: m.senderUid == uid,
                otherPerson: widget.otherPerson,
                // The last bubble of a run carries the tail and the time.
                endsRun: newer == null || newer.senderUid != m.senderUid || !_closeInTime(m, newer),
              ),
            ],
          );
        },
      );
    }

    // The keyboard hides the docked button. The page around this has already
    // taken the keyboard out of MediaQuery.
    final bool keyboard = View.of(context).viewInsets.bottom > 0;
    final double clearance = keyboard ? AppSpacing.sm : widget.bottomClearance;
    final Widget conversation = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(child: thread),
        if (_problem != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xs, AppSpacing.xl, 0),
            child: FamilyNotice(message: _problem!, isError: true),
          ),
        _InputBar(to: widget.otherPerson, controller: _text, focusNode: _focus, onSend: _send),
        SizedBox(height: clearance),
      ],
    );

    // Too short for a thread and a full message field (a small screen with
    // large text and an alert): the whole conversation scrolls instead,
    // starting at the message field.
    final double needed = clearance +
        MediaQuery.textScalerOf(context).scale(_problem == null ? 120 : 200) +
        _shortestThread;
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints space) => SingleChildScrollView(
        reverse: true,
        primary: false,
        child: SizedBox(height: math.max(space.maxHeight, needed), child: conversation),
      ),
    );
  }

  static bool _sameDay(FamilyMessage a, FamilyMessage b) => DateUtils.isSameDay(
        a.sentAt ?? DateTime.now(),
        b.sentAt ?? DateTime.now(),
      );

  static bool _closeInTime(FamilyMessage a, FamilyMessage b) =>
      (b.sentAt ?? DateTime.now()).difference(a.sentAt ?? DateTime.now()).inMinutes < 5 && _sameDay(a, b);
}

class _DayLabel extends StatelessWidget {
  const _DayLabel({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final DateTime now = DateTime.now();
    final String label = DateUtils.isSameDay(day, now)
        ? 'Today'
        : DateUtils.isSameDay(day, DateTime(now.year, now.month, now.day - 1))
            ? 'Yesterday'
            : day.year == now.year
                ? DateFormat.MMMEd().format(day)
                : DateFormat.yMMMd().format(day);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: context.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
      ),
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.otherPerson,
    required this.endsRun,
  });

  final FamilyMessage message;
  final bool mine;
  final String otherPerson;
  final bool endsRun;

  @override
  Widget build(BuildContext context) {
    final TextTheme textTheme = context.textTheme;
    final String? time = message.pending
        ? 'Sending…'
        : message.sentAt == null
            ? null
            : DateFormat.jm().format(message.sentAt!);
    const Radius round = Radius.circular(AppBorderRadius.radiusCard);
    const Radius tail = Radius.circular(AppBorderRadius.radiusTail);

    return Semantics(
      container: true,
      label: '${mine ? 'You' : otherPerson}: ${message.text}${time == null ? '' : ', $time'}',
      child: ExcludeSemantics(
        child: Padding(
          padding: EdgeInsets.only(bottom: endsRun ? AppSpacing.sm : AppSpacing.xxs),
          child: Column(
            crossAxisAlignment: mine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                constraints: BoxConstraints(
                  maxWidth: math.min(MediaQuery.sizeOf(context).width * 0.76, 460),
                ),
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs + 2),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.only(
                    topLeft: round,
                    topRight: round,
                    bottomLeft: !mine && endsRun ? tail : round,
                    bottomRight: mine && endsRun ? tail : round,
                  ),
                  color: mine ? AppColors.primary : AppColors.surfaceContainerHigh,
                ),
                child: Text(
                  message.text,
                  style: textTheme.bodyLarge?.copyWith(
                    color: mine ? AppColors.onPrimary : AppColors.textPrimary,
                  ),
                ),
              ),
              if (time != null && (endsRun || message.pending))
                Padding(
                  padding: const EdgeInsets.only(top: AppSpacing.xxs),
                  child: Text(
                    time,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.textSecondary,
                      fontFeatures: AppTypography.tabularFigures,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.to,
    required this.controller,
    required this.focusNode,
    required this.onSend,
  });

  /// Named in the field: on a phone on its side there is no room for a title.
  final String to;

  final TextEditingController controller;
  final FocusNode focusNode;
  final Future<void> Function() onSend;

  static OutlineInputBorder _border(BorderSide side) => OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(AppBorderRadius.radiusSheet)),
        borderSide: side,
      );

  @override
  Widget build(BuildContext context) {
    // Where large text leaves no room to name them, the title above does.
    final double width =
        MediaQuery.sizeOf(context).width / (MediaQuery.textScalerOf(context).scale(16) / 16);
    return Padding(
      padding: const EdgeInsets.fromLTRB(AppSpacing.xl, AppSpacing.xs, AppSpacing.xl, 0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          Expanded(
            // Hardware keyboards: Enter sends, Shift+Enter starts a new line.
            child: CallbackShortcuts(
              bindings: <ShortcutActivator, VoidCallback>{
                const SingleActivator(LogicalKeyboardKey.enter): () => unawaited(onSend()),
              },
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: 5,
                maxLength: maxMessageLength,
                textCapitalization: TextCapitalization.sentences,
                style: context.textTheme.bodyLarge,
                decoration: InputDecoration(
                  hintText: width >= 300 ? 'Message $to' : 'Message',
                  hintMaxLines: 1,
                  counterText: '',
                  fillColor: AppColors.surfaceContainerHigh,
                  border: _border(BorderSide.none),
                  enabledBorder: _border(BorderSide.none),
                  focusedBorder: _border(
                    const BorderSide(color: AppColors.focus, width: AppColors.focusRingWidth),
                  ),
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (BuildContext context, TextEditingValue value, _) => IconButton.filled(
              tooltip: 'Send',
              style: IconButton.styleFrom(
                minimumSize: const Size(56, 56),
                visualDensity: VisualDensity.standard,
                // The theme's icon colour would make a ready button look off.
                foregroundColor: AppColors.onPrimary,
                disabledForegroundColor: AppColors.textSecondary,
                disabledBackgroundColor: AppColors.surfaceContainerHigh,
              ),
              onPressed: value.text.trim().isEmpty ? null : onSend,
              icon: const Icon(Icons.send_rounded, size: 24),
            ),
          ),
        ],
      ),
    );
  }
}
