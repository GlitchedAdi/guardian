import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/focus_ring.dart';
import 'widgets/_settings_bottom_sheet.dart';
import 'widgets/dashboard_page_frame.dart';
import 'widgets/guardian_floating_button.dart';
import 'widgets/guardian_halo.dart';
import 'widgets/page_active.dart';

/// A home made of full-screen pages, the docked Guardian button, and the wheel
/// it opens. Guardians and protected people use the same shell with their own
/// [pages].
///
/// Every destination is reachable four ways, all through [HaloShellState.goTo]:
/// * tap the button, then tap an icon (or drag the wheel and let go)
/// * hold the button, drag, and let go, in one motion
/// * keyboard: Tab to the button, Enter or Space, arrows, Enter
/// * screen readers: one named action per destination on the button
class HaloShell extends StatefulWidget {
  const HaloShell({
    super.key,
    required this.pages,
    this.initialItem = HaloItem.home,
    this.onOpenSettings = showSettingsSheet,
    this.unread = 0,
  });

  /// The page for each destination. Must include [HaloItem.home]; a
  /// destination without a page is left off the wheel. [HaloItem.settings] is
  /// always on the wheel and opens [onOpenSettings], so it takes no page.
  ///
  /// Pages stay mounted while hidden. Use [PageActive.of] for work that should
  /// happen only when the page is really being looked at.
  final Map<HaloItem, Widget> pages;

  /// The page shown first.
  final HaloItem initialItem;

  final void Function(BuildContext context) onOpenSettings;

  /// New messages, shown on the docked button and on the wheel, so they are
  /// noticed from every page.
  final int unread;

  /// The shell around [context]. For callbacks, not for reading in build: it
  /// doesn't rebuild the caller.
  static HaloShellState of(BuildContext context) {
    final HaloShellState? shell = maybeOf(context);
    assert(shell != null, 'No HaloShell above this context');
    return shell!;
  }

  /// Null when a page is shown outside a shell, such as on its own route.
  static HaloShellState? maybeOf(BuildContext context) =>
      context.findAncestorStateOfType<HaloShellState>();

  @override
  State<HaloShell> createState() => HaloShellState();
}

class HaloShellState extends State<HaloShell> {
  /// The page the person chose.
  late HaloItem _current;

  /// The page on screen. Differs from [_current] only while the wheel is
  /// turned, when the page behind previews the choice.
  late HaloItem _shown;

  /// The wheel is taking input.
  bool _open = false;

  /// The wheel is on screen: open, or on its way out.
  bool _mounted = false;

  bool _fromKeyboard = false;
  bool _instant = false;

  /// A new wheel per opening, even if the last one is still closing.
  int _opening = 0;

  /// The drag that opened the wheel; null when it was opened by a tap or key.
  HaloHold? _hold;

  final FocusNode _buttonFocus = FocusNode(debugLabel: 'Guardian navigation');

  static const Duration _pageFade = Duration(milliseconds: 140);

  /// The destination the person is on.
  HaloItem get current => _current;

  @override
  void initState() {
    super.initState();
    assert(widget.pages.containsKey(HaloItem.home), 'HaloShell needs a home page');
    assert(!widget.pages.containsKey(HaloItem.settings), 'Settings is a sheet, not a page');
    _current = widget.pages.containsKey(widget.initialItem) ? widget.initialItem : HaloItem.home;
    _shown = _current;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The on-screen keyboard takes the button and the wheel away. Close the
    // wheel for good, or it would come back when the keyboard goes.
    if (_keyboardVisible && _mounted) {
      _mounted = false;
      _open = false;
      _shown = _current;
    }
  }

  bool get _keyboardVisible => MediaQuery.viewInsetsOf(context).bottom > 50;

  @override
  void dispose() {
    _buttonFocus.dispose();
    _hold?.dispose();
    super.dispose();
  }

  List<HaloItemData> get _items => <HaloItemData>[
        for (final HaloItemData d in HaloItemData.all)
          if (d.item == HaloItem.settings || widget.pages.containsKey(d.item)) d,
      ];

  /// Switches to [item], closing the wheel if it is open. [HaloItem.settings]
  /// opens the sheet and leaves the page as it is.
  void goTo(HaloItem item) {
    final bool isPage = widget.pages.containsKey(item);
    assert(isPage || item == HaloItem.settings, 'No page for $item');
    _restoreButtonFocus();
    setState(() {
      _open = false;
      _instant = false;
      if (isPage) _current = item;
      _shown = _current;
    });
    if (item == HaloItem.settings) widget.onOpenSettings(context);
  }

  // ── The wheel ──────────────────────────────────────────────────────────────

  void _openWheel({HaloHold? hold, bool fromKeyboard = false}) {
    if (_open) return;
    final HaloHold? last = _hold;
    if (last != null) {
      // The wheel that listened to it may still be on its way out.
      WidgetsBinding.instance.addPostFrameCallback((_) => last.dispose());
    }
    setState(() {
      _open = true;
      _mounted = true;
      _opening++;
      _hold = hold;
      _fromKeyboard = fromKeyboard;
    });
  }

  void _preview(HaloItem item) {
    if (!widget.pages.containsKey(item)) return;
    setState(() {
      _instant = true;
      _shown = item;
    });
  }

  void _onDismissed() {
    _restoreButtonFocus();
    setState(() {
      _open = false;
      _instant = true;
      _shown = _current;
    });
  }

  /// Keyboard focus goes back to the button the wheel was opened from. Done
  /// before a sheet opens, so the sheet can then take it.
  void _restoreButtonFocus() {
    if (!_open || !_fromKeyboard) return;
    _buttonFocus.requestFocus();
  }

  /// One screen-reader action per destination, in wheel order.
  Map<CustomSemanticsAction, VoidCallback> get _destinationActions => {
        for (final HaloItemData d in _items)
          CustomSemanticsAction(label: d.actionLabel): () {
            if (!_open) goTo(d.item);
          },
      };

  @override
  Widget build(BuildContext context) {
    final bool keyboardVisible = _keyboardVisible;
    final HaloItemData current =
        HaloItemData.all.firstWhere((HaloItemData d) => d.item == _current);
    final int opening = _opening;

    // Kept clear of a three-button navigation bar; gesture bars fit already.
    final double buttonBottom = math.max(
      DashboardLayout.floatingButtonBottom,
      MediaQuery.viewPaddingOf(context).bottom,
    );

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          for (final MapEntry<HaloItem, Widget> page in widget.pages.entries)
            Positioned.fill(
              key: ValueKey<HaloItem>(page.key),
              child: _buildPage(page.key, page.value),
            ),

          if (_mounted && !keyboardVisible)
            Positioned.fill(
              key: ValueKey<String>('guardian-halo-$opening'),
              child: GuardianHalo(
                items: _items,
                initialItem: _current,
                buttonBottom: buttonBottom,
                hold: _hold,
                unread: widget.unread,
                keyboardControlled: _fromKeyboard,
                onPreviewChanged: _preview,
                onItemSelected: goTo,
                onDismissed: _onDismissed,
                onClosed: () {
                  if (mounted && !_open && opening == _opening) {
                    setState(() => _mounted = false);
                  }
                },
              ),
            ),

          if (!keyboardVisible)
            Positioned(
              // Keyed: the wheel's arrival must not rebuild the button's state,
              // which would drop the drag that is turning it.
              key: const ValueKey<String>('guardian-fab'),
              bottom: buttonBottom,
              left: 0,
              right: 0,
              child: Center(child: _buildButton(current)),
            ),
        ],
      ),
    );
  }

  Widget _buildPage(HaloItem item, Widget page) {
    final bool shown = item == _shown;
    return IgnorePointer(
      ignoring: !shown,
      // Hidden pages stay mounted; Tab must not reach them.
      child: ExcludeFocus(
        excluding: !shown,
        child: AnimatedOpacity(
          opacity: shown ? 1 : 0,
          duration: _instant ? Duration.zero : AppMotion.of(context, _pageFade),
          curve: AppMotion.enter,
          child: PageActive(
            // Chosen, not just previewed behind the wheel.
            active: shown && item == _current && !_open,
            child: page,
          ),
        ),
      ),
    );
  }

  Widget _buildButton(HaloItemData current) {
    // The wheel grows out of the button, so the button steps aside. It stays
    // mounted because a hold keeps driving the wheel through it, but new
    // touches go to the wheel underneath.
    return IgnorePointer(
      ignoring: _open,
      child: AnimatedOpacity(
        opacity: _open ? 0 : 1,
        duration: AppMotion.of(context, AppMotion.microExit),
        // One named button for screen readers. The gesture detector's own
        // unnamed actions and the glyph are excluded so nothing is read twice.
        child: Semantics(
          button: true,
          label: 'Guardian navigation',
          value: widget.unread == 0
              ? current.label
              : '${current.label}, ${HaloItemData.newMessages(widget.unread)}',
          onTapHint: 'choose where to go',
          onTap: _openWheel,
          customSemanticsActions: _destinationActions,
          child: ExcludeSemantics(
            child: FocusRing(
              borderRadius: BorderRadius.circular(DashboardLayout.floatingButtonSize / 2),
              child: FocusableActionDetector(
                focusNode: _buttonFocus,
                mouseCursor: SystemMouseCursors.click,
                actions: <Type, Action<Intent>>{
                  ActivateIntent: CallbackAction<ActivateIntent>(
                    onInvoke: (_) {
                      _openWheel(fromKeyboard: true);
                      return null;
                    },
                  ),
                },
                child: GuardianFloatingButton(
                  outlineAsset: current.outlineAsset,
                  filledAsset: current.filledAsset,
                  unread: widget.unread,
                  onTap: _openWheel,
                  onHoldStart: () => _openWheel(hold: HaloHold()),
                  onHoldMove: (Offset delta) => _hold?.moveBy(delta),
                  onHoldEnd: () => _hold?.release(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
