import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GuardianIcon — Reusable, fully animated premium SVG icon.
// Outlined when inactive, filled when selected, animates scaling & premium glow.
// ─────────────────────────────────────────────────────────────────────────────
class GuardianIcon extends StatelessWidget {
  const GuardianIcon({
    super.key,
    required this.outlineAsset,
    required this.filledAsset,
    this.isSelected = false,
    this.color = Colors.white,
    this.size = 24.0,
    this.selectedScale = 1.2,
    this.showGlow = true,
  });

  final String outlineAsset;
  final String filledAsset;
  final bool isSelected;
  final Color color;
  final double size;
  final double selectedScale;
  final bool showGlow;

  @override
  Widget build(BuildContext context) {
    return AnimatedScale(
      scale: isSelected ? selectedScale : 1.0,
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        width: size,
        height: size,
        alignment: Alignment.center,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: (isSelected && showGlow)
              ? [
                  BoxShadow(
                    color: color.withValues(alpha: 0.25),
                    blurRadius: 18,
                    spreadRadius: 2,
                  ),
                ]
              : null,
        ),
        child: AnimatedSwitcher(
          duration: const Duration(milliseconds: 250),
          transitionBuilder: (child, anim) => FadeTransition(
            opacity: anim,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.75, end: 1.0).animate(
                CurvedAnimation(parent: anim, curve: Curves.easeOutCubic),
              ),
              child: child,
            ),
          ),
          child: SizedBox(
            key: ValueKey('$isSelected-$outlineAsset'),
            width: size,
            height: size,
            child: SvgPicture.asset(
              isSelected ? filledAsset : outlineAsset,
              fit: BoxFit.contain,
              colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
            ),
          ),
        ),
      ),
    );
  }
}
