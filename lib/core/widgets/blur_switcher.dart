import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Swaps an icon or a short label through a blur, so the change reads as one
/// thing turning into another instead of a cut.
///
/// [stateKey] identifies what is shown; changing it starts the morph. A
/// rebuild with the same key updates the child in place. Instant under reduced
/// motion. Meant for small content: for whole sections use `StateCrossFade`.
class BlurSwitcher extends StatelessWidget {
  const BlurSwitcher({
    super.key,
    required this.stateKey,
    required this.child,
    this.alignment = Alignment.center,
  });

  final Object stateKey;
  final Widget child;

  /// How the old and new content line up when their sizes differ.
  final AlignmentGeometry alignment;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.standard),
      reverseDuration: AppMotion.of(context, AppMotion.standardExit),
      transitionBuilder: (Widget child, Animation<double> animation) =>
          BlurFade(animation: animation, child: child),
      layoutBuilder: (Widget? current, List<Widget> previous) {
        return Stack(
          alignment: alignment,
          children: <Widget>[
            // Outgoing content is already history to a screen reader.
            for (final Widget child in <Widget>[...previous, ?current])
              ExcludeSemantics(
                key: ValueKey<Key?>(child.key),
                excluding: child != current,
                child: child,
              ),
          ],
        );
      },
      child: KeyedSubtree(key: ValueKey<Object>(stateKey), child: child),
    );
  }
}

/// Sharp and opaque at 1; blurred, slightly smaller and invisible at 0.
class BlurFade extends StatelessWidget {
  const BlurFade({super.key, required this.animation, required this.child});

  final Animation<double> animation;
  final Widget child;

  static const double _maxSigma = 6;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (BuildContext context, Widget? child) {
        final double t = AppMotion.change.transform(
          animation.value.clamp(0.0, 1.0),
        );
        final double sigma = _maxSigma * (1 - t);
        return Opacity(
          opacity: t,
          // Who hears what is decided by the caller, not by the fade.
          alwaysIncludeSemantics: true,
          child: Transform.scale(
            scale: 0.9 + 0.1 * t,
            child: ImageFiltered(
              enabled: t > 0 && t < 1,
              imageFilter: ImageFilter.blur(
                sigmaX: sigma,
                sigmaY: sigma,
                tileMode: TileMode.decal,
              ),
              child: child,
            ),
          ),
        );
      },
    );
  }
}
