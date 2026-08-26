import 'dart:async';
import 'package:flutter/material.dart';

import '../../../features/dashboard/presentation/widgets/_settings_bottom_sheet.dart';
import 'pages/activity_page.dart';
import 'pages/home_page.dart';
import 'pages/location_page.dart';
import 'pages/profile_page.dart';
import 'pages/sos_page.dart';
import 'widgets/guardian_floating_button.dart';
import 'widgets/guardian_halo.dart';

// ─────────────────────────────────────────────────────────────────────────────
// DashboardScreen — Guardian Sprint 2.
// Hosts the pages, the docked Floating Guardian Button, and the Guardian Halo
// overlay. Streams drag gestures from the button to the Halo.
// ─────────────────────────────────────────────────────────────────────────────
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen>
    with TickerProviderStateMixin {
  int _pageIndex = 0; // Commited page
  int _activeDisplayIndex = 0; // Currently visible page (changes during hover)

  bool _haloOpen = false;

  late final StreamController<HaloDragEvent> _dragController;

  late final List<AnimationController> _fadeControllers;
  late final List<Animation<double>> _fadeAnimations;

  static const List<Widget> _pages = [
    HomePage(),
    LocationPage(),
    MessagesPage(),
    AlertPage(),
    CameraPage(),
  ];

  static const Map<HaloItem, int> _haloToPage = {
    HaloItem.home: 0,
    HaloItem.location: 1,
    HaloItem.messages: 2,
    HaloItem.alert: 3,
    HaloItem.settings: -1, // Sheet
    HaloItem.camera: 4,
  };

  @override
  void initState() {
    super.initState();
    _dragController = StreamController<HaloDragEvent>.broadcast();

    _fadeControllers = List.generate(
      _pages.length,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 280),
      ),
    );
    _fadeAnimations = _fadeControllers
        .map((c) => CurvedAnimation(parent: c, curve: Curves.easeOutCubic))
        .toList();
    _fadeControllers[_activeDisplayIndex].forward();
  }

  @override
  void dispose() {
    _dragController.close();
    for (final c in _fadeControllers) {
      c.dispose();
    }
    super.dispose();
  }

  void _crossfadeTo(int pageIndex, {bool instant = false}) {
    if (pageIndex == _activeDisplayIndex) return;
    _fadeControllers[_activeDisplayIndex].reverse(from: instant ? 0.0 : 0.6);
    setState(() => _activeDisplayIndex = pageIndex);
    _fadeControllers[_activeDisplayIndex].forward(from: instant ? 1.0 : 0.0);
  }

  HaloItem get _currentHaloItem {
    final entry = _haloToPage.entries.firstWhere(
      (e) => e.value == _pageIndex,
      orElse: () => const MapEntry(HaloItem.home, 0),
    );
    return entry.key;
  }

  // Icon/label data for the currently active destination. The docked button
  // previews this, so its icon always tracks _pageIndex (the source of truth).
  HaloItemData get _currentHaloData => HaloItemData.all.firstWhere(
        (d) => d.item == _currentHaloItem,
        orElse: () => HaloItemData.all.first,
      );

  // ── Halo Interaction Handlers ──────────────────────────────────────────────

  void _onHaloStart() {
    setState(() => _haloOpen = true);
  }

  void _onHaloMoveUpdate(double deltaX) {
    _dragController.add(HaloDragEvent(deltaX));
  }

  void _onHaloEnd() {
    _dragController.add(HaloDragEvent(0.0, isEnd: true));
  }

  void _onHaloPreviewChanged(HaloItem item) {
    final idx = _haloToPage[item];
    if (idx != null && idx != -1) {
      // Live background preview: update instantly underneath the blur
      _crossfadeTo(idx, instant: true);
    }
  }

  void _onHaloItemSelected(HaloItem item) {
    setState(() => _haloOpen = false);

    final idx = _haloToPage[item];
    if (idx != null && idx == -1) {
      // Revert background to actual committed page before opening sheet
      _crossfadeTo(_pageIndex);
      Future<void>.delayed(const Duration(milliseconds: 100), () {
        if (mounted) showSettingsSheet(context);
      });
    } else if (idx != null) {
      // Commit navigation
      _pageIndex = idx;
      _crossfadeTo(idx);
    }
  }

  void _onHaloDismissed() {
    setState(() => _haloOpen = false);
    // Revert back to committed page since selection was cancelled
    _crossfadeTo(_pageIndex, instant: true);
  }

  void _navigateHome() {
    if (_haloOpen) return;
    _pageIndex = 0;
    _crossfadeTo(0);
  }

  @override
  Widget build(BuildContext context) {
    final keyboardVisible = MediaQuery.viewInsetsOf(context).bottom > 50;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // ── Pages ──
          ...List.generate(_pages.length, (i) {
            final isActive = i == _activeDisplayIndex;
            return IgnorePointer(
              ignoring: !isActive,
              child: FadeTransition(
                opacity: _fadeAnimations[i],
                child: _pages[i],
              ),
            );
          }),

          // ── Guardian Halo Overlay ──
          if (_haloOpen && !keyboardVisible)
            Positioned.fill(
              // Keyed so inserting this Positioned.fill doesn't collide with the
              // button's Positioned slot below and force element re-creation.
              key: const ValueKey('guardian-halo-overlay'),
              child: GuardianHalo(
                initialItem: _currentHaloItem,
                dragStream: _dragController.stream,
                onPreviewChanged: _onHaloPreviewChanged,
                onItemSelected: _onHaloItemSelected,
                onDismissed: _onHaloDismissed,
              ),
            ),

          // ── Docked Guardian Button ──
          if (!keyboardVisible)
            Positioned(
              // Stable key: without it, inserting the Halo's Positioned.fill above
              // shifts this button into a new slot, recreating its State and killing
              // the in-flight long-press recognizer that drives the drag stream.
              key: const ValueKey('guardian-fab'),
              bottom: 32,
              left: 0,
              right: 0,
              child: Center(
                child: AnimatedOpacity(
                  // Hide button visual when Halo is open, but keep its
                  // gesture target alive to continue driving the stream!
                  opacity: _haloOpen ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 250),
                  child: GuardianFloatingButton(
                    // Icon tracks the active destination (source of truth: _pageIndex)
                    // instead of a fixed Home shield.
                    outlineAsset: _currentHaloData.outlineAsset,
                    filledAsset: _currentHaloData.filledAsset,
                    onTap: _navigateHome,
                    onLongPressStart: _onHaloStart,
                    onLongPressMoveUpdate: _onHaloMoveUpdate,
                    onLongPressEnd: _onHaloEnd,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
