import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/widgets/guardian_icon.dart';
import '../../../../core/theme/theme.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GuardianFloatingButton — Primary navigation control.
// 76dp disc with shield asset. Short tap → Home. 1-second long-press → Wheel.
// ─────────────────────────────────────────────────────────────────────────────
class GuardianFloatingButton extends StatefulWidget {
  const GuardianFloatingButton({
    super.key,
    required this.outlineAsset,
    required this.filledAsset,
    required this.onTap,
    required this.onLongPressStart,
    required this.onLongPressMoveUpdate,
    required this.onLongPressEnd,
  });

  final String outlineAsset;
  final String filledAsset;
  final VoidCallback onTap;
  final VoidCallback onLongPressStart;
  final ValueChanged<double> onLongPressMoveUpdate;
  final VoidCallback onLongPressEnd;

  @override
  State<GuardianFloatingButton> createState() => _GuardianFloatingButtonState();
}

class _GuardianFloatingButtonState extends State<GuardianFloatingButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pressController;
  late final Animation<double> _scaleAnim;
  bool _isLongPressing = false;

  static const double _buttonSize = 76.0;
  static const double _discSize = 70.0;
  static const double _shieldSize = 34.0;

  @override
  void initState() {
    super.initState();
    _pressController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 140),
      reverseDuration: const Duration(milliseconds: 260),
    );
    _scaleAnim = Tween<double>(begin: 1.0, end: 0.91).animate(
      CurvedAnimation(parent: _pressController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pressController.dispose();
    super.dispose();
  }

  void _onTapDown(TapDownDetails _) => _pressController.forward();
  void _onTapUp(TapUpDetails _) => _pressController.reverse();
  void _onTapCancel() => _pressController.reverse();

  void _onLongPressStart(LongPressStartDetails _) {
    setState(() => _isLongPressing = true);
    HapticFeedback.mediumImpact();
    // Reversing the press scale slightly so it grows back a bit during Halo mode
    _pressController.reverse();
    widget.onLongPressStart();
    _lastDragX = 0.0; // Reset tracking
  }

  double _lastDragX = 0.0;

  void _onLongPressMoveUpdate(LongPressMoveUpdateDetails details) {
    if (_isLongPressing) {
      final currentX = details.localOffsetFromOrigin.dx;
      final deltaX = currentX - _lastDragX;
      _lastDragX = currentX;
      widget.onLongPressMoveUpdate(deltaX);
    }
  }

  void _onLongPressEnd(LongPressEndDetails _) {
    if (_isLongPressing) {
      setState(() => _isLongPressing = false);
      widget.onLongPressEnd();
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;

    return GestureDetector(
      onTapDown: _onTapDown,
      onTapUp: _onTapUp,
      onTapCancel: _onTapCancel,
      onTap: widget.onTap,
      onLongPressStart: _onLongPressStart,
      onLongPressMoveUpdate: _onLongPressMoveUpdate,
      onLongPressEnd: _onLongPressEnd,
      child: ScaleTransition(
        scale: _scaleAnim,
        child: SizedBox(
          width: _buttonSize + 16,
          height: _buttonSize + 16,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Outer ambient glow ring
              AnimatedContainer(
                duration: const Duration(milliseconds: 300),
                curve: Curves.easeOut,
                width: _isLongPressing ? _buttonSize + 18 : _buttonSize + 8,
                height: _isLongPressing ? _buttonSize + 18 : _buttonSize + 8,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  boxShadow: [
                    BoxShadow(
                      color: colors.primary.withValues(
                        alpha: _isLongPressing ? 0.42 : 0.24,
                      ),
                      blurRadius: _isLongPressing ? 36 : 22,
                      spreadRadius: _isLongPressing ? 6 : 3,
                    ),
                    BoxShadow(
                      color: colors.primary.withValues(
                        alpha: _isLongPressing ? 0.15 : 0.08,
                      ),
                      blurRadius: 55,
                      spreadRadius: 10,
                    ),
                  ],
                ),
              ),

              // Glassmorphism disc
              ClipOval(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 300),
                    width: _discSize,
                    height: _discSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.surfaceContainerHigh.withValues(alpha: 0.95),
                          AppColors.surface.withValues(alpha: 0.82),
                        ],
                      ),
                      border: Border.all(
                        color: colors.primary.withValues(
                          alpha: _isLongPressing ? 0.55 : 0.32,
                        ),
                        width: 1.6,
                      ),
                    ),
                  ),
                ),
              ),

              // Active destination icon via SVG (previews the current page)
              GuardianIcon(
                outlineAsset: widget.outlineAsset,
                filledAsset: widget.filledAsset,
                isSelected: true,
                size: _shieldSize,
                showGlow: false,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
