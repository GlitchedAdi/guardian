import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart' show LatLng;

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../../dashboard/presentation/widgets/page_active.dart';
import '../models/location_models.dart';
import '../providers/location_providers.dart';
import 'location_text.dart';
import 'open_in_maps_button.dart';

/// Creates the source of map pictures (overridable, so tests stay off the
/// network). A factory: each map closes its own provider when it goes away.
final mapTileProviderFactoryProvider = Provider<TileProvider Function()>((ref) {
  return () => NetworkTileProvider(
        // A refusal can arrive as a picture; it must count as a failure.
        attemptDecodeOfHttpErrorResponses: false,
        // Reusing tiles is required by OpenStreetMap's tile policy.
        cachingProvider: BuiltInMapCachingProvider.getOrCreateInstance(maxCacheSize: 50000000),
      );
});

const String mapTileUrl = 'https://tile.openstreetmap.org/{z}/{x}/{y}.png';
const String mapUserAgentPackage = 'io.github.empi69.guardian';
const String mapAttribution = '© OpenStreetMap contributors';
final Uri _attributionUri = Uri.parse('https://www.openstreetmap.org/copyright');

/// Someone with a real, shared location. People without one never get a pin.
@immutable
class MapPerson {
  const MapPerson({required this.id, required this.name, required this.place, this.avatarName, this.fromGuardian = false});

  final String id;
  final String name;

  /// Whose initial and colour the pin has, when [name] is only a word for them
  /// ("You").
  final String? avatarName;
  final SharedLocation place;

  /// A guardian's location, shown to a protected person: neither its age nor
  /// whether it still updates is said or hinted at.
  final bool fromGuardian;

  /// What is known about [place], as a sentence.
  String line(DateTime now) =>
      fromGuardian ? LocationText.fromGuardian : LocationText.lastLocation(place, now);

  bool isOld(DateTime now) => !fromGuardian && place.isOld(now);

  LatLng get point => LatLng(place.latitude, place.longitude);

  @override
  bool operator ==(Object other) =>
      other is MapPerson &&
      other.id == id &&
      other.name == name &&
      other.avatarName == avatarName &&
      other.fromGuardian == fromGuardian &&
      other.place == place;

  @override
  int get hashCode => Object.hash(id, name, avatarName, fromGuardian, place);
}

// ─────────────────────────────────────────────────────────────────────────────
// FamilyMap: the latest shared location of each person, as a pin with their
// initial, name and age. Nothing here is live. A label never covers a pin or
// another label: it moves, or gives way. One person alone has no label, so
// show their name and age next to the map. [FamilyMap] can be moved around; [FamilyMap.preview] can't, so it never fights a page's scrolling.
// Map pictures come from OpenStreetMap and are asked for only while the map
// is on the page someone is looking at.
// ─────────────────────────────────────────────────────────────────────────────
class FamilyMap extends ConsumerStatefulWidget {
  const FamilyMap({
    super.key,
    required this.people,
    this.focusedId,
    this.onPersonTap,
  })  : interactive = true,
        onTap = null,
        tapHint = null;

  const FamilyMap.preview({
    super.key,
    required this.people,
    this.focusedId,
    this.onPersonTap,
    this.onTap,
    this.tapHint = 'open the full map',
  }) : interactive = false;

  static const String tilesFailedMessage = 'Couldn\'t load the map. Check your connection.';
  static const String emptyMessage = 'No location to show.';

  /// Who has a pin. With none, only [emptyMessage] is shown.
  final List<MapPerson> people;

  /// The person the map centres on; the others are dimmed. Null fits all.
  final String? focusedId;

  /// A pin was tapped.
  final ValueChanged<String>? onPersonTap;

  /// Preview only: anywhere else on the map was tapped.
  final VoidCallback? onTap;
  final String? tapHint;
  final bool interactive;

  @override
  ConsumerState<FamilyMap> createState() => _FamilyMapState();
}

class _FamilyMapState extends ConsumerState<FamilyMap> with SingleTickerProviderStateMixin {
  static const double _minZoom = 3;
  static const double _maxZoom = 18;

  /// Close enough to read street names, far enough to recognise the area.
  static const double _closestFit = 16;
  static const String _gliding = 'gliding';

  final MapController _map = MapController();
  final StreamController<void> _reloadTiles = StreamController<void>.broadcast();
  late final AnimationController _glide;
  late final AppLifecycleListener _lifecycle;

  Size? _size;
  bool _active = false;
  bool _seen = false;
  bool _fitPending = false;
  bool _moved = false;
  bool _tilesFailed = false;
  DateTime _lastFailure = DateTime(0);
  Offset? _tapAt;
  VoidCallback? _glideStep;

  @override
  void initState() {
    super.initState();
    _glide = AnimationController(vsync: this);
    _lifecycle = AppLifecycleListener(onResume: () {
      if (_tilesFailed) _retryTiles();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _active = PageActive.of(context);
    if (!_active) return;
    _seen = true;
    if (_fitPending) _fitSoon();
  }

  @override
  void didUpdateWidget(FamilyMap old) {
    super.didUpdateWidget(old);
    final bool focusChanged = old.focusedId != widget.focusedId;
    if (focusChanged) _moved = false;
    if (focusChanged || !_samePlaces(old.people, widget.people)) {
      // Someone looking around isn't pulled away by a new location.
      if (!_moved) _fitSoon(animate: true);
    }
  }

  static bool _samePlaces(List<MapPerson> a, List<MapPerson> b) {
    if (a.length != b.length) return false;
    for (int i = 0; i < a.length; i++) {
      if (a[i].id != b[i].id || a[i].point != b[i].point) return false;
    }
    return true;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _glide.dispose();
    _reloadTiles.close();
    _map.dispose();
    super.dispose();
  }

  // ── Camera ────────────────────────────────────────────────────────────────

  CameraFit _fit(Size size) {
    final MapPerson? focused = _focused;
    final List<MapPerson> shown = focused == null ? widget.people : <MapPerson>[focused];
    // Room for a whole pin above each point, clear of the buttons on the map;
    // never so much that a small map has no room left.
    final double side = math.min(widget.interactive ? 96 : 72, size.width * 0.3);
    final double top = 72 + (widget.interactive ? MediaQuery.paddingOf(context).top : 0);
    return CameraFit.coordinates(
      coordinates: <LatLng>[for (final MapPerson p in shown) ..._extent(p)],
      padding: EdgeInsets.fromLTRB(
        side,
        math.min(top, size.height * 0.4),
        side,
        math.min(56, size.height * 0.4),
      ),
      minZoom: _minZoom,
      maxZoom: _closestFit,
      // Whole levels keep street names sharp. Several people use all the room
      // there is instead, to stand apart.
      forceIntegerZoomLevel: shown.length == 1,
    );
  }

  /// What lies over the map's edges, where a label would be hidden.
  List<Rect> _covered(Size size) {
    final double scale = _PinPlan.textScaler(context).scale(10) / 10;
    final double credit = 26 * scale;
    return <Rect>[
      if (_tilesFailed)
        Rect.fromLTWH(0, size.height - credit - 64, size.width, credit + 64)
      else
        Rect.fromLTWH(size.width - 200 * scale, size.height - credit, 200 * scale, credit),
      if (widget.interactive) ...<Rect>[
        // Recenter, and the way back.
        Rect.fromLTWH(size.width - 76, size.height - 108, 76, 108),
        Rect.fromLTWH(0, 0, 76, MediaQuery.paddingOf(context).top + 76),
      ] else if (widget.onTap != null)
        Rect.fromLTWH(size.width - 50, 0, 50, 50),
    ];
  }

  List<_PlacedPin> _pins(Size size, MapCamera camera, DateTime now) => _PinPlan.place(
        context,
        people: widget.people,
        camera: camera,
        focusedId: _focused?.id,
        now: now,
        covered: _covered(size),
      );

  /// The area the person may be in: their point, widened by its accuracy.
  static List<LatLng> _extent(MapPerson p) {
    final double metres = p.place.accuracyMeters ?? 0;
    final double lat = metres / 111320;
    final double lng = lat / math.max(0.05, math.cos(p.point.latitude * math.pi / 180));
    LatLng at(double la, double lo) => LatLng(la.clamp(-85.0, 85.0), lo.clamp(-180.0, 180.0));
    return <LatLng>[
      at(p.point.latitude - lat, p.point.longitude - lng),
      at(p.point.latitude + lat, p.point.longitude + lng),
    ];
  }

  MapPerson? get _focused {
    for (final MapPerson p in widget.people) {
      if (p.id == widget.focusedId) return p;
    }
    return null;
  }

  /// Moving the camera asks for new tiles, so an unseen map waits.
  void _fitSoon({bool animate = false}) {
    _fitPending = true;
    if (!_active) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_active || !_fitPending || _size == null || widget.people.isEmpty) return;
      _fitPending = false;
      _moveTo(_fit(_size!).fit(_map.camera), animate: animate);
    });
  }

  void _stopGlide() {
    if (_glideStep case final VoidCallback step?) _glide.removeListener(step);
    _glideStep = null;
    _glide.stop();
  }

  void _moveTo(MapCamera target, {required bool animate}) {
    _stopGlide();
    final MapCamera from = _map.camera;
    final Duration duration = AppMotion.of(context, AppMotion.emphasized);
    final double distance =
        (from.projectAtZoom(from.center, target.zoom) - from.projectAtZoom(target.center, target.zoom))
            .distance;
    // A glide across cities would only show blank map on the way.
    if (!animate || duration == Duration.zero || distance > 2500) {
      _map.moveAndRotate(target.center, target.zoom, 0);
      return;
    }
    void step() {
      final double t = AppMotion.change.transform(_glide.value);
      double mix(double a, double b) => a + (b - a) * t;
      _map.move(
        LatLng(
          mix(from.center.latitude, target.center.latitude),
          mix(from.center.longitude, target.center.longitude),
        ),
        mix(from.zoom, target.zoom),
        id: _glide.isCompleted ? null : _gliding,
      );
    }

    _glideStep = step;
    _glide
      ..duration = duration
      ..addListener(step)
      ..forward(from: 0);
  }

  void _recenter() {
    _moved = false;
    _fitSoon(animate: true);
  }

  // ── Tiles ─────────────────────────────────────────────────────────────────

  void _onTileError(TileImage tile, Object error, StackTrace? stack) {
    _lastFailure = DateTime.now();
    // An error can arrive while the layer builds.
    scheduleMicrotask(() {
      if (mounted && !_tilesFailed) setState(() => _tilesFailed = true);
    });
  }

  void _onTileShown(TileImage tile) {
    final DateTime? loaded = tile.loadFinishedAt;
    if (!_tilesFailed || loaded == null || !loaded.isAfter(_lastFailure)) return;
    scheduleMicrotask(() {
      if (mounted && _tilesFailed) setState(() => _tilesFailed = false);
    });
  }

  void _retryTiles() {
    setState(() => _tilesFailed = false);
    _reloadTiles.add(null);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    if (widget.people.isEmpty) {
      return ColoredBox(
        color: AppColors.surfaceContainer,
        child: Center(
          child: Padding(
            padding: AppSpacing.md.allInsets,
            child: Text(
              FamilyMap.emptyMessage,
              textAlign: TextAlign.center,
              style: context.textTheme.bodyLarge?.copyWith(color: AppColors.textSecondary),
            ),
          ),
        ),
      );
    }

    final DateTime now = ref.watch(locationClockProvider)();
    return LayoutBuilder(
      builder: (BuildContext context, BoxConstraints constraints) {
        final Size size = constraints.biggest;
        if (size.isEmpty) return const SizedBox.shrink();
        if (_size != null && _size != size && !_moved) _fitSoon();
        _size = size;

        final Widget map = _buildMap(size, now);
        final Widget content = ClipRRect(
          borderRadius: widget.interactive ? BorderRadius.zero : AppBorderRadius.card,
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (widget.interactive)
                map
              else ...<Widget>[
                ExcludeSemantics(child: ExcludeFocus(child: IgnorePointer(child: map))),
                if (widget.onTap != null)
                  const PositionedDirectional(top: AppSpacing.sm, end: AppSpacing.sm, child: _OpensCue()),
                Material(type: MaterialType.transparency, child: _previewTouch(size, now)),
              ],
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                child: _MapFooter(
                  interactive: widget.interactive,
                  failed: _tilesFailed,
                  onRetry: _retryTiles,
                  onRecenter: _recenter,
                  recenterLabel: widget.people.length > 1 && _focused == null
                      ? 'Show everyone'
                      : 'Show ${(_focused ?? widget.people.first).name}',
                ),
              ),
            ],
          ),
        );
        return widget.interactive ? content : _asOneButton(content, now);
      },
    );
  }

  Widget _buildMap(Size size, DateTime now) {
    final MapCamera start = _fit(size).fit(MapCamera(
      crs: const Epsg3857(),
      center: widget.people.first.point,
      zoom: _closestFit,
      rotation: 0,
      nonRotatedSize: size,
      minZoom: _minZoom,
      maxZoom: _maxZoom,
    ));
    final String? focusedId = _focused?.id;

    return FlutterMap(
      mapController: _map,
      options: MapOptions(
        initialCenter: start.center,
        initialZoom: start.zoom,
        minZoom: _minZoom,
        maxZoom: _maxZoom,
        backgroundColor: AppColors.surfaceContainer,
        backgroundGridOptions: null,
        interactionOptions: InteractionOptions(
          flags: widget.interactive
              // North stays up: a turned map is only harder to read.
              ? InteractiveFlag.all & ~InteractiveFlag.rotate
              : InteractiveFlag.none,
          cursorKeyboardRotationOptions: CursorKeyboardRotationOptions.disabled(),
          keyboardOptions: widget.interactive
              ? const KeyboardOptions(autofocus: false, enableRFZooming: true)
              : const KeyboardOptions.disabled(),
        ),
        onPositionChanged: (MapCamera camera, bool byHand) {
          if (!byHand) return;
          _moved = true;
          if (_glide.isAnimating) _stopGlide();
        },
      ),
      children: <Widget>[
        if (_seen)
          _Tiles(reload: _reloadTiles.stream, onError: _onTileError, onShown: _onTileShown),
        CircleLayer<Object>(circles: <CircleMarker<Object>>[
          for (final MapPerson p in widget.people)
            if (p.place.accuracyMeters case final double metres? when metres > 0)
              _accuracyCircle(p, metres, now, dimmed: focusedId != null && p.id != focusedId),
        ]),
        _PinLayer(
          place: (MapCamera camera) => _pins(size, camera, now),
          focusedId: focusedId,
          now: now,
          onTap: widget.interactive ? widget.onPersonTap : null,
          semantic: widget.interactive,
        ),
      ],
    );
  }

  static CircleMarker<Object> _accuracyCircle(
    MapPerson p,
    double metres,
    DateTime now, {
    required bool dimmed,
  }) {
    final Color color = p.isOld(now) ? AppColors.textSecondary : AppColors.primary;
    return CircleMarker<Object>(
      point: p.point,
      radius: metres,
      useRadiusInMeter: true,
      color: color.withValues(alpha: dimmed ? 0.05 : 0.14),
      borderColor: color.withValues(alpha: dimmed ? 0.2 : 0.55),
      borderStrokeWidth: 1.5,
    );
  }

  /// Read as one button: the people next to the map have their own controls.
  Widget _asOneButton(Widget content, DateTime now) => Semantics(
        container: true,
        button: widget.onTap != null,
        label: 'Map. ${<String>[
          for (final MapPerson p in widget.people)
            '${p.name}: ${p.line(now)}',
        ].join(' ')}',
        onTapHint: widget.onTap == null ? null : widget.tapHint,
        child: FocusRing(borderRadius: AppBorderRadius.card, child: content),
      );

  /// A pin picks its person, the rest of the map opens it. The map underneath
  /// takes no touches, so the page scrolls.
  Widget _previewTouch(Size size, DateTime now) {
    final bool enabled = widget.onTap != null || widget.onPersonTap != null;
    return InkWell(
      onTapDown: enabled ? (TapDownDetails d) => _tapAt = d.localPosition : null,
      onTapCancel: () => _tapAt = null,
      onTap: !enabled
          ? null
          : () {
              final Offset? at = _tapAt;
              _tapAt = null;
              final String? id = at == null || widget.onPersonTap == null
                  ? null
                  : _PinPlan.hit(_pins(size, _map.camera, now), at)?.next(widget.focusedId);
              id == null ? widget.onTap?.call() : widget.onPersonTap!(id);
            },
    );
  }
}

/// OpenStreetMap's standard tiles, toned to the app's dark surfaces.
class _Tiles extends ConsumerStatefulWidget {
  const _Tiles({required this.reload, required this.onError, required this.onShown});

  final Stream<void> reload;
  final ErrorTileCallBack onError;
  final ValueChanged<TileImage> onShown;

  @override
  ConsumerState<_Tiles> createState() => _TilesState();
}

class _TilesState extends ConsumerState<_Tiles> {
  // Closed by the TileLayer when it is disposed.
  late final TileProvider _provider = ref.read(mapTileProviderFactoryProvider)();

  /// While the camera glides, the tiles already here are enough; only where
  /// it ends is asked for.
  static final TileUpdateTransformer _whereItEnds = TileUpdateTransformer.fromHandlers(
    handleData: (TileUpdateEvent event, EventSink<TileUpdateEvent> sink) {
      final MapEvent move = event.mapEvent;
      if (event.wasTriggeredByTap()) return;
      if (move is MapEventMove && move.id == _FamilyMapState._gliding) return;
      sink.add(event);
    },
  );

  /// Lightness inverted and most colour removed: land becomes a dark surface,
  /// names become light, water and main roads keep a hint of their colour.
  static const ColorFilter _night = ColorFilter.matrix(<double>[
    -0.0181, -0.8010, -0.0809, 0, 239, //
    -0.2381, -0.5810, -0.0809, 0, 243, //
    -0.2381, -0.8010, 0.1391, 0, 251, //
    0, 0, 0, 1, 0, //
  ]);

  @override
  Widget build(BuildContext context) {
    final Duration fade = AppMotion.of(context, AppMotion.standard);
    return ExcludeSemantics(
      child: ColorFiltered(
        colorFilter: _night,
        child: TileLayer(
          urlTemplate: mapTileUrl,
          userAgentPackageName: mapUserAgentPackage,
          tileProvider: _provider,
          // Only what is on screen: no tiles fetched ahead.
          panBuffer: 0,
          reset: widget.reload,
          errorTileCallback: widget.onError,
          tileUpdateTransformer: _whereItEnds,
          tileDisplay: fade == Duration.zero
              ? const TileDisplay.instantaneous()
              : TileDisplay.fadeIn(duration: fade),
          tileBuilder: (BuildContext context, Widget child, TileImage tile) {
            widget.onShown(tile);
            return child;
          },
        ),
      ),
    );
  }
}

/// People too close together on screen to have separate pins (a family at
/// home is the usual case) share one.
class _PinGroup {
  _PinGroup(this.people);

  final List<MapPerson> people;

  /// Closer than this, two pins would touch.
  static const double _tooClose = 68;

  MapPerson get lead => people.first;

  static List<_PinGroup> from(List<MapPerson> people, MapCamera camera, String? focusedId) {
    // The focused person leads, so their pin marks their exact place.
    final List<MapPerson> ordered = <MapPerson>[
      for (final MapPerson p in people)
        if (p.id == focusedId) p,
      for (final MapPerson p in people)
        if (p.id != focusedId) p,
    ];
    final List<_PinGroup> groups = <_PinGroup>[];
    for (final MapPerson p in ordered) {
      final Offset at = camera.projectAtZoom(p.point);
      final _PinGroup? near = groups
          .where((_PinGroup g) => (camera.projectAtZoom(g.lead.point) - at).distance < _tooClose)
          .firstOrNull;
      near == null ? groups.add(_PinGroup(<MapPerson>[p])) : near.people.add(p);
    }
    return groups;
  }

  /// Who a tap on this pin means: each tap moves on to the next person.
  String next(String? focusedId) {
    final List<String> ids = <String>[for (final MapPerson p in people) p.id]..sort();
    return ids[(ids.indexOf(focusedId ?? '') + 1) % ids.length];
  }
}

/// A pin on screen, and where its label found room. All in map pixels.
class _PlacedPin {
  const _PlacedPin({required this.group, required this.pin, this.words, this.label});

  final _PinGroup group;
  final Rect pin;
  final TextSpan? words;

  /// Null when it would have covered someone.
  final Rect? label;
}

/// Decides where every label goes: below its pin, else beside or above it,
/// wherever it covers no pin and no other label. With no such place it is left
/// out; the same words are written next to the map. The chosen person always
/// has theirs.
abstract final class _PinPlan {
  static const double _gap = AppSpacing.xxs;
  static const EdgeInsets labelPadding = EdgeInsets.symmetric(horizontal: AppSpacing.sm, vertical: 6);

  /// Labels grow less than other text: everything they say is also written
  /// next to the map at full size.
  static const double maxTextScale = 1.3;

  static TextScaler textScaler(BuildContext context) =>
      MediaQuery.textScalerOf(context).clamp(maxScaleFactor: maxTextScale);

  /// The chosen person's group comes first.
  static List<_PlacedPin> place(
    BuildContext context, {
    required List<MapPerson> people,
    required MapCamera camera,
    required String? focusedId,
    required DateTime now,
    required List<Rect> covered,
  }) {
    final Rect map = (Offset.zero & camera.nonRotatedSize).deflate(_gap);
    final List<_PinGroup> groups = _PinGroup.from(people, camera, focusedId);
    final List<Rect> pins = <Rect>[
      for (final _PinGroup g in groups)
        _Pin.boundsAt(camera.latLngToScreenOffset(g.lead.point), shared: g.people.length > 1),
    ];
    // Alone, their name and age are right next to the map.
    if (people.length == 1) return <_PlacedPin>[_PlacedPin(group: groups.single, pin: pins.single)];

    final List<Rect> taken = <Rect>[...pins, ...covered];
    final List<_PlacedPin> placed = <_PlacedPin>[];
    for (final (int i, _PinGroup g) in groups.indexed) {
      final Rect pin = pins[i];
      final bool chosen = g.lead.id == focusedId;
      final TextSpan words = _words(context, g, chosen: chosen, now: now);
      Rect? label;
      if (map.contains(pin.center)) {
        final Size size = _measure(context, words, map.width);
        final double x = pin.left + _Pin.width / 2;
        final double across =
            math.max(map.left, math.min(x - size.width / 2, map.right - size.width));
        final double beside = pin.center.dy - size.height / 2;
        for (final Offset at in <Offset>[
          Offset(across, pin.bottom + _gap),
          Offset(pin.right + _gap, beside),
          Offset(pin.left - _gap - size.width, beside),
          // Below again, to one side of someone close by.
          Offset(pin.left, pin.bottom + _gap),
          Offset(pin.right - size.width, pin.bottom + _gap),
          Offset(across, pin.top - _gap - size.height),
        ]) {
          final Rect spot = at & size;
          final bool inside = spot.left >= map.left &&
              spot.right <= map.right &&
              spot.top >= map.top &&
              spot.bottom <= map.bottom;
          if (inside && !taken.any(spot.overlaps)) {
            label = spot;
            break;
          }
        }
        if (chosen) label ??= Offset(across, pin.bottom + _gap) & size;
        if (label != null) taken.add(label);
      }
      placed.add(_PlacedPin(group: g, pin: pin, words: words, label: label));
    }
    return placed;
  }

  /// Which pin or label a tap means; the nearest pin when it is near several.
  static _PinGroup? hit(List<_PlacedPin> placed, Offset at) {
    _PlacedPin? nearest;
    for (final _PlacedPin p in placed) {
      if (p.label?.contains(at) ?? false) return p.group;
      if (!p.pin.inflate(10).contains(at)) continue;
      if (nearest == null ||
          (p.pin.center - at).distance < (nearest.pin.center - at).distance) {
        nearest = p;
      }
    }
    return nearest?.group;
  }

  /// Name and age (never a guardian's). People sharing a pin each keep their own age: nobody looks
  /// newer, or older, than they are.
  static TextSpan _words(
    BuildContext context,
    _PinGroup group, {
    required bool chosen,
    required DateTime now,
  }) {
    final TextStyle? names = context.textTheme.titleSmall?.copyWith(height: 1.25);
    final TextStyle? ages = context.textTheme.bodySmall;
    TextSpan age(MapPerson p, {required bool sentence}) {
      final bool old = p.isOld(now);
      final String when = LocationText.age(p.place.recordedAt, now);
      final String words = p.fromGuardian
          ? 'Last shared location'
          : p.place.pausedAt != null
              ? LocationText.pausedAt(p.place.pausedAt!, now)
              : old
                  ? 'Outdated, $when'
                  : when;
      return TextSpan(
        text: sentence ? words : words.replaceRange(0, 1, words[0].toLowerCase()),
        style: ages?.copyWith(color: old ? AppColors.caution : AppColors.textPrimary),
      );
    }

    final List<MapPerson> people = group.people;
    if (chosen || people.length == 1) {
      return TextSpan(style: names, children: <InlineSpan>[
        TextSpan(text: '${people.first.name}\n'),
        age(people.first, sentence: true),
      ]);
    }
    final int listed = people.length > 3 ? 2 : people.length;
    return TextSpan(style: names, children: <InlineSpan>[
      for (int i = 0; i < listed; i++) ...<InlineSpan>[
        TextSpan(text: '${i == 0 ? '' : '\n'}${people[i].name}, '),
        age(people[i], sentence: false),
      ],
      if (listed < people.length) TextSpan(text: '\nand ${people.length - listed} more'),
    ]);
  }

  static Size _measure(BuildContext context, TextSpan words, double room) {
    final TextPainter painter = TextPainter(
      text: MediaQuery.boldTextOf(context)
          ? TextSpan(style: const TextStyle(fontWeight: FontWeight.bold), children: <InlineSpan>[words])
          : words,
      textAlign: TextAlign.center,
      textDirection: Directionality.of(context),
      textScaler: textScaler(context),
    )..layout(maxWidth: math.min(260, room) - labelPadding.horizontal);
    final Size size = Size(painter.width.ceilToDouble() + 1, painter.height.ceilToDouble());
    painter.dispose();
    return labelPadding.inflateSize(size);
  }
}

class _PinLayer extends StatelessWidget {
  const _PinLayer({
    required this.place,
    required this.focusedId,
    required this.now,
    required this.onTap,
    required this.semantic,
  });

  final List<_PlacedPin> Function(MapCamera camera) place;
  final String? focusedId;
  final DateTime now;
  final ValueChanged<String>? onTap;
  final bool semantic;

  @override
  Widget build(BuildContext context) {
    final MapCamera camera = MapCamera.of(context);

    Marker marker(String key, _PinGroup group, Rect box, Widget child) {
      final Offset tip = camera.latLngToScreenOffset(group.lead.point);
      final bool dimmed =
          focusedId != null && !group.people.any((MapPerson p) => p.id == focusedId);
      return Marker(
        key: ValueKey<String>(key),
        point: group.lead.point,
        width: box.width,
        height: box.height,
        alignment: Marker.computePixelAlignment(
          width: box.width,
          height: box.height,
          left: tip.dx - box.left,
          top: tip.dy - box.top,
        ),
        child: AnimatedOpacity(
          opacity: dimmed ? 0.5 : 1,
          duration: AppMotion.of(context, AppMotion.standard),
          child: child,
        ),
      );
    }

    return MarkerLayer(markers: <Marker>[
      // The chosen one is first; it is drawn last, on top.
      for (final _PlacedPin p in place(camera).reversed) ...<Marker>[
        marker('pin-${p.group.lead.id}', p.group, p.pin, _pin(p.group)),
        if (p.label case final Rect label?)
          marker('label-${p.group.lead.id}', p.group, label, _label(context, p.group, p.words!)),
      ],
    ]);
  }

  VoidCallback? _tap(_PinGroup group) =>
      onTap == null ? null : () => onTap!(group.next(focusedId));

  Widget _pin(_PinGroup group) {
    final List<MapPerson> people = group.people;
    final Widget shown = Stack(
      children: <Widget>[
        if (people.length > 1)
          Positioned(
            left: _Pin.mateLeft,
            top: (_Pin.width - _Pin.avatar) / 2,
            child: _Pin.mate(people[1], stale: people[1].isOld(now)),
          ),
        Positioned(
          left: 0,
          top: 0,
          child: _Pin(person: people.first, stale: people.first.isOld(now)),
        ),
      ],
    );
    if (!semantic) return shown;
    final VoidCallback? onTap = _tap(group);
    return Semantics(
      button: onTap != null,
      selected: people.any((MapPerson p) => p.id == focusedId),
      label: <String>[
        for (final MapPerson p in people) '${p.name}: ${p.line(now)}',
      ].join(' '),
      child: ExcludeSemantics(
        child: onTap == null
            ? shown
            : FocusRing(
                child: Material(
                  type: MaterialType.transparency,
                  child: InkWell(borderRadius: AppBorderRadius.control, onTap: onTap, child: shown),
                ),
              ),
      ),
    );
  }

  /// Part of its pin: the same tap, and nothing more to say to a screen reader.
  Widget _label(BuildContext context, _PinGroup group, TextSpan words) => ExcludeSemantics(
        child: GestureDetector(
          onTap: _tap(group),
          child: Container(
            padding: _PinPlan.labelPadding,
            decoration: const BoxDecoration(
              color: AppColors.background,
              borderRadius: AppBorderRadius.control,
            ),
            child: Text.rich(
              words,
              textAlign: TextAlign.center,
              textScaler: _PinPlan.textScaler(context),
            ),
          ),
        ),
      );
}

/// A map pin holding the person's avatar. An outdated or paused one loses its
/// colour.
class _Pin extends StatelessWidget {
  const _Pin({required this.person, required this.stale});

  final MapPerson person;
  final bool stale;

  static const double width = 50;
  static const double height = 60;
  static const double avatar = 42;

  /// How far along the next person's avatar peeks out.
  static const double mateLeft = 26;

  /// The space a pin takes with its tip at [tip].
  static Rect boundsAt(Offset tip, {required bool shared}) => Rect.fromLTWH(
        tip.dx - width / 2,
        tip.dy - height,
        shared ? mateLeft + avatar + 2 : width,
        height,
      );

  static const ColorFilter _grey = ColorFilter.matrix(<double>[
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0.2126, 0.7152, 0.0722, 0, 0, //
    0, 0, 0, 1, 0, //
  ]);

  static Widget _face(MapPerson person, bool stale) {
    final Widget face = MediaQuery.withNoTextScaling(
      child: PersonAvatar(name: person.avatarName ?? person.name, size: avatar),
    );
    return stale ? ColorFiltered(colorFilter: _grey, child: face) : face;
  }

  /// The next person sharing this pin, peeking out from behind it.
  static Widget mate(MapPerson person, {required bool stale}) => DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(
            color: AppColors.background,
            width: 2,
            strokeAlign: BorderSide.strokeAlignOutside,
          ),
        ),
        child: _face(person, stale),
      );

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: const Size(width, height),
      painter: _PinPainter(stale ? AppColors.textSecondary : AppColors.primary),
      child: SizedBox(
        width: width,
        height: height,
        child: Align(
          alignment: Alignment.topCenter,
          child: Padding(
            padding: const EdgeInsets.only(top: (width - avatar) / 2),
            child: _face(person, stale),
          ),
        ),
      ),
    );
  }
}

class _PinPainter extends CustomPainter {
  const _PinPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final double r = size.width / 2;
    final Path pin = Path.combine(
      PathOperation.union,
      Path()..addOval(Rect.fromCircle(center: Offset(r, r), radius: r)),
      Path()
        ..moveTo(r - 13, size.width - 5)
        ..lineTo(r, size.height)
        ..lineTo(r + 13, size.width - 5)
        ..close(),
    );
    // A dark edge keeps the pin clear of light map labels.
    canvas.drawPath(
      pin,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeJoin = StrokeJoin.round
        ..color = AppColors.background,
    );
    canvas.drawPath(pin, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_PinPainter old) => old.color != color;
}

/// Shows that the map opens; the whole map is the target.
class _OpensCue extends StatelessWidget {
  const _OpensCue();

  @override
  Widget build(BuildContext context) => const ExcludeSemantics(
        child: DecoratedBox(
          decoration: BoxDecoration(color: AppColors.background, shape: BoxShape.circle),
          child: Padding(
            padding: EdgeInsets.all(AppSpacing.xs),
            child: Icon(Icons.open_in_full_rounded, size: 18, color: AppColors.textPrimary),
          ),
        ),
      );
}

/// Recenter, why the map is blank (if it is), and who made the map.
class _MapFooter extends ConsumerWidget {
  const _MapFooter({
    required this.interactive,
    required this.failed,
    required this.onRetry,
    required this.onRecenter,
    required this.recenterLabel,
  });

  final bool interactive;
  final bool failed;
  final VoidCallback onRetry;
  final VoidCallback onRecenter;
  final String recenterLabel;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final TextStyle? small = context.textTheme.bodySmall;
    final Widget credit = Container(
      color: AppColors.background,
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      child: Text(mapAttribution, style: small?.copyWith(color: AppColors.textSecondary)),
    );

    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: _PinPlan.maxTextScale,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: <Widget>[
          if (interactive)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: IconButton(
                tooltip: recenterLabel,
                onPressed: onRecenter,
                iconSize: 28,
                style: IconButton.styleFrom(
                  fixedSize: const Size(56, 56),
                  visualDensity: VisualDensity.standard,
                  backgroundColor: AppColors.surfaceContainerHigh,
                  foregroundColor: AppColors.textPrimary,
                ),
                icon: const Icon(Icons.filter_center_focus_rounded),
              ),
            ),
          if (!interactive)
            IgnorePointer(child: ExcludeSemantics(child: credit))
          else
            Semantics(
              link: true,
              child: InkWell(
                onTap: () async {
                  try {
                    await ref.read(linkOpenerProvider)(_attributionUri);
                  } catch (_) {
                    // The credit itself is on screen; its page is extra.
                  }
                },
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Align(
                    widthFactor: 1,
                    heightFactor: 1,
                    alignment: AlignmentDirectional.bottomEnd,
                    child: credit,
                  ),
                ),
              ),
            ),
          if (failed)
            Semantics(
              liveRegion: interactive,
              child: Container(
                width: double.infinity,
                color: AppColors.background,
                padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md, vertical: AppSpacing.xs),
                child: Row(children: <Widget>[
                  Expanded(
                    child: Text(
                      FamilyMap.tilesFailedMessage,
                      style: interactive ? context.textTheme.bodyMedium : small,
                    ),
                  ),
                  if (interactive) TextButton(onPressed: onRetry, child: const Text('Try again')),
                ]),
              ),
            ),
        ],
      ),
    );
  }
}
