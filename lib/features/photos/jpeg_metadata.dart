import 'dart:typed_data';

/// Removes everything a camera embeds in a JPEG besides the picture: EXIF
/// (which can hold the exact GPS position), XMP, IPTC and comments. Only the
/// orientation is kept, so the photo isn't shown sideways.
///
/// Returns null when [jpeg] isn't a well-formed JPEG: a photo whose metadata
/// can't be removed is never sent.
Uint8List? stripJpegMetadata(Uint8List jpeg) {
  if (jpeg.length < 4 || jpeg[0] != 0xFF || jpeg[1] != 0xD8) return null;
  final BytesBuilder kept = BytesBuilder(copy: false);
  int? orientation;
  int i = 2;
  while (true) {
    if (i + 4 > jpeg.length || jpeg[i] != 0xFF) return null;
    final int marker = jpeg[i + 1];
    if (marker == 0xFF) {
      i++; // Padding between segments.
      continue;
    }
    final int length = (jpeg[i + 2] << 8) | jpeg[i + 3];
    if (length < 2 || i + 2 + length > jpeg.length) return null;
    final Uint8List segment = Uint8List.sublistView(jpeg, i, i + 2 + length);
    if (marker == 0xE1) orientation ??= _orientation(segment);
    if (_isPicture(marker, segment)) kept.add(segment);
    i += 2 + length;
    if (marker == 0xDA) break; // Start of scan: the rest is the picture.
  }
  final int end = _endOfImage(jpeg, i);
  if (end < 0) return null;
  kept.add(Uint8List.sublistView(jpeg, i, end));

  return (BytesBuilder(copy: false)
        ..add(const <int>[0xFF, 0xD8])
        ..add(orientation == null || orientation == 1 ? const <int>[] : _orientationSegment(orientation))
        ..add(kept.takeBytes()))
      .takeBytes();
}

/// Only what is needed to draw the picture. An allow-list: anything unknown
/// is left out, not passed on.
bool _isPicture(int marker, Uint8List segment) => switch (marker) {
      0xE0 => _startsWith(segment, 4, 'JFIF'),
      0xE2 => _startsWith(segment, 4, 'ICC_PROFILE'),
      0xEE => _startsWith(segment, 4, 'Adobe'),
      // Frames, Huffman and quantisation tables, restart interval, scan.
      >= 0xC0 && <= 0xCF || 0xDB || 0xDD || 0xDA => !_startsWith(segment, 4, 'Exif'),
      _ => false,
    };

/// Just past the EOI marker, so nothing appended after the picture (motion
/// photos, vendor trailers) is kept. -1 when there is none.
int _endOfImage(Uint8List jpeg, int from) {
  for (int i = from; i + 1 < jpeg.length; i++) {
    // In picture data 0xFF is always followed by 0x00, so this is a marker.
    if (jpeg[i] == 0xFF && jpeg[i + 1] == 0xD9) return i + 2;
  }
  return -1;
}

bool _startsWith(Uint8List data, int offset, String text) {
  if (offset + text.length > data.length) return false;
  for (int i = 0; i < text.length; i++) {
    if (data[offset + i] != text.codeUnitAt(i)) return false;
  }
  return true;
}

int? _orientation(Uint8List segment) {
  const int tiff = 10; // marker(2) length(2) "Exif\0\0"(6)
  if (!_startsWith(segment, 4, 'Exif') || segment.length < tiff + 8) return null;
  final ByteData data = ByteData.sublistView(segment, tiff);
  final Endian endian = data.getUint8(0) == 0x49 ? Endian.little : Endian.big;
  final int ifd = data.getUint32(4, endian);
  if (ifd + 2 > data.lengthInBytes) return null;
  final int entries = data.getUint16(ifd, endian);
  for (int n = 0; n < entries; n++) {
    final int entry = ifd + 2 + n * 12;
    if (entry + 12 > data.lengthInBytes) return null;
    if (data.getUint16(entry, endian) == 0x0112) {
      final int value = data.getUint16(entry + 8, endian);
      return value >= 1 && value <= 8 ? value : null;
    }
  }
  return null;
}

/// A minimal EXIF segment holding only the orientation tag.
List<int> _orientationSegment(int orientation) => <int>[
      0xFF, 0xE1, 0x00, 0x22, // APP1, 34 bytes
      0x45, 0x78, 0x69, 0x66, 0x00, 0x00, // "Exif"
      0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // big-endian TIFF
      0x00, 0x01, // one entry
      0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, 0x00, orientation, 0x00, 0x00,
      0x00, 0x00, 0x00, 0x00, // no further directory
    ];
