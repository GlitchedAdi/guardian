import 'dart:ui' show ImageFilter;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';
import '../../../../core/widgets/guardian_icon.dart';
import 'dashboard_page_frame.dart';

/// The docked navigation button. It shows where the person is; a tap opens the
/// wheel, and a hold (or a swipe that starts on it) turns the wheel in the
/// same motion.
class GuardianFloatingButton extends StatefulWidget {
  const GuardianFloatingButton({
    super.key,
    required this.outlineAsset,
    required this.filledAsset,
    required this.onTap,
    required this.onHoldStart,
    required this.onHoldMove,
    required this.onHoldEnd,
    this.unread = 0,
  });

  final String outlineAsset;
  final String filledAsset;
  final VoidCallback onTap;

  final VoidCallback onHoldStart;

  /// Travel since the last call, in logical pixels.
  final ValueChanged<Offset> onHoldMove;
  final VoidCallback onHoldEnd;

  /// New messages, wherever the person is.
  final int unread;

  /// Long enough to tell a hold from a quick tap, short enough not to wait for.
  static const Duration holdDelay = Duration(milliseconds: 180);

  static const double discSize = 70;

  @override
  State<GuardianFloatingButton> createState() => _GuardianFloatingButtonState();
}

class _GuardianFloatingButtonState extends State<GuardianFloatingButton> {
  bool _pressed = false;
  Offset _last = Offset.zero;

  static const double _glyphSize = 34;

  void _press(bool pressed) {
    if (pressed != _pressed) setState(() => _pressed = pressed);
  }

  void _onHoldStart() {
    _last = Offset.zero;
    _press(false);
    HapticFeedback.mediumImpact();
    widget.onHoldStart();
  }

  @override
  Widget build(BuildContext context) {
    return RawGestureDetector(
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
          TapGestureRecognizer.new,
          (TapGestureRecognizer r) => r
            ..onTapDown = ((_) => _press(true))
            ..onTapUp = ((_) => _press(false))
            ..onTapCancel = (() => _press(false))
            ..onTap = widget.onTap,
        ),
        LongPressGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<LongPressGestureRecognizer>(
          () => LongPressGestureRecognizer(duration: GuardianFloatingButton.holdDelay),
          (LongPressGestureRecognizer r) => r
            ..onLongPressStart = ((_) => _onHoldStart())
            ..onLongPressMoveUpdate = (LongPressMoveUpdateDetails d) {
              widget.onHoldMove(d.localOffsetFromOrigin - _last);
              _last = d.localOffsetFromOrigin;
            }
            ..onLongPressEnd = ((_) => widget.onHoldEnd()),
        ),
        // A thumb that sets off before the hold is up still turns the wheel.
        PanGestureRecognizer: GestureRecognizerFactoryWithHandlers<PanGestureRecognizer>(
          PanGestureRecognizer.new,
          (PanGestureRecognizer r) => r
            ..dragStartBehavior = DragStartBehavior.down
            ..onStart = ((_) => _onHoldStart())
            ..onUpdate = ((DragUpdateDetails d) => widget.onHoldMove(d.delta))
            ..onEnd = ((_) => widget.onHoldEnd()),
        ),
      },
      child: AnimatedScale(
        scale: _pressed ? 0.93 : 1,
        duration: AppMotion.of(context, AppMotion.micro),
        curve: AppMotion.enter,
        child: SizedBox.square(
          dimension: DashboardLayout.floatingButtonSize,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              Container(
                width: GuardianFloatingButton.discSize,
                height: GuardianFloatingButton.discSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.surfaceContainerHigh,
                  border: Border.all(
                    color: AppColors.primary.withValues(alpha: 0.32),
                    width: 1.6,
                  ),
                  boxShadow: AppShadows.elevated,
                ),
                child: _BlurMorph(
                  child: GuardianIcon(
                    key: ValueKey<String>(widget.outlineAsset),
                    outlineAsset: widget.outlineAsset,
                    filledAsset: widget.filledAsset,
                    isSelected: true,
                    color: AppColors.textPrimary,
                    size: _glyphSize,
                    showGlow: false,
                  ),
                ),
              ),
              if (widget.unread > 0)
                Positioned(top: 8, right: 8, child: UnreadBadge(count: widget.unread)),
            ],
          ),
        ),
      ),
    );
  }
}

/// How many messages are new, on the docked button and on the wheel. Say the
/// number in the semantics of whatever it sits on.
class UnreadBadge extends StatelessWidget {
  const UnreadBadge({super.key, required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
        constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
        padding: const EdgeInsets.symmetric(horizontal: 5),
        decoration: const BoxDecoration(
          color: AppColors.primary,
          borderRadius: AppBorderRadius.pill,
        ),
        child: Center(
          widthFactor: 1,
          heightFactor: 1,
          child: Text(
            count > 9 ? '9+' : '$count',
            textScaler: TextScaler.noScaling,
            style: context.textTheme.titleSmall?.copyWith(
              color: AppColors.onPrimary,
              fontSize: 14,
              height: 1.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      );
}

/// Swaps glyphs through a short blur, so one appears to turn into the other.
class _BlurMorph extends StatelessWidget {
  const _BlurMorph({required this.child});

  final Widget child;

  static const double _maxBlur = 5;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.standard),
      transitionBuilder: (Widget child, Animation<double> animation) => AnimatedBuilder(
        animation: animation,
        child: child,
        builder: (BuildContext context, Widget? child) {
          final double away = 1 - animation.value;
          return Opacity(
            opacity: animation.value,
            child: ImageFiltered(
              enabled: away > 0,
              imageFilter: ImageFilter.blur(
                sigmaX: _maxBlur * away,
                sigmaY: _maxBlur * away,
                tileMode: TileMode.decal,
              ),
              child: child,
            ),
          );
        },
      ),
      child: child,
    );
  }
}
