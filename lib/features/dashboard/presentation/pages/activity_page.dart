import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/widgets.dart';
import '../widgets/dashboard_page_frame.dart';

// ─────────────────────────────────────────────────────────────────────────────
// MessagesPage — Direct conversation with the protected person.
// Messaging is not connected yet, so the thread is empty and the input is
// disabled with an honest note. The bubble layout is kept ready for when
// real messages exist. No sample messages, typing indicator or presence.
// ─────────────────────────────────────────────────────────────────────────────
class MessagesPage extends StatelessWidget {
  const MessagesPage({super.key});

  /// Filled from a real message source once messaging is connected.
  static const List<_ChatMessage> _messages = <_ChatMessage>[];

  @override
  Widget build(BuildContext context) {
    return DashboardPageFrame(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(
              DashboardLayout.gutter,
              DashboardLayout.gutter,
              DashboardLayout.gutter,
              AppSpacing.md,
            ),
            child: PageHeader(title: 'Messages'),
          ),
          const Divider(),

          // ── Thread ──────────────────────────────────────────────────────
          Expanded(
            child: _messages.isEmpty
                ? const Center(
                    child: EmptyState(
                      icon: Icons.chat_bubble_outline_rounded,
                      title: 'No messages yet',
                      message:
                          'Messaging isn\'t connected yet. Your conversation '
                          'will appear here once it is.',
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    itemCount: _messages.length,
                    itemBuilder: (context, index) =>
                        _MessageBubble(message: _messages[index]),
                  ),
          ),

          // ── Input ───────────────────────────────────────────────────────
          const _InputBar(enabled: false),
          // Keeps the input above the docked Guardian button.
          const SizedBox(
            height: DashboardLayout.floatingButtonClearance - AppSpacing.md,
          ),
        ],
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
  });

  final String text;
  final bool isSent;
  final String time;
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
    final isSent = message.isSent;
    final double maxWidth =
        math.min(MediaQuery.sizeOf(context).width * 0.72, 480);

    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        mainAxisAlignment:
            isSent ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          Flexible(
            child: Container(
              constraints: BoxConstraints(maxWidth: maxWidth),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.sm,
              ),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(AppBorderRadius.radiusCard),
                  topRight: const Radius.circular(AppBorderRadius.radiusCard),
                  bottomLeft: Radius.circular(isSent
                      ? AppBorderRadius.radiusCard
                      : AppBorderRadius.radiusTail),
                  bottomRight: Radius.circular(isSent
                      ? AppBorderRadius.radiusTail
                      : AppBorderRadius.radiusCard),
                ),
                color: isSent ? AppColors.primary : AppColors.surfaceContainerHigh,
              ),
              child: Column(
                crossAxisAlignment:
                    isSent ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Text(
                    message.text,
                    style: textTheme.bodyMedium?.copyWith(
                      color: isSent ? AppColors.onPrimary : AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Text(
                    message.time,
                    style: textTheme.bodySmall?.copyWith(
                      color: isSent
                          ? AppColors.onPrimary
                          : AppColors.textSecondary,
                      fontFeatures: AppTypography.tabularFigures,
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

// ─────────────────────────────────────────────────────────────────────────────
// _InputBar — Message input. Disabled until messaging is connected.
// ─────────────────────────────────────────────────────────────────────────────
class _InputBar extends StatelessWidget {
  const _InputBar({required this.enabled});

  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        DashboardLayout.gutter,
        AppSpacing.sm,
        AppSpacing.md,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              enabled: enabled,
              style: textTheme.bodyMedium,
              decoration: InputDecoration(
                hintText: enabled ? 'Message…' : 'Messaging isn\'t available yet',
                border: const OutlineInputBorder(
                  borderRadius: AppBorderRadius.pill,
                  borderSide: BorderSide.none,
                ),
                disabledBorder: OutlineInputBorder(
                  borderRadius: AppBorderRadius.pill,
                  borderSide: BorderSide(color: AppColors.borderSubtle),
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.sm,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.xs),
          IconButton.filled(
            tooltip: 'Send',
            onPressed: null,
            icon: const Icon(Icons.send_rounded, size: 20),
          ),
        ],
      ),
    );
  }
}
