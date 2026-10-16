import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Cross-fades between loading / empty / error / content states.
///
/// [stateKey] identifies the state; changing it triggers the fade.
/// Instant under reduced motion.
class StateCrossFade extends StatelessWidget {
  const StateCrossFade({
    super.key,
    required this.stateKey,
    required this.child,
  });

  final Object stateKey;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: AppMotion.of(context, AppMotion.standard),
      reverseDuration: AppMotion.of(context, AppMotion.standardExit),
      switchInCurve: AppMotion.enter,
      switchOutCurve: AppMotion.exit,
      layoutBuilder: (Widget? current, List<Widget> previous) {
        return Stack(
          fit: StackFit.passthrough,
          alignment: Alignment.topLeft,
          children: <Widget>[...previous, ?current],
        );
      },
      child: KeyedSubtree(key: ValueKey<Object>(stateKey), child: child),
    );
  }
}
