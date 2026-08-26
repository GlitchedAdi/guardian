import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import 'models/protected_person.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MessagesPage — Premium direct conversation UI.
// Opens directly into the protected person's conversation (no chat list).
// Uses ProtectedPerson.placeholder() — no hardcoded names.
// UI only — no backend.
// ─────────────────────────────────────────────────────────────────────────────
class MessagesPage extends StatefulWidget {
  const MessagesPage({super.key});

  @override
  State<MessagesPage> createState() => _MessagesPageState();
}

class _MessagesPageState extends State<MessagesPage>
    with TickerProviderStateMixin {
  late final AnimationController _fadeController;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  // Typing indicator animation
  late final AnimationController _typingController;

  final TextEditingController _inputController = TextEditingController();
  final ScrollController _scrollController = ScrollController();

  final ProtectedPerson _person = ProtectedPerson.placeholder();

  // Placeholder conversation messages
  final List<_ChatMessage> _messages = [
    _ChatMessage(
      text: 'Good morning! Just wanted to check in.',
      isSent: false,
      time: '09:14 AM',
      isRead: true,
    ),
    _ChatMessage(
      text: 'Good morning! I\'m on my way to the office.',
      isSent: true,
      time: '09:15 AM',
      isRead: true,
    ),
    _ChatMessage(
      text: 'Drive safe! Let me know when you reach. 🛡',
      isSent: false,
      time: '09:16 AM',
      isRead: true,
    ),
    _ChatMessage(
      text: 'Reached office. All good!',
      isSent: true,
      time: '09:48 AM',
      isRead: true,
    ),
    _ChatMessage(
      text: 'Great! Guardian is keeping an eye. Stay safe.',
      isSent: false,
      time: '09:49 AM',
      isRead: false,
    ),
  ];

  @override
  void initState() {
    super.initState();

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _fade = CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.06),
      end: Offset.zero,
    ).animate(CurvedAnimation(parent: _fadeController, curve: Curves.easeOut));
    _fadeController.forward();

    _typingController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat();
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _typingController.dispose();
    _inputController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _sendMessage() {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;
    setState(() {
      _messages.add(_ChatMessage(
        text: text,
        isSent: true,
        time: _nowTime(),
        isRead: false,
      ));
      _inputController.clear();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  String _nowTime() {
    final now = DateTime.now();
    final h = now.hour % 12 == 0 ? 12 : now.hour % 12;
    final m = now.minute.toString().padLeft(2, '0');
    final ampm = now.hour < 12 ? 'AM' : 'PM';
    return '$h:$m $ampm';
  }

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return Scaffold(
      body: FadeTransition(
        opacity: _fade,
        child: SlideTransition(
          position: _slide,
          child: SafeArea(
            child: Column(
              children: [
                // ── Header ──────────────────────────────────────────────
                _ConversationHeader(person: _person),

                // ── Messages ─────────────────────────────────────────────
                Expanded(
                  child: ListView.builder(
                    controller: _scrollController,
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    itemCount: _messages.length + 1, // +1 for typing indicator
                    itemBuilder: (context, index) {
                      if (index == _messages.length) {
                        return _TypingIndicator(
                          controller: _typingController,
                          person: _person,
                        );
                      }
                      return _MessageBubble(message: _messages[index]);
                    },
                  ),
                ),

                // ── Input Bar ──────────────────────────────────────────
                _InputBar(
                  controller: _inputController,
                  textTheme: textTheme,
                  colors: colors,
                  onSend: _sendMessage,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ChatMessage — Data class
// ─────────────────────────────────────────────────────────────────────────────
class _ChatMessage {
  const _ChatMessage({
    required this.text,
    required this.isSent,
    required this.time,
    required this.isRead,
  });

  final String text;
  final bool isSent;
  final String time;
  final bool isRead;
}

// ─────────────────────────────────────────────────────────────────────────────
// _ConversationHeader
// ─────────────────────────────────────────────────────────────────────────────
class _ConversationHeader extends StatelessWidget {
  const _ConversationHeader({required this.person});

  final ProtectedPerson person;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return ClipRRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.xl,
            vertical: AppSpacing.md,
          ),
          decoration: BoxDecoration(
            color: AppColors.surface.withValues(alpha: 0.85),
            border: Border(
              bottom: BorderSide(
                color: AppColors.outline.withValues(alpha: 0.15),
              ),
            ),
          ),
          child: Row(
            children: [
              // Avatar
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [AppColors.primary, AppColors.secondary],
                  ),
                ),
                padding: const EdgeInsets.all(2),
                child: CircleAvatar(
                  radius: 19,
                  backgroundColor: AppColors.surfaceContainer,
                  child: Text(
                    person.initial,
                    style: textTheme.titleSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: AppSpacing.md),

              // Name + status
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      person.displayName,
                      style: textTheme.titleMedium?.copyWith(
                        color: colors.onSurface,
                        letterSpacing: -0.2,
                      ),
                    ),
                    Row(
                      children: [
                        Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: Color(0xFF4ADE80),
                          ),
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Online',
                          style: textTheme.labelSmall?.copyWith(
                            color: const Color(0xFF4ADE80),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Video/call placeholder icons
              Icon(
                Icons.videocam_outlined,
                color: colors.primary,
                size: 22,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _MessageBubble
// ─────────────────────────────────────────────────────────────────────────────
class _MessageBubble extends StatelessWidget {
  const _MessageBubble({required this.message});

  final _ChatMessage message;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;
    final isSent = message.isSent;

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        mainAxisAlignment:
            isSent ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Flexible(
            child: Container(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * 0.72,
              ),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(AppBorderRadius.radiusLg),
                  topRight: const Radius.circular(AppBorderRadius.radiusLg),
                  bottomLeft: Radius.circular(
                      isSent ? AppBorderRadius.radiusLg : AppBorderRadius.radiusSm),
                  bottomRight: Radius.circular(
                      isSent ? AppBorderRadius.radiusSm : AppBorderRadius.radiusLg),
                ),
                color: isSent
                    ? colors.primary.withValues(alpha: 0.88)
                    : AppColors.surfaceContainerHigh,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.18),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: isSent
                    ? CrossAxisAlignment.end
                    : CrossAxisAlignment.start,
                children: [
                  Text(
                    message.text,
                    style: textTheme.bodyMedium?.copyWith(
                      color: isSent
                          ? AppColors.onPrimary
                          : colors.onSurface,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        message.time,
                        style: textTheme.bodySmall?.copyWith(
                          fontSize: 10,
                          color: isSent
                              ? AppColors.onPrimary.withValues(alpha: 0.65)
                              : AppColors.outline,
                        ),
                      ),
                      if (isSent) ...[
                        const SizedBox(width: 4),
                        Icon(
                          message.isRead
                              ? Icons.done_all_rounded
                              : Icons.done_rounded,
                          size: 13,
                          color: message.isRead
                              ? const Color(0xFF4ADE80)
                              : AppColors.onPrimary.withValues(alpha: 0.55),
                        ),
                      ],
                    ],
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

// ─────────────────────────────────────────────────────────────────────────────
// _TypingIndicator — Animated 3-dot typing indicator.
// ─────────────────────────────────────────────────────────────────────────────
class _TypingIndicator extends StatelessWidget {
  const _TypingIndicator({
    required this.controller,
    required this.person,
  });

  final AnimationController controller;
  final ProtectedPerson person;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.sm),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(AppBorderRadius.radiusLg),
                topRight: Radius.circular(AppBorderRadius.radiusLg),
                bottomRight: Radius.circular(AppBorderRadius.radiusLg),
                bottomLeft: Radius.circular(AppBorderRadius.radiusSm),
              ),
              color: AppColors.surfaceContainerHigh,
            ),
            child: AnimatedBuilder(
              animation: controller,
              builder: (context, _) {
                return Row(
                  mainAxisSize: MainAxisSize.min,
                  children: List.generate(3, (i) {
                    final delay = i / 3;
                    final t = ((controller.value - delay) % 1.0).clamp(0.0, 1.0);
                    final opacity = t < 0.5
                        ? t * 2
                        : (1.0 - t) * 2;
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2.5),
                      child: Opacity(
                        opacity: (0.35 + opacity * 0.65).clamp(0.0, 1.0),
                        child: Container(
                          width: 6,
                          height: 6,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: AppColors.outline,
                          ),
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _InputBar — Bottom message input bar.
// ─────────────────────────────────────────────────────────────────────────────
class _InputBar extends StatelessWidget {
  const _InputBar({
    required this.controller,
    required this.textTheme,
    required this.colors,
    required this.onSend,
  });

  final TextEditingController controller;
  final TextTheme textTheme;
  final ColorScheme colors;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.sm,
        AppSpacing.md,
        AppSpacing.sm + MediaQuery.viewInsetsOf(context).bottom,
      ),
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border(
          top: BorderSide(
            color: AppColors.outline.withValues(alpha: 0.15),
          ),
        ),
      ),
      child: Row(
        children: [
          // Attachment
          IconButton(
            onPressed: () {},
            icon: Icon(
              Icons.attach_file_rounded,
              color: AppColors.outline,
              size: 22,
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          ),

          // Text input
          Expanded(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.xs),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                borderRadius: AppBorderRadius.pill,
                color: AppColors.surfaceContainer,
                border: Border.all(
                  color: AppColors.outline.withValues(alpha: 0.15),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: controller,
                      style: textTheme.bodyMedium
                          ?.copyWith(color: colors.onSurface),
                      decoration: InputDecoration(
                        hintText: 'Message…',
                        hintStyle:
                            textTheme.bodyMedium?.copyWith(color: AppColors.outline),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                      onSubmitted: (_) => onSend(),
                    ),
                  ),
                  Icon(
                    Icons.sentiment_satisfied_rounded,
                    color: AppColors.outline,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),

          // Voice / send
          ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, _) {
              final hasText = value.text.trim().isNotEmpty;
              return AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: hasText
                    ? GestureDetector(
                        key: const ValueKey('send'),
                        onTap: onSend,
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: colors.primary,
                          ),
                          child: Icon(
                            Icons.send_rounded,
                            size: 18,
                            color: AppColors.onPrimary,
                          ),
                        ),
                      )
                    : IconButton(
                        key: const ValueKey('mic'),
                        onPressed: () {},
                        icon: Icon(
                          Icons.mic_rounded,
                          color: AppColors.outline,
                          size: 22,
                        ),
                        padding: EdgeInsets.zero,
                        constraints:
                            const BoxConstraints(minWidth: 36, minHeight: 36),
                      ),
              );
            },
          ),
        ],
      ),
    );
  }
}
