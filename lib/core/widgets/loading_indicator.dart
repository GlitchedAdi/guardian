import 'package:flutter/material.dart';

import '../theme/theme.dart';

class LoadingIndicator extends StatelessWidget {
  const LoadingIndicator({
    super.key,
    this.label,
    this.centered = true,
    this.size = 28,
  });

  final String? label;
  final bool centered;
  final double size;

  @override
  Widget build(BuildContext context) {
    final Widget content = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SizedBox(
          width: size,
          height: size,
          child: const CircularProgressIndicator(),
        ),
        if (label != null) ...<Widget>[
          AppSpacing.sm.vSpace,
          Text(label!, style: context.textTheme.bodyMedium),
        ],
      ],
    );

    if (centered) {
      return Center(child: content);
    }

    return content;
  }
}
