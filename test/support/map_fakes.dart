import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:guardian/features/location/presentation/family_map.dart';

/// Map tiles without a network: blank pictures, or failures with [failing].
/// Records which tiles were asked for.
class FakeTiles {
  final List<TileCoordinates> requested = <TileCoordinates>[];

  /// The headers each map would send.
  final List<Map<String, String>> headers = <Map<String, String>>[];
  bool failing = false;

  Override get override =>
      mapTileProviderFactoryProvider.overrideWithValue(() => _FakeTileProvider(this));
}

class _FakeTileProvider extends TileProvider {
  _FakeTileProvider(this.tiles) {
    tiles.headers.add(headers);
  }

  final FakeTiles tiles;

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    tiles.requested.add(coordinates);
    return _FakeTile(tiles.failing);
  }
}

class _FakeTile extends ImageProvider<_FakeTile> {
  const _FakeTile(this.fails);

  final bool fails;

  @override
  Future<_FakeTile> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_FakeTile>(this);

  @override
  ImageStreamCompleter loadImage(_FakeTile key, ImageDecoderCallback decode) {
    if (fails) return OneFrameImageStreamCompleter(Future<ImageInfo>.error('offline'));
    final ui.PictureRecorder recorder = ui.PictureRecorder();
    Canvas(recorder).drawColor(const Color(0xFFF2EFE9), BlendMode.src);
    return OneFrameImageStreamCompleter(
      SynchronousFuture<ImageInfo>(ImageInfo(image: recorder.endRecording().toImageSync(256, 256))),
    );
  }
}
