import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/constants/guardian_icons.dart';
import '../../../../core/theme/theme.dart';
import 'dashboard_page_frame.dart';
import 'guardian_floating_button.dart';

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

  /// What choosing this does, for screen readers.
  String get actionLabel => item == HaloItem.settings ? 'Open $label' : 'Go to $label';

  /// "1 new message", for screen readers.
  static String newMessages(int count) => count == 1 ? '1 new message' : '$count new messages';

  static const List<HaloItemData> all = [
    HaloItemData(
      item: HaloItem.home,
      label: 'Home',
      outlineAsset: GuardianIcons.home,
      filledAsset: GuardianIcons.homeFilled,
    ),
    HaloItemData(
      item: HaloItem.location,
      label: 'Location',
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

/// A drag that started on the docked button and turns the wheel. It keeps the
/// total travel, so movement before the wheel's first frame isn't lost.
class HaloHold extends ChangeNotifier {
  Offset _travel = Offset.zero;
  bool _released = false;

  /// Travel so far from the middle of the button, in logical pixels.
  Offset get travel => _travel;
  bool get released => _released;

  void moveBy(Offset delta) {
    if (_released || delta == Offset.zero) return;
    _travel += delta;
    notifyListeners();
  }

  void release() {
    if (_released) return;
    _released = true;
    notifyListeners();
  }
}

/// The wheel. The docked button grows into it, with every destination around
/// the rim and the current choice at the top.
///
/// Tap an icon to go there, or turn the wheel and let go. A turn that ends
/// where it began leaves the wheel open, so holding the button a little too
/// long is the same as tapping it. Tapping outside, Escape, Tab and the system
/// back button close it.
///
/// The choice is reported the moment it is made. The wheel then closes over
/// the new page and calls [onClosed] when it can be removed.
class GuardianHalo extends StatefulWidget {
  const GuardianHalo({
    super.key,
    required this.items,
    required this.initialItem,
    required this.onPreviewChanged,
    required this.onItemSelected,
    required this.onDismissed,
    required this.onClosed,
    this.buttonBottom = DashboardLayout.floatingButtonBottom,
    this.hold,
    this.keyboardControlled = false,
    this.unread = 0,
  });

  final List<HaloItemData> items;
  final HaloItem initialItem;

  /// The choice at the top changed while turning; nothing is chosen yet.
  final ValueChanged<HaloItem> onPreviewChanged;
  final ValueChanged<HaloItem> onItemSelected;
  final VoidCallback onDismissed;
  final VoidCallback onClosed;

  /// The docked button's distance from the bottom, where the wheel grows from.
  final double buttonBottom;

  /// The drag that opened the wheel, if it was opened by one.
  final HaloHold? hold;

  final bool keyboardControlled;

  /// New messages, shown on Messages.
  final int unread;

  /// Thumb travel that turns the wheel by one destination. Half the ring is
  /// within reach of a thumb starting mid-screen, even at 320 wide.
  static const double stepTravel = 56;

  @override
  State<GuardianHalo> createState() => _GuardianHaloState();
}

class _GuardianHaloState extends State<GuardianHalo> with TickerProviderStateMixin {
  // Opened many times a day, so it is over almost before it is noticed.
  static const Duration _openDuration = Duration(milliseconds: 200);
  static const Duration _closeDuration = Duration(milliseconds: 130);
  static const Duration _settleDuration = Duration(milliseconds: 140);

  static const double _maxDiameter = 320;
  static const double _margin = 8;
  static const double _discSize = 60;

  // A choice changes only once the wheel is past halfway by this much, so a
  // resting thumb doesn't flicker between two. A thumb moving this fast (in
  // pixels per event) clearly means it, and gets no extra resistance.
  static const double _maxHysteresis = 0.16;
  static const double _fastMove = 8;

  late final AnimationController _entrance;
  late final Animation<double> _grow;
  late final AnimationController _settle;
  final FocusNode _focusNode = FocusNode(debugLabel: 'GuardianHalo');

  late final int _openingIndex;

  /// The slot at the top. Unbounded: the wheel turns forever, and the item is
  /// the slot modulo the item count.
  late int _slot;

  /// Where the drag has turned the wheel to, in slots.
  late double _dragged;

  /// Where the wheel is drawn, in slots.
  late double _position;
  double _settleFrom = 0;

  /// An icon that was tapped where it stood, rather than turned to the top.
  int? _tappedIndex;

  Offset _seenTravel = Offset.zero;
  bool _turned = false;

  /// Which way along the rim turns the wheel forward, where the finger is.
  Offset _forward = _fromMiddle;

  /// The drag started too close to the middle to have a side of its own.
  bool _startedInMiddle = false;
  Offset _wheelCenter = Offset.zero;
  Offset _buttonCenter = Offset.zero;

  static const Offset _fromMiddle = Offset(-1, 0);
  static const double _middle = 40;

  /// A mouse wheel notch is far more than this; a touchpad adds up to it.
  static const double _notch = 40;
  double _scrolled = 0;

  bool _started = false;
  bool _closing = false;

  int get _count => widget.items.length;
  int get _index => _tappedIndex ?? _slot % _count;

  @override
  void initState() {
    super.initState();
    _openingIndex = math.max(
      0,
      widget.items.indexWhere((HaloItemData d) => d.item == widget.initialItem),
    );
    _slot = _openingIndex;
    _dragged = _position = _slot.toDouble();

    _entrance = AnimationController(
      vsync: this,
      duration: _openDuration,
      reverseDuration: _closeDuration,
    );
    _grow = CurvedAnimation(
      parent: _entrance,
      curve: AppMotion.enter,
      reverseCurve: AppMotion.exit,
    );
    _settle = AnimationController(vsync: this, duration: _settleDuration)
      ..addListener(() {
        setState(() {
          _position = lerpDouble(
            _settleFrom,
            _slot,
            AppMotion.enter.transform(_settle.value),
          )!;
        });
      });

    widget.hold?.addListener(_onHoldChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.hold == null) {
        _takeFocus();
      } else {
        _onHoldChanged(); // Whatever happened before this frame.
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    if (AppMotion.reduced(context)) {
      _entrance
        ..duration = Duration.zero
        ..reverseDuration = Duration.zero
        ..value = 1;
      _settle.duration = Duration.zero;
    } else {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    widget.hold?.removeListener(_onHoldChanged);
    _entrance.dispose();
    _settle.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  /// Takes focus so Escape and the arrows work. Not during a hold, where the
  /// thumb is already doing the choosing.
  void _takeFocus() {
    if (!_closing) _focusNode.requestFocus();
  }

  // ── Turning ────────────────────────────────────────────────────────────────

  void _onHoldChanged() {
    final HaloHold hold = widget.hold!;
    if (_closing) return;
    final Offset delta = hold.travel - _seenTravel;
    if (delta != Offset.zero) _follow(_buttonCenter + _seenTravel + delta / 2, delta);
    _seenTravel = hold.travel;
    if (hold.released) _endTurn();
  }

  void _beginTurn(Offset at) {
    _turned = false;
    _forward = _fromMiddle;
    _startedInMiddle = (at - _wheelCenter).distance < _middle;
  }

  /// The rim follows the finger, which is moving by [delta] around [at]:
  /// clockwise is right along the top, down the right side, left along the
  /// bottom. Read anew for every move, so following the edge all the way
  /// round keeps turning the same way.
  void _follow(Offset at, Offset delta) {
    final Offset fromCenter = at - _wheelCenter;
    if (!_startedInMiddle && fromCenter.distance >= _middle) {
      _forward = Offset(-fromCenter.dy, fromCenter.dx) / fromCenter.distance;
    }
    // A straight slide is not quite along the rim, but still means all of its
    // travel. Only moving towards or away from the middle turns nothing.
    final double along = (delta.dx * _forward.dx + delta.dy * _forward.dy) / delta.distance;
    _turnBy(delta.distance * (along * 2).clamp(-1.0, 1.0));
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (_closing || event is! PointerScrollEvent) return;
    _scrolled += event.scrollDelta.dy;
    if (_scrolled.abs() < _notch) return;
    _step(_scrolled > 0 ? 1 : -1);
    _scrolled = 0;
  }

  void _turnBy(double pixels) {
    if (_closing) return;
    _settle.stop();
    setState(() {
      _dragged += pixels / GuardianHalo.stepTravel;
      final double steadiness = 1 - (pixels.abs() / _fastMove).clamp(0.0, 1.0);
      if ((_dragged - _slot).abs() > 0.5 + _maxHysteresis * steadiness) {
        _slot = _dragged.round();
        _turned = true;
        HapticFeedback.selectionClick();
        widget.onPreviewChanged(widget.items[_index].item);
      }
      // A soft detent: the wheel lingers on each choice and hurries between.
      final double nearest = _dragged.roundToDouble();
      final double off = _dragged - nearest;
      _position = nearest + off * (0.5 + off.abs());
    });
  }

  void _endTurn() {
    if (_closing) return;
    if (_turned) {
      _select();
    } else {
      _settleOnSlot();
      _takeFocus();
    }
  }

  void _settleOnSlot() {
    _dragged = _slot.toDouble();
    _settleFrom = _position;
    if (_settleFrom != _slot) _settle.forward(from: 0);
  }

  void _step(int direction) {
    _slot += direction;
    widget.onPreviewChanged(widget.items[_index].item);
    _settleOnSlot();
  }

  // ── Choosing and closing ───────────────────────────────────────────────────

  void _select([int? tapped]) {
    if (_closing) return;
    HapticFeedback.lightImpact();
    setState(() {
      _closing = true;
      _tappedIndex = tapped;
    });
    _settleOnSlot();
    widget.onItemSelected(widget.items[_index].item);
    _close();
  }

  void _dismiss() {
    if (_closing) return;
    setState(() => _closing = true);
    widget.onDismissed();
    _close();
  }

  void _close() {
    _entrance.reverse().then((_) {
      if (mounted) widget.onClosed();
    });
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (_closing) return KeyEventResult.handled;

    final LogicalKeyboardKey key = event.logicalKey;
    if (key == LogicalKeyboardKey.arrowLeft) {
      _step(1); // The next destination sits to the left of the top.
    } else if (key == LogicalKeyboardKey.arrowRight) {
      _step(-1);
    } else if (event is KeyDownEvent &&
        (key == LogicalKeyboardKey.enter ||
            key == LogicalKeyboardKey.numpadEnter ||
            key == LogicalKeyboardKey.space)) {
      _select();
    } else if (key == LogicalKeyboardKey.escape || key == LogicalKeyboardKey.tab) {
      // Tab closes rather than wandering into the page behind (no trap: focus
      // returns to the docked button).
      _dismiss();
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ── Drawing ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    return PopScope<Object?>(
      canPop: _closing,
      onPopInvokedWithResult: (bool didPop, Object? _) {
        if (!didPop) _dismiss();
      },
      child: IgnorePointer(
        ignoring: _closing, // The page underneath is already usable.
        child: BlockSemantics(
          // While open, the page behind is hidden from screen readers.
          blocking: !_closing,
          child: Focus(
            focusNode: _focusNode,
            onKeyEvent: _onKeyEvent,
            onFocusChange: (bool focused) {
              if (!focused) _dismiss(); // Focus moved elsewhere: close cleanly.
            },
            child: Semantics(
              container: true,
              explicitChildNodes: true,
              label: 'Choose a destination',
              hint: widget.keyboardControlled
                  ? 'Left and right arrows to move, Enter to open, Escape to close'
                  : null,
              child: LayoutBuilder(
                builder: (BuildContext context, BoxConstraints constraints) => Listener(
                  onPointerSignal: _onPointerSignal,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    excludeFromSemantics: true,
                    // Every pixel of travel counts, including the first few that
                    // tell a drag from a tap.
                    dragStartBehavior: DragStartBehavior.down,
                    onPanStart: (DragStartDetails d) => _beginTurn(d.localPosition),
                    onPanUpdate: (DragUpdateDetails d) {
                      if (d.delta != Offset.zero) _follow(d.localPosition - d.delta / 2, d.delta);
                    },
                    onPanEnd: (_) => _endTurn(),
                    onPanCancel: _settleOnSlot,
                    child: AnimatedBuilder(
                      animation: _grow,
                      builder: (BuildContext context, Widget? _) =>
                          _buildWheel(context, constraints.biggest),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWheel(BuildContext context, Size size) {
    final double t = _grow.value;
    final double diameter = math.min(
      _maxDiameter,
      math.min(size.width, size.height) - 2 * _margin,
    );
    final double bottom = math.max(
      _margin,
      math.min(widget.buttonBottom - 4, size.height - diameter - _margin),
    );
    _wheelCenter = Offset(size.width / 2, size.height - bottom - diameter / 2);

    final Offset button = _buttonCenter = Offset(
      size.width / 2,
      size.height - widget.buttonBottom - DashboardLayout.floatingButtonSize / 2,
    );
    // The same disc, grown and lifted.
    final Rect disc = Rect.lerp(
      Rect.fromCircle(center: button, radius: GuardianFloatingButton.discSize / 2),
      Rect.fromCircle(center: _wheelCenter, radius: diameter / 2),
      t,
    )!;
    // Icons appear once there is a wheel for them to sit on.
    final double reveal = ((t - 0.35) / 0.65).clamp(0.0, 1.0);

    return Stack(
      children: <Widget>[
        // The rest of the screen is dimmed so the wheel is the one thing to
        // look at.
        Positioned.fill(
          child: Semantics(
            button: true,
            label: 'Close',
            sortKey: const OrdinalSortKey(100),
            onTap: _dismiss,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              excludeFromSemantics: true,
              onTap: _dismiss,
              child: ColoredBox(color: AppColors.scrim.withValues(alpha: 0.78 * t)),
            ),
          ),
        ),
        Positioned.fromRect(
          rect: disc,
          child: GestureDetector(
            excludeFromSemantics: true,
            onTap: () {}, // A near miss shouldn't close the wheel.
            child: DecoratedBox(
              key: const ValueKey<String>('halo-disc'),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Color.lerp(
                  AppColors.surfaceContainerHigh,
                  AppColors.surfaceContainer,
                  t,
                ),
                boxShadow: AppShadows.elevated,
              ),
            ),
          ),
        ),
        _buildHub(context, disc.center, reveal),
        for (int i = 0; i < _count; i++) _buildItem(i, diameter, disc, button, t, reveal),
      ],
    );
  }

  /// The current choice, named large in the middle.
  Widget _buildHub(BuildContext context, Offset center, double reveal) {
    const Size hub = Size(116, 44);
    final String label = widget.items[_index].label;
    return Positioned.fromRect(
      rect: Rect.fromCenter(center: center, width: hub.width, height: hub.height),
      child: Opacity(
        opacity: reveal,
        // Spoken when it changes; the icons are the buttons.
        child: Semantics(
          liveRegion: true,
          label: label,
          excludeSemantics: true,
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _select,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: context.textTheme.titleLarge?.copyWith(
                  color: AppColors.textPrimary,
                  fontSize: 24,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildItem(
    int i,
    double diameter,
    Rect disc,
    Offset button,
    double t,
    double reveal,
  ) {
    const double width = 88;
    const double height = 76;
    final HaloItemData data = widget.items[i];
    final int unread = data.item == HaloItem.messages ? widget.unread : 0;

    // Counter-clockwise from the top, so moving the thumb left brings up the
    // icon on the left while the rim still follows the thumb.
    final double angle = (i - _position) * 2 * math.pi / _count;
    final double orbit = (diameter / 2 - height / 2 - 8) * disc.width / diameter;
    final Offset place =
        disc.center + Offset(-math.sin(angle), -math.cos(angle)) * orbit;

    // The button's own glyph rises out of it to the top; the others spread
    // out with the disc. On the way out the button is already back, so nothing returns.
    final bool rising = i == _openingIndex && !_closing;
    final Offset center = rising ? Offset.lerp(button, place, t)! : place;

    return Positioned.fromRect(
      key: ValueKey<HaloItem>(data.item),
      rect: Rect.fromCenter(center: center, width: width, height: height),
      child: Opacity(
        opacity: rising ? 1 : reveal,
        child: Semantics(
          button: true,
          selected: i == _index,
          label: unread == 0 ? data.actionLabel : '${data.actionLabel}, ${HaloItemData.newMessages(unread)}',
          sortKey: OrdinalSortKey(i.toDouble()),
          excludeSemantics: true,
          onTap: () => _select(i),
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                // The second half of a double tap on the docked button lands
                // on whatever just appeared there.
                if (_entrance.isCompleted) _select(i);
              },
              child: _HaloIcon(
                data: data,
                selected: i == _index,
                discSize: _discSize,
                unread: unread,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// One destination: glyph and name, on a solid blue disc while it's the choice.
class _HaloIcon extends StatelessWidget {
  const _HaloIcon({
    required this.data,
    required this.selected,
    required this.discSize,
    required this.unread,
  });

  final HaloItemData data;
  final bool selected;
  final double discSize;
  final int unread;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: selected ? 1 : 0),
      duration: AppMotion.of(context, AppMotion.micro),
      curve: AppMotion.enter,
      builder: (BuildContext context, double s, Widget? _) {
        final Color glyph = Color.lerp(AppColors.textPrimary, AppColors.onPrimary, s)!;
        return Stack(
          alignment: Alignment.center,
          children: <Widget>[
            // The chosen one is named in the middle of the wheel instead, so
            // its glyph takes the whole space.
            Align(
              alignment: Alignment(0, lerpDouble(-1, 0, s)!),
              child: Container(
                width: discSize,
                height: discSize,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.primary.withValues(alpha: s),
                ),
                child: Stack(
                  children: <Widget>[
                    if (s < 1) _glyph(data.outlineAsset, glyph, 1 - s),
                    if (s > 0) _glyph(data.filledAsset, glyph, s),
                  ],
                ),
              ),
            ),
            if (unread > 0)
              Align(
                alignment: Alignment(0.62, lerpDouble(-1, -0.6, s)!),
                child: UnreadBadge(count: unread),
              ),
            if (s < 1)
              Align(
                alignment: Alignment.bottomCenter,
                child: Opacity(
                  opacity: 1 - s,
                  child: Text(
                    data.label,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.visible,
                    // The choice is named in full-size text in the middle;
                    // these have to stay on the wheel.
                    textScaler: MediaQuery.textScalerOf(context).clamp(maxScaleFactor: 1.3),
                    style: context.textTheme.labelMedium?.copyWith(
                      color: AppColors.textPrimary,
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _glyph(String asset, Color color, double opacity) => Opacity(
        opacity: opacity,
        child: SvgPicture.asset(
          asset,
          width: 34,
          height: 34,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        ),
      );
}
