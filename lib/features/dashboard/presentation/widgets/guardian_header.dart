import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/theme.dart';
import '../../../auth/providers/auth_providers.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GuardianHeader — one quiet greeting at the top of either home. The people
// below it lead the page, so it never competes with them: one line, however
// large the text is.
// ─────────────────────────────────────────────────────────────────────────────
class GuardianHeader extends ConsumerWidget {
  const GuardianHeader({super.key, this.trailing});

  /// Optional action aligned to the end, such as AddFamilyButton.icon.
  final Widget? trailing;

  static String greeting(int hour) {
    if (hour < 5) return 'Hello';
    if (hour < 12) return 'Good morning';
    if (hour < 17) return 'Good afternoon';
    return 'Good evening';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final String? name = ref.watch(currentUserDisplayNameProvider);
    final String hello = greeting(DateTime.now().hour);

    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 48),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Semantics(
              header: true,
              child: MediaQuery.withClampedTextScaling(
                maxScaleFactor: 1.3,
                child: _OneLine(
                  <String>[if (name != null) ...<String>['$hello, $name', 'Hello, $name'], hello, 'Hello'],
                  style: context.textTheme.titleMedium!.copyWith(color: AppColors.textSecondary),
                ),
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

/// The first of [choices] that fits on one line, longest first.
class _OneLine extends StatelessWidget {
  const _OneLine(this.choices, {required this.style});

  final List<String> choices;
  final TextStyle style;

  @override
  Widget build(BuildContext context) {
    final TextScaler scaler = MediaQuery.textScalerOf(context);
    final TextDirection direction = Directionality.of(context);
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints space) {
        bool fits(String text) {
          final TextPainter painter = TextPainter(
            text: TextSpan(text: text, style: DefaultTextStyle.of(context).style.merge(style)),
            textScaler: scaler,
            textDirection: direction,
            maxLines: 1,
          )..layout();
          final double width = painter.width;
          painter.dispose();
          return width <= space.maxWidth;
        }

        return Text(
          choices.firstWhere(fits, orElse: () => choices.last),
          style: style,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        );
      },
    );
  }
}
