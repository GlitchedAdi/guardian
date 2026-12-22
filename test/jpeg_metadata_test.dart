import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:guardian/features/photos/jpeg_metadata.dart';
import 'package:guardian/features/photos/photos.dart';

List<int> _segment(int marker, List<int> body) =>
    <int>[0xFF, marker, (body.length + 2) >> 8, (body.length + 2) & 0xFF, ...body];

/// EXIF with an orientation, a GPS pointer and a recognisable secret.
List<int> _exif({required bool little, int orientation = 6}) {
  List<int> u16(int v) => little ? <int>[v & 0xFF, v >> 8] : <int>[v >> 8, v & 0xFF];
  List<int> u32(int v) => little ? <int>[...u16(v & 0xFFFF), ...u16(v >> 16)] : <int>[...u16(v >> 16), ...u16(v & 0xFFFF)];
  return _segment(0xE1, <int>[
    ...ascii.encode('Exif'), 0, 0,
    ...ascii.encode(little ? 'II' : 'MM'), ...u16(42), ...u32(8),
    ...u16(2),
    ...u16(0x0112), ...u16(3), ...u32(1), ...u16(orientation), 0, 0,
    ...u16(0x8825), ...u16(4), ...u32(1), ...u32(38),
    ...u32(0),
    ...ascii.encode('GPS-12.9716N-77.5946E'),
  ]);
}

const List<int> _picture = <int>[0x12, 0xFF, 0x00, 0x34, 0x56];

Uint8List _jpeg(List<List<int>> segments, {List<int> trailer = const <int>[]}) => Uint8List.fromList(<int>[
      0xFF, 0xD8,
      ..._segment(0xE0, ascii.encode('JFIF\u0000')),
      for (final List<int> s in segments) ...s,
      ..._segment(0xDB, List<int>.filled(64, 1)),
      ..._segment(0xDA, <int>[1, 2, 3]),
      ..._picture, 0xFF, 0xD9,
      ...trailer,
    ]);

bool _contains(Uint8List data, String text) => latin1.decode(data).contains(text);

void main() {
  for (final bool little in <bool>[true, false]) {
    test('removes GPS and keeps orientation (${little ? 'little' : 'big'}-endian)', () {
      final Uint8List clean = stripJpegMetadata(_jpeg(<List<int>>[_exif(little: little)]))!;
      expect(_contains(clean, 'GPS'), isFalse);
      // SOI, then a minimal EXIF whose only entry is orientation 6.
      expect(clean.sublist(0, 4), <int>[0xFF, 0xD8, 0xFF, 0xE1]);
      expect(clean.sublist(30, 34), <int>[0, 6, 0, 0]);
      expect((clean[4] << 8) | clean[5], 34);
      expect(clean.sublist(2 + 2 + 34, 2 + 2 + 34 + 2), <int>[0xFF, 0xE0], reason: 'length field is right');
    });
  }

  test('removes XMP, IPTC, comments and anything after the picture', () {
    final Uint8List clean = stripJpegMetadata(_jpeg(
      <List<int>>[
        _segment(0xE1, ascii.encode('http://ns.adobe.com/xap/1.0/ SECRET')),
        _segment(0xED, ascii.encode('Photoshop SECRET')),
        _segment(0xFE, ascii.encode('comment SECRET')),
        _segment(0xE2, ascii.encode('MPF SECRET')),
        _segment(0xE2, ascii.encode('ICC_PROFILE kept')),
      ],
      trailer: ascii.encode('MotionPhoto SECRET'),
    ))!;
    expect(_contains(clean, 'SECRET'), isFalse);
    expect(_contains(clean, 'ICC_PROFILE kept'), isTrue);
    expect(clean.sublist(clean.length - 7), <int>[..._picture, 0xFF, 0xD9]);
  });

  test('a cleaned photo is unchanged by cleaning it again', () {
    final Uint8List once = stripJpegMetadata(_jpeg(<List<int>>[_exif(little: true)]))!;
    expect(stripJpegMetadata(once), once);
  });

  test('anything that is not a whole JPEG is refused, not sent as is', () {
    final Uint8List good = _jpeg(<List<int>>[_exif(little: true)]);
    expect(stripJpegMetadata(Uint8List(0)), isNull);
    expect(stripJpegMetadata(Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47, 0, 0])), isNull);
    for (int cut = 0; cut < good.length; cut++) {
      expect(stripJpegMetadata(Uint8List.sublistView(good, 0, cut)), isNull, reason: 'cut at $cut');
    }
    expect(() => preparePhoto(Uint8List(10)), throwsA(isA<PhotoException>()));
  });

  test('stress: 20000 corrupted files never crash or keep metadata', () {
    final Random random = Random(7);
    final Uint8List good = _jpeg(<List<int>>[_exif(little: true)]);
    for (int n = 0; n < 20000; n++) {
      final Uint8List bad = Uint8List.fromList(good);
      // Corrupt the headers only; the position text itself stays intact.
      for (int k = 0; k < 1 + random.nextInt(4); k++) {
        bad[random.nextInt(60)] = random.nextInt(256);
      }
      final Uint8List? clean = stripJpegMetadata(bad);
      if (clean == null) continue;
      // Every segment left is one a picture needs; the only APP1 is ours.
      for (int i = 2; clean[i + 1] != 0xDA; i += 2 + ((clean[i + 2] << 8) | clean[i + 3])) {
        final int marker = clean[i + 1];
        expect(marker == 0xE1 ? clean[i + 3] : 34, 34, reason: 'run $n');
        expect(marker == 0xFE || (marker > 0xE2 && marker != 0xEE), isFalse, reason: 'run $n');
      }
    }
  });

  test('a photo over the limit is refused', () {
    final Uint8List big = _jpeg(<List<int>>[
      for (int i = 0; i < 12; i++) _segment(0xDB, List<int>.filled(65000, 0)),
    ]);
    expect(
      () => preparePhoto(big),
      throwsA(isA<PhotoException>().having((PhotoException e) => e.problem, 'problem', PhotoProblem.tooLarge)),
    );
  });
}
