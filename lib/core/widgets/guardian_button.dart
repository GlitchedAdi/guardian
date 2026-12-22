import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'blur_switcher.dart';
import 'focus_ring.dart';
import 'success_pulse.dart';

/// [emergency] is reserved for emergency actions (e.g. Send alert).
enum GuardianButtonVariant { filled, tonal, outlined, text, emergency }

/// [large] is 64 high, for the one main action in the thumb zone. Pair it with
/// `expanded: true`.
enum GuardianButtonSize { regular, large }

/// The app's button.
///
/// [isLoading] shows a spinner without changing the button's size.
/// [isSuccess] morphs the label into [successLabel] with a check and pulses
/// once; set it only after the server confirms, and clear it when the action is
/// available again. Both states ignore presses. Keep [successLabel] about as
/// short as [label]: it is fitted into the same width.
class GuardianButton extends StatefulWidget {
  const GuardianButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.variant = GuardianButtonVariant.filled,
    this.isLoading = false,
    this.expanded = false,
    this.size = GuardianButtonSize.regular,
    this.isSuccess = false,
    this.successLabel = 'Done',
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget? icon;
  final GuardianButtonVariant variant;
  final bool isLoading;
  final bool expanded;
  final GuardianButtonSize size;
  final bool isSuccess;
  final String successLabel;

  @override
  State<GuardianButton> createState() => _GuardianButtonState();
}

class _GuardianButtonState extends State<GuardianButton> {
  bool _pressed = false;

  void _setPressed(bool value) {
    if (value != _pressed) setState(() => _pressed = value);
  }

  @override
  Widget build(BuildContext context) {
    final GuardianButtonVariant variant = widget.variant;
    final bool settled = widget.isLoading || widget.isSuccess;
    final VoidCallback? onPressed = settled ? null : widget.onPressed;
    final bool emergency = variant == GuardianButtonVariant.emergency;
    final bool large = widget.size == GuardianButtonSize.large;

    final (Color? background, Color foreground) = switch (variant) {
      GuardianButtonVariant.filled => (AppColors.primary, AppColors.onPrimary),
      GuardianButtonVariant.tonal => (
        AppColors.surfaceContainerHighest,
        AppColors.primary,
      ),
      GuardianButtonVariant.emergency => (
        AppColors.emergency,
        AppColors.onEmergency,
      ),
      GuardianButtonVariant.outlined ||
      GuardianButtonVariant.text => (null, AppColors.primary),
    };

    final BorderRadius radius = large
        ? AppBorderRadius.card
        : AppBorderRadius.control;
    final ButtonStyle style = FilledButton.styleFrom(
      minimumSize: large
          ? const Size(64, 64)
          : emergency
          ? const Size(0, 56)
          : null,
      iconSize: large ? 24 : null,
      textStyle: large
          ? context.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
              height: 1.25,
            )
          : context.textTheme.labelLarge?.copyWith(fontSize: 16),
      shape: large ? RoundedRectangleBorder(borderRadius: radius) : null,
      backgroundColor: background,
      foregroundColor: foreground,
      // Working and done are not "unavailable", so they keep their colours.
      // Disabled emergency keeps its identity but reads clearly inactive.
      disabledBackgroundColor: settled
          ? background
          : emergency
          ? AppColors.emergency.withValues(alpha: 0.28)
          : null,
      disabledForegroundColor: settled
          ? foreground
          : emergency
          ? AppColors.onEmergency.withValues(alpha: 0.62)
          : null,
    );

    final Widget child = _ButtonContent(
      label: widget.label,
      icon: widget.icon,
      isLoading: widget.isLoading && !widget.isSuccess,
      isSuccess: widget.isSuccess,
      successLabel: widget.successLabel,
      color: foreground,
    );

    final Widget button = switch (variant) {
      GuardianButtonVariant.filled ||
      GuardianButtonVariant.emergency => FilledButton(
        onPressed: onPressed,
        style: style,
        child: child,
      ),
      GuardianButtonVariant.tonal => FilledButton.tonal(
        onPressed: onPressed,
        style: style,
        child: child,
      ),
      GuardianButtonVariant.outlined => OutlinedButton(
        onPressed: onPressed,
        style: style,
        child: child,
      ),
      GuardianButtonVariant.text => TextButton(
        onPressed: onPressed,
        style: style,
        child: child,
      ),
    };

    // Filled surfaces get the offset focus ring; text and outlined variants
    // get their focus border from the theme.
    final Widget focusable = switch (variant) {
      GuardianButtonVariant.filled ||
      GuardianButtonVariant.tonal ||
      GuardianButtonVariant.emergency => FocusRing(
        borderRadius: radius,
        child: button,
      ),
      GuardianButtonVariant.outlined || GuardianButtonVariant.text => button,
    };

    // Answers on touch down, before the tap is even recognised.
    final Widget pressable = Listener(
      onPointerDown: (_) => _setPressed(onPressed != null),
      onPointerUp: (_) => _setPressed(false),
      onPointerCancel: (_) => _setPressed(false),
      child: AnimatedScale(
        scale: _pressed && !AppMotion.reduced(context) ? 0.97 : 1,
        duration: AppMotion.of(
          context,
          _pressed ? AppMotion.microExit : AppMotion.micro,
        ),
        curve: AppMotion.enter,
        child: focusable,
      ),
    );

    final Widget result = SuccessPulse(
      trigger: widget.isSuccess,
      // The button's own colour: green after an alert would say "safe".
      color: emergency ? AppColors.emergencyOnDark : AppColors.primary,
      borderRadius: radius,
      child: pressable,
    );

    if (widget.expanded) {
      return SizedBox(width: double.infinity, child: result);
    }

    return result;
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.icon,
    required this.isLoading,
    required this.isSuccess,
    required this.successLabel,
    required this.color,
  });

  final String label;
  final Widget? icon;
  final bool isLoading;
  final bool isSuccess;
  final String successLabel;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final Widget? icon = this.icon;
    final bool idle = !isLoading && !isSuccess;

    return Stack(
      alignment: Alignment.center,
      children: <Widget>[
        // Always laid out, so the button keeps its size in every state. Still
        // read out while busy; replaced by the success label once done.
        Semantics(
          excludeSemantics: isSuccess,
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(end: idle ? 1 : 0),
            duration: AppMotion.of(context, AppMotion.standard),
            builder: (BuildContext context, double value, Widget? child) =>
                BlurFade(animation: AlwaysStoppedAnimation(value), child: child!),
            child: BlurSwitcher(
              stateKey: (label, icon is Icon ? icon.icon : null),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  if (icon != null) ...<Widget>[icon, AppSpacing.xs.hSpace],
                  // Wraps at large text instead of overflowing the button.
                  Flexible(child: Text(label, textAlign: TextAlign.center)),
                ],
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: BlurSwitcher(
            stateKey: isSuccess ? 'success' : isLoading ? 'busy' : 'idle',
            child: isSuccess
                ? Semantics(
                    liveRegion: true,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          const Icon(Icons.check_rounded),
                          AppSpacing.xs.hSpace,
                          Text(successLabel),
                        ],
                      ),
                    ),
                  )
                : isLoading
                ? SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.4,
                      color: color,
                    ),
                  )
                : const SizedBox.shrink(),
          ),
        ),
      ],
    );
  }
}
