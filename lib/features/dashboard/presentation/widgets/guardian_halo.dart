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
        filledAsset: GuardianIcons.homeFilled),
    HaloItemData(
        item: HaloItem.location,
        label: 'Live Location',
        outlineAsset: GuardianIcons.location,
        filledAsset: GuardianIcons.locationFilled),
    HaloItemData(
        item: HaloItem.messages,
        label: 'Messages',
        outlineAsset: GuardianIcons.messages,
        filledAsset: GuardianIcons.messagesFilled),
    HaloItemData(
        item: HaloItem.camera,
        label: 'Camera',
        outlineAsset: GuardianIcons.camera,
        filledAsset: GuardianIcons.cameraFilled),
    HaloItemData(
        item: HaloItem.alert,
        label: 'Alert',
        outlineAsset: GuardianIcons.alert,
        filledAsset: GuardianIcons.alertFilled),
    HaloItemData(
        item: HaloItem.settings,
        label: 'Settings',
        outlineAsset: GuardianIcons.settings,
        filledAsset: GuardianIcons.settingsFilled),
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
  });

  final HaloItem initialItem;
  final Stream<HaloDragEvent> dragStream;
  final ValueChanged<HaloItem> onPreviewChanged;
  final ValueChanged<HaloItem> onItemSelected;
  final VoidCallback? onDismissed;

  @override
  State<GuardianHalo> createState() => _GuardianHaloState();
}

class _GuardianHaloState extends State<GuardianHalo>
    with TickerProviderStateMixin {
  late final AnimationController _entranceController;
  late final AnimationController _snapController;
  late Animation<double> _snapAnimation;

  late StreamSubscription<HaloDragEvent> _dragSub;

  double _scrollOffset = 0.0;
  int _currentIndex = 0;

  // -- Physics constants --
  static const int _count = 6;
  static const double _itemWidth = 92.0;
  static const double _sensitivityFactor = 0.75; // Tuned: responsive yet heavy

  // -- Layout geometry --

  @override
  void initState() {
    super.initState();

    _currentIndex =
        HaloItemData.all.indexWhere((d) => d.item == widget.initialItem);
    if (_currentIndex < 0) _currentIndex = 0;
    _scrollOffset = _currentIndex * _itemWidth;

    // Entrance fade (blur + overlay)
    _entranceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    _entranceController.forward();

    // Snap animation
    _snapController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300), // snap exactly 300ms
    );
    _snapAnimation = Tween<double>(begin: 0, end: 0).animate(_snapController);

    // Listen to continuous drags from the floating button
    _dragSub = widget.dragStream.listen(_onDragEvent);
  }

  @override
  void dispose() {
    _dragSub.cancel();
    _entranceController.dispose();
    _snapController.dispose();
    super.dispose();
  }

  void _onDragEvent(HaloDragEvent event) {
    if (event.isEnd) {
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

  void _snapToSelected() {
    // Snap to the nearest slot to the CURRENT position — not _currentIndex * width —
    // so a wrapped offset doesn't slide the whole ring back across every item.
    final targetOffset = (_scrollOffset / _itemWidth).round() * _itemWidth;

    _snapAnimation = Tween<double>(begin: _scrollOffset, end: targetOffset)
        .animate(CurvedAnimation(
      parent: _snapController,
      curve: Curves.easeOutCubic,
    ));

    _snapController
      ..reset()
      ..forward().then((_) => _commitSelection());

    _snapAnimation.addListener(() {
      setState(() => _scrollOffset = _snapAnimation.value);
    });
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

    return FadeTransition(
      opacity: CurvedAnimation(
        parent: _entranceController,
        curve: Curves.easeOut,
      ),
      child: Stack(
        children: [
          // ── Background Blur ──
          Positioned.fill(
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                _entranceController.reverse().then((_) {
                  if (mounted) widget.onDismissed?.call();
                });
              },
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                child: Container(
                  color: Colors.black.withValues(alpha: 0.15),
                ),
              ),
            ),
          ),

          // ── Semi-circular Sliding Dock (Bottom) ──
          Positioned(
            bottom: -650, // push mostly off screen (800 height, top at 150)
            left: centerX - 400, // half of 800
            child: Container(
              width: 800,
              height: 800,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.surface.withValues(alpha: 0.70),
              ),
            ),
          ),
          
          // Dock Glow Outline (top edge highlight)
          Positioned(
            bottom: -650,
            left: centerX - 400,
            child: Container(
              width: 800,
              height: 800,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.12),
                  width: 1.2,
                ),
              ),
            ),
          ),

          // ── Preview Circle (Top) ──
          // 96dp circle, visually above the text and dock
          Positioned(
            bottom: 220, // Bottom edge of preview circle at 220 (Center is 268)
            left: centerX - 48,
            child: Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.18),
                  width: 1.5,
                ),
                color: AppColors.surfaceContainerHigh.withValues(alpha: 0.40),
                boxShadow: [
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.08),
                    blurRadius: 26,
                    spreadRadius: 2,
                  ),
                ],
              ),
            ),
          ),

          // ── Current Feature Name ──
          Positioned(
            bottom: 185, // sits perfectly between dock (150) and preview (220)
            left: 0,
            right: 0,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 250),
                transitionBuilder: (child, anim) {
                  return FadeTransition(
                    opacity: anim,
                    child: ScaleTransition(
                      scale: Tween<double>(begin: 0.95, end: 1.0)
                          .animate(CurvedAnimation(
                        parent: anim,
                        curve: Curves.easeOutCubic,
                      )),
                      child: child,
                    ),
                  );
                },
                child: Text(
                  HaloItemData.all[_currentIndex].label,
                  key: ValueKey(_currentIndex),
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ),
          ),

          // ── Sliding Curved Icons ──
          ...List.generate(_count, (i) {
            final data = HaloItemData.all[i];

            // Circular position mapping — place each item by its SHORTEST signed
            // distance around the ring from the carousel centre, so neighbours split
            // onto BOTH sides and the sequence wraps with no beginning or end.
            final double carouselPos = _scrollOffset / _itemWidth;
            double relativePos = (i - carouselPos) % _count; // [0, count)
            if (relativePos > _count / 2) {
              relativePos -= _count; // (-count/2, count/2]; opposite item ties to the right
            }
            final focus = 1.0 - relativePos.abs().clamp(0.0, 1.0);

            // X Mapping (negative dx = left, positive = right, 0 = centred/selected)
            final double dx = relativePos * _itemWidth;
            final double currentLeft = centerX + dx - 30; // icon width 60/2
            
            // Y Mapping — shallow symmetric parabola (replaces the deep R=360 circle).
            // Unselected icons rest high inside the dock and descend gently as the
            // horizontal distance from center grows. math.max floors the descent so
            // distant icons never cascade below the dock — they exit sideways instead.
            const double apexBottom = 128.0; // resting bottom of a centered, unselected icon
            const double curveDepth = 0.0020; // shallowness (smaller = flatter)
            const double dockFloor = 34.0; // lowest bottom any icon may reach
            final double bottomBase =
                math.max(dockFloor, apexBottom - curveDepth * dx * dx);

            // Focused element elevates straight into Preview Center (268 - 30(half-height) = 238)
            final double currentBottom = bottomBase + focus * (238.0 - bottomBase);
            
            // Icon bounds state scaling. edgeFade drives the far/opposite item to 0
            // as it nears ±count/2, so the off-centre wrap-around swap is never
            // visible (matters on wide screens where that slot isn't already
            // off-screen). Items within 2 slots keep a clearly visible floor so
            // the neighbouring icons read as thin outlines on the dock.
            final double edgeFade =
                (1.0 - (relativePos.abs() - 2.0)).clamp(0.0, 1.0);
            final double opacity = (0.65 + focus * 0.35) * edgeFade;

            return Positioned(
              bottom: currentBottom,
              left: currentLeft,
              child: Opacity(
                opacity: opacity,
                child: Container(
                  width: 60,
                  height: 60,
                  alignment: Alignment.center,
                  child: GuardianIcon(
                    outlineAsset: data.outlineAsset,
                    filledAsset: data.filledAsset,
                    isSelected: focus > 0.85,
                    size: 28.0, 
                    selectedScale: 1.25, // Let GuardianIcon handle the scale transition locally
                    showGlow: focus > 0.85,
                  ),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
