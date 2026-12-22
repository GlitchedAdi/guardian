import 'package:flutter/material.dart';

import '../theme/theme.dart';

/// Sentence-case section title. Replaces small uppercase tracked labels.
class SectionHeader extends StatelessWidget {
  const SectionHeader({super.key, required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      header: true,
      child: Text(title, style: context.textTheme.titleMedium),
    );
  }
}
