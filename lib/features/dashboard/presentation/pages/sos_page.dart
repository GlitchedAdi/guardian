import 'dart:ui';

import 'package:flutter/material.dart';

import '../../../../core/theme/theme.dart';
import 'models/alert_recipient.dart';

// ─────────────────────────────────────────────────────────────────────────────
// AlertPage — Broadcast emergency message.
// Recipients from AlertRecipient.placeholders() — no hardcoded names.
// UI only — no backend.
// ─────────────────────────────────────────────────────────────────────────────
class AlertPage extends StatefulWidget {
  const AlertPage({super.key});

  @override
  State<AlertPage> createState() => _AlertPageState();
}

class _AlertPageState extends State<AlertPage> with TickerProviderStateMixin {
  // Entrance
  late final AnimationController _fadeController;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  // Send button pulse
  late final AnimationController _pulseController;
  late final Animation<double> _pulseScale;
  late final Animation<double> _pulseOpacity;

  final TextEditingController _messageController = TextEditingController();

  // Recipient toggle state
  late final List<bool> _selected;
  final List<AlertRecipient> _recipients = AlertRecipient.placeholders();

  @override
  void initState() {
    super.initState();
    _selected = List.filled(_recipients.length, true);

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

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat();
    _pulseScale = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
    _pulseOpacity = Tween<double>(begin: 0.6, end: 0.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeOut),
    );
  }

  @override
  void dispose() {
    _fadeController.dispose();
    _pulseController.dispose();
    _messageController.dispose();
    super.dispose();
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
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // ── Header ──────────────────────────────────────────────
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.xl,
                    AppSpacing.xl,
                    AppSpacing.xl,
                    AppSpacing.md,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Alert',
                        style: textTheme.headlineSmall?.copyWith(
                          color: colors.onSurface,
                          fontWeight: FontWeight.w700,
                          letterSpacing: -0.4,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xxs),
                      Text(
                        'Broadcast an emergency message',
                        style: textTheme.bodyMedium?.copyWith(
                          color: AppColors.outline,
                        ),
                      ),
                    ],
                  ),
                ),

                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.xl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Message Input ──────────────────────────────
                        _MessageInputCard(controller: _messageController),
                        const SizedBox(height: AppSpacing.xl),

                        // ── Recipients ────────────────────────────────
                        Text(
                          'RECIPIENTS',
                          style: textTheme.labelSmall?.copyWith(
                            color: AppColors.outline,
                            letterSpacing: 1.4,
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        ...List.generate(_recipients.length, (i) {
                          return _RecipientRow(
                            recipient: _recipients[i],
                            selected: _selected[i],
                            onChanged: (v) =>
                                setState(() => _selected[i] = v ?? false),
                          );
                        }),
                        const SizedBox(height: AppSpacing.xxl),

                        // ── Send Button ────────────────────────────────
                        _SendAlertButton(
                          pulseScale: _pulseScale,
                          pulseOpacity: _pulseOpacity,
                        ),
                        const SizedBox(height: AppSpacing.xl),
                      ],
                    ),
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

// ─────────────────────────────────────────────────────────────────────────────
// _MessageInputCard
// ─────────────────────────────────────────────────────────────────────────────
class _MessageInputCard extends StatelessWidget {
  const _MessageInputCard({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return ClipRRect(
      borderRadius: AppBorderRadius.large,
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: AppBorderRadius.large,
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                AppColors.surfaceContainerHigh.withValues(alpha: 0.82),
                AppColors.surfaceContainer.withValues(alpha: 0.72),
              ],
            ),
            border: Border.all(
              color: colors.error.withValues(alpha: 0.20),
              width: 1.1,
            ),
          ),
          padding: const EdgeInsets.all(AppSpacing.md),
          child: TextField(
            controller: controller,
            maxLines: 4,
            style: textTheme.bodyMedium?.copyWith(color: colors.onSurface),
            decoration: InputDecoration(
              hintText: 'Type your emergency message…',
              hintStyle:
                  textTheme.bodyMedium?.copyWith(color: AppColors.outline),
              border: InputBorder.none,
              isDense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _RecipientRow
// ─────────────────────────────────────────────────────────────────────────────
class _RecipientRow extends StatelessWidget {
  const _RecipientRow({
    required this.recipient,
    required this.selected,
    required this.onChanged,
  });

  final AlertRecipient recipient;
  final bool selected;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final textTheme = context.textTheme;
    final colors = context.colors;

    return Container(
      margin: const EdgeInsets.only(bottom: AppSpacing.xs),
      decoration: BoxDecoration(
        borderRadius: AppBorderRadius.medium,
        color: AppColors.surfaceContainer,
        border: Border.all(
          color: selected
              ? colors.error.withValues(alpha: 0.30)
              : AppColors.outline.withValues(alpha: 0.15),
          width: 1,
        ),
      ),
      child: CheckboxListTile(
        value: selected,
        onChanged: onChanged,
        activeColor: colors.error,
        checkColor: colors.onError,
        side: BorderSide(
          color: AppColors.outline.withValues(alpha: 0.40),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: AppSpacing.xxs,
        ),
        title: Text(
          recipient.name,
          style: textTheme.bodyMedium?.copyWith(
            color: colors.onSurface,
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          recipient.relationship,
          style: textTheme.bodySmall?.copyWith(color: AppColors.outline),
        ),
        secondary: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: colors.error.withValues(alpha: 0.10),
          ),
          child: Icon(
            Icons.person_rounded,
            size: 18,
            color: colors.error,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _SendAlertButton — Full-width pulsing send button.
// ─────────────────────────────────────────────────────────────────────────────
class _SendAlertButton extends StatelessWidget {
  const _SendAlertButton({
    required this.pulseScale,
    required this.pulseOpacity,
  });

  final Animation<double> pulseScale;
  final Animation<double> pulseOpacity;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final textTheme = context.textTheme;

    return AnimatedBuilder(
      animation: pulseScale,
      builder: (context, child) {
        return Stack(
          alignment: Alignment.center,
          children: [
            // Pulse ring
            Opacity(
              opacity: pulseOpacity.value.clamp(0.0, 1.0),
              child: Transform.scale(
                scale: pulseScale.value,
                child: Container(
                  width: double.infinity,
                  height: 58,
                  decoration: BoxDecoration(
                    borderRadius: AppBorderRadius.large,
                    color: colors.error.withValues(alpha: 0.20),
                  ),
                ),
              ),
            ),
            // Button
            child!,
          ],
        );
      },
      child: SizedBox(
        width: double.infinity,
        height: 58,
        child: FilledButton.icon(
          onPressed: () {},
          style: FilledButton.styleFrom(
            backgroundColor: colors.error,
            foregroundColor: colors.onError,
            shape: RoundedRectangleBorder(
              borderRadius: AppBorderRadius.large,
            ),
          ),
          icon: const Icon(Icons.campaign_rounded, size: 22),
          label: Text(
            'SEND ALERT',
            style: textTheme.labelLarge?.copyWith(
              color: colors.onError,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.5,
            ),
          ),
        ),
      ),
    );
  }
}
