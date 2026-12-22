import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../services/code_scanner.dart';

// ─────────────────────────────────────────────────────────────────────────────
// The one way to connect with someone, for both homes: show a code (I'll look
// out for them) or scan one (they'll look out for me). Someone who already
// has a guardian joins another the same way.
// ─────────────────────────────────────────────────────────────────────────────
class AddFamilyButton extends StatelessWidget {
  const AddFamilyButton({
    super.key,
    this.label = 'Add family',
    this.variant = GuardianButtonVariant.tonal,
    this.scanFirst = false,
  }) : _iconOnly = false;

  /// A 48dp icon button for a header; [label] is its tooltip.
  const AddFamilyButton.icon({super.key, this.label = 'Add family', this.scanFirst = false})
      : variant = GuardianButtonVariant.text,
        _iconOnly = true;

  final String label;
  final GuardianButtonVariant variant;

  /// Puts scanning first, for someone who is being protected.
  final bool scanFirst;

  final bool _iconOnly;

  @override
  Widget build(BuildContext context) {
    void open() => showAddFamilySheet(context, scanFirst: scanFirst);
    if (_iconOnly) {
      return IconButton(
        tooltip: label,
        style: IconButton.styleFrom(
          minimumSize: const Size(48, 48),
          visualDensity: VisualDensity.standard,
        ),
        onPressed: open,
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 24),
      );
    }
    // 48dp on every platform (desktop's compact density would shrink it).
    return Theme(
      data: Theme.of(context).copyWith(visualDensity: VisualDensity.standard),
      child: GuardianButton(
        label: label,
        icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
        variant: variant,
        expanded: true,
        onPressed: open,
      ),
    );
  }
}

/// Asks which way round, then opens that screen.
Future<void> showAddFamilySheet(BuildContext context, {bool scanFirst = false}) async {
  final String? route = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.surface,
    constraints: const BoxConstraints(maxWidth: 560),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppBorderRadius.radiusSheet)),
    ),
    sheetAnimationStyle: AppMotion.reduced(context)
        ? AnimationStyle.noAnimation
        : const AnimationStyle(
            duration: AppMotion.emphasized,
            reverseDuration: AppMotion.emphasizedExit,
          ),
    builder: (_) => _AddFamilySheet(scanFirst: scanFirst),
  );
  if (route != null && context.mounted) await context.pushNamed(route);
}

class _AddFamilySheet extends ConsumerWidget {
  const _AddFamilySheet({required this.scanFirst});

  final bool scanFirst;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final bool canScan = ref.watch(codeScannerProvider).isSupported;
    final List<Widget Function(bool main)> options = <Widget Function(bool)>[
      (bool main) => _Option(
            main: main,
            icon: Icons.qr_code_2_rounded,
            title: 'Show my code',
            detail: 'You\'ll look out for them.',
            onTap: () => Navigator.pop(context, 'family-invite'),
          ),
      (bool main) => _Option(
            main: main,
            icon: canScan ? Icons.qr_code_scanner_rounded : Icons.keyboard_rounded,
            title: canScan ? 'Scan a code' : 'Enter a code',
            detail: 'They\'ll look out for you.',
            onTap: () => Navigator.pop(context, canScan ? 'family-scan' : 'family-join'),
          ),
    ];
    final List<Widget Function(bool main)> ordered = scanFirst ? options.reversed.toList() : options;
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        AppSpacing.xl,
        AppSpacing.xl,
        AppSpacing.xl,
        // The sheet reaches behind the phone's own navigation buttons.
        AppSpacing.md + MediaQuery.viewPaddingOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Semantics(
            header: true,
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.4,
              child: Text('Add family', style: context.textTheme.headlineMedium),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          ordered.first(true),
          const SizedBox(height: AppSpacing.sm),
          ordered.last(false),
        ],
      ),
    );
  }
}

class _Option extends StatelessWidget {
  const _Option({
    required this.main,
    required this.icon,
    required this.title,
    required this.detail,
    required this.onTap,
  });

  final bool main;
  final IconData icon;
  final String title;
  final String detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    // With large text the words matter more than the picture.
    final bool largeText = MediaQuery.textScalerOf(context).scale(1) > 1.5;
    final Color text = main ? AppColors.onPrimary : AppColors.textPrimary;
    return FocusRing(
      borderRadius: AppBorderRadius.card,
      child: Material(
        color: main ? AppColors.primary : AppColors.surfaceContainerHigh,
        borderRadius: AppBorderRadius.card,
        clipBehavior: Clip.antiAlias,
        child: Semantics(
          button: true,
          child: InkWell(
            onTap: onTap,
            child: Padding(
              padding: EdgeInsets.all(largeText ? AppSpacing.md : AppSpacing.lg),
              child: Row(
                children: <Widget>[
                  if (!largeText) ...<Widget>[
                    ExcludeSemantics(child: Icon(icon, size: 36, color: text)),
                    const SizedBox(width: AppSpacing.lg),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        MediaQuery.withClampedTextScaling(
                          maxScaleFactor: 1.4,
                          child: Text(title, style: context.textTheme.titleLarge?.copyWith(color: text)),
                        ),
                        const SizedBox(height: AppSpacing.xxs),
                        Text(
                          detail,
                          style: context.textTheme.bodyLarge?.copyWith(
                            color: main ? text : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
