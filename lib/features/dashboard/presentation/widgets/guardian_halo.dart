import 'dart:async';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/theme.dart';

import '../../../../core/constants/guardian_icons.dart';
import '../../../../core/widgets/guardian_icon.dart';

// ─────────────────────────────────────────────────────────────────────────────
// GuardianHalo — Premium Guardian Sprint 2 Interaction.
// "This is NOT a radial menu... Build a completely new widget."
// Features: Floating bottom disk, horizontally sliding icons, preview circle
// at the top. The centered icon rises into the preview circle.
//
// Touch: driven by the docked button's long-press drag ([dragStream]).
// Keyboard ([keyboardControlled]): Left/Right step one destination, Enter or
// Space selects, Escape or Tab closes. Both paths share the same preview,
// snap and commit code, so they reach the same destinations.
//
// The Rise: when the Halo opens, the current destination's glyph rises from
// the docked button into the preview circle (AppMotion.rise / riseCurve),
// once per opening. It never replays on rebuilds and is instant under
// reduced motion.
//
// Screen readers hear only the current choice (a live region); the dock,
// rings and icons are decorative, and the page behind is hidden while the
// Halo is open.
// ─────────────────────────────────────────────────────────────────────────────

enum HaloItem { home, location, messages, camera, alert, settings }

class HaloItemData {
  const HaloItemData({
    required this.item,
    required this.label,
    required this.outlineAsset,
    required this.filledAsset,
  });

  final HaloItem item;
  final String label;
  final String outlineAsset;
  final String filledAsset;

  static const List<HaloItemData> all = [
    HaloItemData(
      item: HaloItem.home,
      label: 'Home',
      outlineAsset: GuardianIcons.home,
      filledAsset: GuardianIcons.homeFilled,
    ),
    HaloItemData(
      item: HaloItem.location,
      label: 'Live Location',
      outlineAsset: GuardianIcons.location,
      filledAsset: GuardianIcons.locationFilled,
    ),
    HaloItemData(
      item: HaloItem.messages,
      label: 'Messages',
      outlineAsset: GuardianIcons.messages,
      filledAsset: GuardianIcons.messagesFilled,
    ),
    HaloItemData(
      item: HaloItem.camera,
      label: 'Camera',
      outlineAsset: GuardianIcons.camera,
      filledAsset: GuardianIcons.cameraFilled,
    ),
    HaloItemData(
      item: HaloItem.alert,
      label: 'Alert',
      outlineAsset: GuardianIcons.alert,
      filledAsset: GuardianIcons.alertFilled,
    ),
    HaloItemData(
      item: HaloItem.settings,
      label: 'Settings',
      outlineAsset: GuardianIcons.settings,
      filledAsset: GuardianIcons.settingsFilled,
    ),
  ];
}

class HaloDragEvent {
  final double deltaX;
  final bool isEnd;
  HaloDragEvent(this.deltaX, {this.isEnd = false});
}

class GuardianHalo extends StatefulWidget {
  const GuardianHalo({
    super.key,
    required this.initialItem,
    required this.dragStream,
    required this.onPreviewChanged,
    required this.onItemSelected,
    this.onDismissed,
    this.keyboardControlled = false,
  });

  final HaloItem initialItem;
  final Stream<HaloDragEvent> dragStream;
  final ValueChanged<HaloItem> onPreviewChanged;
  final ValueChanged<HaloItem> onItemSelected;
  final VoidCallback? onDismissed;

  /// Opened from the keyboard: takes focus and responds to arrow keys.
  final bool keyboardControlled;

  @override
  State<GuardianHalo> createState() => _GuardianHaloState();
}

class _GuardianHaloState extends State<GuardianHalo>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _snapController;
  late Animation<double> _snapAnimation;

  // The Rise: the opening glyph's lift from the docked button.
  late final AnimationController _riseController;
  late final Animation<double> _rise;
  late final int _riseIndex;
  bool _motionConfigured = false;

  /// Set once a selection or dismissal has started; further input is ignored.
  bool _closing = false;
  final FocusNode _focusNode = FocusNode(debugLabel: 'GuardianHalo');

  late StreamSubscription<HaloDragEvent> _dragSub;

  double _scrollOffset = 0.0;
  int _currentIndex = 0;

  // -- Physics constants --
  static const int _count = 6;
  static const double _itemWidth = 92.0;
  static const double _sensitivityFactor = 0.75; // Tuned: responsive yet heavy

  // Where the docked button's glyph sits, as the bottom of a 60px icon slot:
  // button bottom 32 + half its 92px box - half the slot. The Rise starts here.
  static const double _buttonGlyphBottom = 32.0 + 92.0 / 2 - 60.0 / 2;

  static const Duration _entranceDuration = Duration(milliseconds: 350);
  static const Duration _snapDuration = Duration(milliseconds: 300);
  static const Duration _labelDuration = Duration(milliseconds: 250);

  // -- Layout geometry --

  @override
  void initState() {
    super.initState();

    _currentIndex = HaloItemData.all.indexWhere(
      (d) => d.item == widget.initialItem,
    );
    if (_currentIndex < 0) _currentIndex = 0;
    _scrollOffset = _currentIndex * _itemWidth;
    _riseIndex = _currentIndex;

    // Entrance fade (blur + overlay); started in didChangeDependencies once
    // the reduced-motion setting is known.
    _entranceController = AnimationController(
      vsync: this,
      duration: _entranceDuration,
    );

    // Snap animation. One listener for the controller's whole life; each snap
    // only swaps the tween (adding a listener per snap would leave earlier
    // tweens fighting over the offset).
    _snapController = AnimationController(
      vsync: this,
      duration: _snapDuration, // snap exactly 300ms
    );
    _snapAnimation = Tween<double>(begin: 0, end: 0).animate(_snapController);
    _snapController.addListener(() {
      setState(() => _scrollOffset = _snapAnimation.value);
    });

    _riseController = AnimationController(
      vsync: this,
      duration: AppMotion.rise,
    );
    _rise = CurvedAnimation(
      parent: _riseController,
      curve: AppMotion.riseCurve,
    );

    // Listen to continuous drags from the floating button
    _dragSub = widget.dragStream.listen(_onDragEvent);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Once per opening, so a rebuild never replays the entrance or the Rise.
    if (_motionConfigured) return;
    _motionConfigured = true;

    // Take focus from the docked button it was opened from. (autofocus alone
    // is skipped when another node in the scope already has focus.)
    if (widget.keyboardControlled) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && !_closing) _focusNode.requestFocus();
      });
    }

    if (AppMotion.reduced(context)) {
      _entranceController
        ..duration = Duration.zero
        ..value = 1;
      _snapController.duration = Duration.zero;
      _riseController.value = 1;
    } else {
      _entranceController.forward();
      _riseController.forward();
    }
  }

  @override
  void dispose() {
    _dragSub.cancel();
    _entranceController.dispose();
    _snapController.dispose();
    _riseController.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  void _onDragEvent(HaloDragEvent event) {
    if (_closing) return;
    if (event.isEnd) {
      _closing = true;
      _snapToSelected();
    } else {
      _snapController.stop(); // interrupt animation if any
      setState(() {
        // Dragging left means negative delta, but moves virtual camera right, so we subtract
        _scrollOffset -= (event.deltaX * _sensitivityFactor);

        // No clamp: this is a continuous looping carousel with no endpoints. The
        // offset may run past either end; the index is wrapped back into range.
        final newIndex = _indexForOffset(_scrollOffset);

        if (newIndex != _currentIndex) {
          _currentIndex = newIndex;
          HapticFeedback.selectionClick();
          widget.onPreviewChanged(HaloItemData.all[_currentIndex].item);
        }
      });
    }
  }

  // Wrap any (possibly negative / out-of-range) offset to a valid item index.
  // Dart's int `%` is non-negative for a positive divisor, so this is safe for
  // negative rounds too (e.g. -1 % 6 == 5).
  int _indexForOffset(double offset) => (offset / _itemWidth).round() % _count;

  /// Animates the ring to [targetOffset] (instant under reduced motion).
  TickerFuture _animateOffsetTo(double targetOffset) {
    _snapAnimation = Tween<double>(begin: _scrollOffset, end: targetOffset)
        .animate(
          CurvedAnimation(parent: _snapController, curve: Curves.easeOutCubic),
        );
    _snapController.reset();
    return _snapController.forward();
  }

  void _snapToSelected() {
    // Snap to the nearest slot to the CURRENT position — not _currentIndex * width —
    // so a wrapped offset doesn't slide the whole ring back across every item.
    final targetOffset = (_scrollOffset / _itemWidth).round() * _itemWidth;
    _animateOffsetTo(targetOffset).then((_) => _commitSelection());
  }

  // ── Keyboard ───────────────────────────────────────────────────────────────

  /// One destination left (-1) or right (+1), with the same live preview as a
  /// drag. Wraps around like the drag ring.
  void _step(int direction) {
    final double target =
        ((_scrollOffset / _itemWidth).round() + direction) * _itemWidth;
    final int newIndex = _indexForOffset(target);
    _animateOffsetTo(target);
    if (newIndex != _currentIndex) {
      setState(() => _currentIndex = newIndex);
      widget.onPreviewChanged(HaloItemData.all[_currentIndex].item);
    }
  }

  void _select() {
    if (_closing) return;
    _closing = true;
    _snapToSelected();
  }

  void _dismiss() {
    if (_closing) return;
    _closing = true;
    _entranceController.reverse().then((_) {
      if (mounted) widget.onDismissed?.call();
    });
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_closing) return KeyEventResult.handled;

    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowRight) {
      _step(1);
    } else if (key == LogicalKeyboardKey.arrowLeft) {
      _step(-1);
    } else if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.space)) {
      _select();
    } else if (key == LogicalKeyboardKey.escape ||
        key == LogicalKeyboardKey.tab) {
      // Tab closes rather than wandering into the page behind (no trap: focus
      // returns to the docked button).
      _dismiss();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  void _commitSelection() {
    // Reveal animation
    HapticFeedback.mediumImpact();
    _entranceController.reverse().then((_) {
      if (mounted) {
        widget.onItemSelected(HaloItemData.all[_currentIndex].item);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);

    // X coordinates: 0 is center of screen.
    final centerX = size.width / 2;

    final String currentLabel = HaloItemData.all[_currentIndex].label;

    // Modal while open: the page behind is hidden from screen readers. (It
    // must wrap Focus, which forms its own semantics container.)
    return BlockSemantics(
      child: Focus(
        focusNode: _focusNode,
        autofocus: widget.keyboardControlled,
        canRequestFocus: widget.keyboardControlled,
        onKeyEvent: _onKeyEvent,
        onFocusChange: (bool focused) {
          // Focus moved elsewhere (e.g. a click outside): close cleanly.
          if (!focused && widget.keyboardControlled) _dismiss();
        },
        child: Semantics(
          container: true,
          explicitChildNodes: true,
          label: 'Choose a destination',
          hint: widget.keyboardControlled
              ? 'Left and right arrows to move, Enter to open, Escape to close'
              : null,
          child: FadeTransition(
            opacity: CurvedAnimation(
              parent: _entranceController,
              curve: Curves.easeOut,
            ),
            child: Stack(
              children: [
                // ── Background Blur ──
                Positioned.fill(
                  child: GestureDetector(
                    // Decorative for screen readers: Escape, Tab and the docked
                    // button's actions are the accessible ways out.
                    excludeFromSemantics: true,
                    onTap: () {
                      if (_closing) return;
                      HapticFeedback.lightImpact();
                      _dismiss();
                    },
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                      child: Container(
                        color: AppColors.scrim.withValues(alpha: 0.15),
                      ),
                    ),
                  ),
                ),

                // ── Semi-circular Sliding Dock (Bottom) ── (decorative; no semantics)
                Positioned(
                  bottom:
                      -650, // push mostly off screen (800 height, top at 150)
                  left: centerX - 400, // half of 800
                  child: Container(
                    width: 800,
                    height: 800,
                    // Solid near-black (not a translucent glass panel).
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.surface,
                    ),
                  ),
                ),

                // Dock outline (top edge): the standard hairline border.
                Positioned(
                  bottom: -650,
                  left: centerX - 400,
                  child: Container(
                    width: 800,
                    height: 800,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.borderDefault,
                        width: 1.2,
                      ),
                    ),
                  ),
                ),

                // ── Preview Circle (Top) ──
                // 96dp circle, visually above the text and dock
                Positioned(
                  bottom:
                      220, // Bottom edge of preview circle at 220 (Center is 268)
                  left: centerX - 48,
                  child: Container(
                    width: 96,
                    height: 96,
                    // Guardian light: the chosen destination sits in a thin
                    // blue ring on a solid surface, matching the docked
                    // button. No halo glow behind it.
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: AppColors.primary.withValues(alpha: 0.55),
                        width: 1.5,
                      ),
                      color: AppColors.surfaceContainerHigh,
                    ),
                  ),
                ),

                // ── Current Feature Name ──
                // Announced as a live region when it changes; the cross-fading
                // copies underneath are excluded so it is read once.
                Positioned(
                  bottom:
                      185, // sits perfectly between dock (150) and preview (220)
                  left: 0,
                  right: 0,
                  child: Center(
                    child: Semantics(
                      liveRegion: true,
                      label: currentLabel,
                      child: ExcludeSemantics(
                        child: AnimatedSwitcher(
                          duration: AppMotion.of(context, _labelDuration),
                          transitionBuilder: (child, anim) {
                            return FadeTransition(
                              opacity: anim,
                              child: ScaleTransition(
                                scale: Tween<double>(begin: 0.95, end: 1.0)
                                    .animate(
                                      CurvedAnimation(
                                        parent: anim,
                                        curve: Curves.easeOutCubic,
                                      ),
                                    ),
                                child: child,
                              ),
                            );
                          },
                          child: Text(
                            currentLabel,
                            key: ValueKey(_currentIndex),
                            style: context.textTheme.labelLarge?.copyWith(
                              color: AppColors.textPrimary,
                              fontSize: 15,
                              letterSpacing: 0.8,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

                // ── Sliding Curved Icons ── (decorative; the label names the choice)
                Positioned.fill(
                  child: ExcludeSemantics(
                    child: AnimatedBuilder(
                      animation: _rise,
                      builder: (BuildContext context, Widget? _) => Stack(
                        clipBehavior: Clip.none,
                        children: _buildIcons(centerX),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _buildIcons(double centerX) {
    return List.generate(_count, (i) {
      final data = HaloItemData.all[i];

      // Circular position mapping — place each item by its SHORTEST signed
      // distance around the ring from the carousel centre, so neighbours split
      // onto BOTH sides and the sequence wraps with no beginning or end.
      final double carouselPos = _scrollOffset / _itemWidth;
      double relativePos = (i - carouselPos) % _count; // [0, count)
      if (relativePos > _count / 2) {
        relativePos -=
            _count; // (-count/2, count/2]; opposite item ties to the right
      }
      final focus = 1.0 - relativePos.abs().clamp(0.0, 1.0);

      // X Mapping (negative dx = left, positive = right, 0 = centred/selected)
      final double dx = relativePos * _itemWidth;
      final double currentLeft = centerX + dx - 30; // icon width 60/2

      // Y Mapping — shallow symmetric parabola (replaces the deep R=360 circle).
      // Unselected icons rest high inside the dock and descend gently as the
      // horizontal distance from center grows. math.max floors the descent so
      // distant icons never cascade below the dock — they exit sideways instead.
      const double apexBottom =
          128.0; // resting bottom of a centered, unselected icon
      const double curveDepth = 0.0020; // shallowness (smaller = flatter)
      const double dockFloor = 34.0; // lowest bottom any icon may reach
      final double bottomBase = math.max(
        dockFloor,
        apexBottom - curveDepth * dx * dx,
      );

      // Focused element elevates straight into Preview Center (268 - 30(half-height) = 238)
      double currentBottom = bottomBase + focus * (238.0 - bottomBase);

      // The Rise: the glyph the Halo opened on starts in the docked
      // button and rises to its place once, over AppMotion.rise.
      if (i == _riseIndex && _rise.value < 1) {
        currentBottom = lerpDouble(
          _buttonGlyphBottom,
          currentBottom,
          _rise.value,
        )!;
      }

      // Icon bounds state scaling. edgeFade drives the far/opposite item to 0
      // as it nears ±count/2, so the off-centre wrap-around swap is never
      // visible (matters on wide screens where that slot isn't already
      // off-screen). Items within 2 slots keep a clearly visible floor so
      // the neighbouring icons read as thin outlines on the dock.
      final double edgeFade = (1.0 - (relativePos.abs() - 2.0)).clamp(0.0, 1.0);
      final double opacity = (0.75 + focus * 0.25) * edgeFade;

      return Positioned(
        bottom: currentBottom,
        left: currentLeft,
        child: Opacity(
          opacity: opacity,
          child: Container(
            width: 60,
            height: 60,
            alignment: Alignment.center,
            // Selection reads from position, the filled glyph, scale, the
            // blue preview ring and the label, not from a glow. Unselected
            // glyphs are quieter (secondary text colour).
            child: GuardianIcon(
              outlineAsset: data.outlineAsset,
              filledAsset: data.filledAsset,
              isSelected: focus > 0.85,
              color: Color.lerp(
                AppColors.textSecondary,
                AppColors.textPrimary,
                focus,
              )!,
              size: 28.0,
              selectedScale:
                  1.25, // Let GuardianIcon handle the scale transition locally
              showGlow: false,
            ),
          ),
        ),
      );
    });
  }
}
