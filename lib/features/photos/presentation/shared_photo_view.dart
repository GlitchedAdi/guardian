import 'package:flutter/material.dart';

import '../../../core/theme/theme.dart';
import '../../../core/widgets/widgets.dart';
import '../photos.dart';

/// A shared photo at its own shape, at most [maxHeight] tall. Tapping it grows
/// it to the whole screen, where it can be zoomed.
class SharedPhotoView extends StatefulWidget {
  const SharedPhotoView({super.key, required this.photo, required this.label, this.maxHeight = 420});

  final SharedPhoto photo;

  /// For screen readers: whose photo, and when.
  final String label;
  final double maxHeight;

  /// As tall as the window allows while [rest], everything else that has to
  /// stay on screen with the photo, keeps its room.
  static double heightLeft(BuildContext context, {required double rest}) {
    // Asked of the window: a page has already taken the status bar away.
    final double bar = MediaQueryData.fromView(View.of(context)).padding.top;
    return (MediaQuery.sizeOf(context).height - bar - rest).clamp(160, 420);
  }

  static Widget _image(SharedPhoto photo, String label, {ImageFrameBuilder? frameBuilder}) => Image.memory(
        photo.bytes,
        fit: BoxFit.contain,
        semanticLabel: label,
        gaplessPlayback: true,
        // Decoding is bounded whatever the file claims its size is.
        cacheWidth: 1280,
        frameBuilder: frameBuilder,
        errorBuilder: (BuildContext context, _, _) => Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text(
            'This photo can\'t be shown.',
            style: context.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
          ),
        ),
      );

  @override
  State<SharedPhotoView> createState() => _SharedPhotoViewState();
}

class _SharedPhotoViewState extends State<SharedPhotoView> {
  /// Its own: the same photo may be on several pages at once.
  final Object _hero = Object();
  Route<void>? _full;

  Future<void> _open() async {
    final Route<void> route = PageRouteBuilder<void>(
      transitionDuration: AppMotion.of(context, AppMotion.emphasized),
      reverseTransitionDuration: AppMotion.of(context, AppMotion.emphasizedExit),
      pageBuilder: (_, _, _) => _FullPhoto(photo: widget.photo, label: widget.label, hero: _hero),
      transitionsBuilder: (_, Animation<double> animation, _, Widget child) =>
          FadeTransition(opacity: animation, child: child),
    );
    _full = route;
    await Navigator.of(context).push(route);
    if (_full == route) _full = null;
  }

  /// A photo that was taken back or replaced doesn't stay on screen.
  void _closeFull() {
    final Route<void>? route = _full;
    _full = null;
    if (route == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (route.isActive) route.navigator?.removeRoute(route);
    });
  }

  @override
  void didUpdateWidget(SharedPhotoView old) {
    super.didUpdateWidget(old);
    if (old.photo.takenAt != widget.photo.takenAt) _closeFull();
  }

  @override
  void dispose() {
    _closeFull();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: widget.maxHeight),
        child: SharedPhotoView._image(
          widget.photo,
          widget.label,
          // Only a photo that can be shown opens.
          frameBuilder: (BuildContext context, Widget image, int? frame, _) => frame == null
              ? image
              : MergeSemantics(
                  child: Semantics(
                    button: true,
                    onTapHint: 'see it larger',
                    child: FocusRing(
                      borderRadius: AppBorderRadius.card,
                      child: Stack(
                        children: <Widget>[
                          Hero(
                            tag: _hero,
                            child: ClipRRect(borderRadius: AppBorderRadius.card, child: image),
                          ),
                          Positioned.fill(
                            child: Material(
                              type: MaterialType.transparency,
                              child: InkWell(borderRadius: AppBorderRadius.card, onTap: _open),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _FullPhoto extends StatelessWidget {
  const _FullPhoto({required this.photo, required this.label, required this.hero});

  final SharedPhoto photo;
  final String label;
  final Object hero;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          InteractiveViewer(
            maxScale: 5,
            child: Center(child: Hero(tag: hero, child: SharedPhotoView._image(photo, label))),
          ),
          SafeArea(
            child: Align(
              alignment: AlignmentDirectional.topStart,
              child: Padding(
                padding: AppSpacing.md.allInsets,
                child: IconButton(
                  tooltip: 'Close photo',
                  onPressed: () => Navigator.of(context).maybePop(),
                  iconSize: 24,
                  style: IconButton.styleFrom(
                    fixedSize: const Size(52, 52),
                    visualDensity: VisualDensity.standard,
                    backgroundColor: AppColors.surfaceContainerHigh,
                    foregroundColor: AppColors.textPrimary,
                  ),
                  icon: const Icon(Icons.arrow_back_rounded),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
