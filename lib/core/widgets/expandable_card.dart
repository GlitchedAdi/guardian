import 'package:flutter/material.dart';

import '../theme/theme.dart';
import 'focus_ring.dart';

/// A card that grows in place to show more about the same thing.
///
/// The [header] never moves. [body] is uncovered below it as the card grows
/// and is only built while open, so it may hold something heavy like a map.
/// [footer] is always visible under both, for the card's own action.
///
/// The whole header is the control: tap, Enter or Space calls [onToggle] with
/// the wanted state, and the parent rebuilds with the new [expanded]. Don't put
/// buttons in the header; use [body] or [footer]. A null [onToggle] makes a
/// plain card with no chevron.
class ExpandableCard extends StatefulWidget {
  const ExpandableCard({
    super.key,
    required this.header,
    required this.body,
    required this.expanded,
    required this.onToggle,
    this.footer,
    this.semanticLabel,
    this.padding = const EdgeInsets.all(AppSpacing.lg),
    this.bodyPadding = const EdgeInsets.fromLTRB(
      AppSpacing.lg,
      0,
      AppSpacing.lg,
      AppSpacing.lg,
    ),
    this.color = AppColors.surfaceContainer,
    this.chevronAlignment = CrossAxisAlignment.center,
  });

  final Widget header;
  final Widget body;
  final bool expanded;
  final ValueChanged<bool>? onToggle;
  final Widget? footer;

  /// Replaces the header's own text for screen readers.
  final String? semanticLabel;

  /// Around the header.
  final EdgeInsets padding;

  /// Around the body and the footer. Zero makes a map run edge to edge.
  final EdgeInsets bodyPadding;
  final Color color;

  /// Where the arrow sits beside a tall [header]: start or end puts it level
  /// with the header's first or last line, so it belongs to the name.
  final CrossAxisAlignment chevronAlignment;

  @override
  State<ExpandableCard> createState() => _ExpandableCardState();
}

class _ExpandableCardState extends State<ExpandableCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    value: widget.expanded ? 1 : 0,
    duration: AppMotion.emphasized,
    reverseDuration: AppMotion.emphasizedExit,
  );
  late final CurvedAnimation _growth = CurvedAnimation(
    parent: _controller,
    curve: AppMotion.enter,
    reverseCurve: AppMotion.enter.flipped,
  );

  final GlobalKey _bodyKey = GlobalKey();

  /// The page moves up with the card, which would otherwise open out of sight.
  bool _following = false;

  bool _pressed = false;
  bool _hovered = false;

  @override
  void initState() {
    super.initState();
    _controller.addListener(_follow);
  }

  @override
  void didUpdateWidget(ExpandableCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.expanded == oldWidget.expanded) return;
    _following = widget.expanded;
    if (AppMotion.reduced(context)) {
      _controller.value = widget.expanded ? 1 : 0;
      _follow();
    } else if (widget.expanded) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  /// Keeps the growing card in view, a step for every step it grows, so both
  /// are over together. A card that won't fit keeps its header where the
  /// person tapped it, and someone who starts scrolling is left alone.
  void _follow() {
    if (!_following) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_following) return;
      final ScrollPosition? page = Scrollable.maybeOf(context)?.position;
      final RenderBox? card = context.findRenderObject() as RenderBox?;
      final RenderBox? body = _bodyKey.currentContext?.findRenderObject() as RenderBox?;
      if (page == null || card == null || body == null || !card.hasSize || !body.hasSize) return;
      final double whole = card.size.height + body.size.height * (1 - _growth.value);
      if (whole > page.viewportDimension || page.isScrollingNotifier.value) {
        _following = false;
        return;
      }
      card.showOnScreen();
      if (_controller.isCompleted) _following = false;
    });
    WidgetsBinding.instance.scheduleFrame();
  }

  @override
  void dispose() {
    _growth.dispose();
    _controller.dispose();
    super.dispose();
  }

  Widget _buildHeader() {
    final ValueChanged<bool>? onToggle = widget.onToggle;
    if (onToggle == null) {
      return Padding(padding: widget.padding, child: widget.header);
    }

    void toggle() => onToggle(!widget.expanded);
    final Widget control = InkWell(
      onTap: toggle,
      borderRadius: AppBorderRadius.card,
      // The whole card lights up, not only its header: it is one thing.
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      onHighlightChanged: (bool value) => setState(() => _pressed = value),
      onHover: (bool value) => setState(() => _hovered = value),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: widget.padding,
          child: Row(
            crossAxisAlignment: widget.chevronAlignment,
            children: <Widget>[
              Expanded(child: widget.header),
              AppSpacing.sm.hSpace,
              SizedBox(
                // About one line of a name.
                height: widget.chevronAlignment == CrossAxisAlignment.center ? null : 40,
                child: RotationTransition(
                  turns: _growth.drive(Tween<double>(begin: 0, end: 0.5)),
                  child: const Icon(
                    Icons.expand_more_rounded,
                    size: 24,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    return FocusRing(
      borderRadius: AppBorderRadius.card,
      child: widget.semanticLabel == null
          ? MergeSemantics(
              child: Semantics(
                button: true,
                expanded: widget.expanded,
                child: control,
              ),
            )
          : Semantics(
              container: true,
              button: true,
              expanded: widget.expanded,
              label: widget.semanticLabel,
              onTap: toggle,
              excludeSemantics: true,
              child: control,
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final Widget? footer = widget.footer;

    return Material(
      color: Color.alphaBlend(
        AppColors.textPrimary.withValues(
          alpha: _pressed ? 0.08 : _hovered ? 0.04 : 0,
        ),
        widget.color,
      ),
      borderRadius: AppBorderRadius.card,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          _buildHeader(),
          AnimatedBuilder(
            animation: _growth,
            builder: (BuildContext context, _) {
              if (_controller.isDismissed) return const SizedBox.shrink();
              // The body stays put; the card's moving edge uncovers it.
              return ClipRRect(
                clipBehavior: Clip.antiAlias,
                borderRadius: footer == null
                    ? const BorderRadius.vertical(
                        bottom: Radius.circular(AppBorderRadius.radiusCard),
                      )
                    : BorderRadius.zero,
                child: Align(
                  alignment: Alignment.topCenter,
                  heightFactor: _growth.value,
                  child: IgnorePointer(
                    ignoring: !widget.expanded,
                    child: ExcludeFocus(
                      excluding: !widget.expanded,
                      child: ExcludeSemantics(
                        excluding: !widget.expanded,
                        child: Padding(
                          key: _bodyKey,
                          padding: widget.bodyPadding,
                          child: SizedBox(
                            width: double.infinity,
                            child: widget.body,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          if (footer != null)
            Padding(
              padding: widget.bodyPadding,
              child: footer,
            ),
        ],
      ),
    );
  }
}
