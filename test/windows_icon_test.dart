import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';

class _IcoEntry {
  _IcoEntry({
    required this.width,
    required this.height,
    required this.bitCount,
    required this.bytesInRes,
    required this.imageOffset,
  });

  final int width;
  final int height;
  final int bitCount;
  final int bytesInRes;
  final int imageOffset;
}

Uint8List _readIco(String path) {
  final file = File(path);
  expect(file.existsSync(), isTrue, reason: '$path should exist');
  return file.readAsBytesSync();
}

int _u16(Uint8List bytes, int offset) {
  return bytes[offset] | (bytes[offset + 1] << 8);
}

int _u32(Uint8List bytes, int offset) {
  return bytes[offset] |
      (bytes[offset + 1] << 8) |
      (bytes[offset + 2] << 16) |
      (bytes[offset + 3] << 24);
}

int _beU32(Uint8List bytes, int offset) {
  return (bytes[offset] << 24) |
      (bytes[offset + 1] << 16) |
      (bytes[offset + 2] << 8) |
      bytes[offset + 3];
}

List<_IcoEntry> _parseIcoEntries(Uint8List bytes) {
  expect(bytes.length, greaterThanOrEqualTo(6));
  expect(_u16(bytes, 0), 0, reason: 'ICONDIR reserved field');
  expect(_u16(bytes, 2), 1, reason: 'ICONDIR type must be 1 (icon)');
  final count = _u16(bytes, 4);
  expect(bytes.length, greaterThanOrEqualTo(6 + 16 * count));
  final entries = <_IcoEntry>[];
  for (var i = 0; i < count; i++) {
    final base = 6 + 16 * i;
    final rawWidth = bytes[base];
    final rawHeight = bytes[base + 1];
    entries.add(
      _IcoEntry(
        width: rawWidth == 0 ? 256 : rawWidth,
        height: rawHeight == 0 ? 256 : rawHeight,
        bitCount: _u16(bytes, base + 6),
        bytesInRes: _u32(bytes, base + 8),
        imageOffset: _u32(bytes, base + 12),
      ),
    );
  }
  return entries;
}

void main() {
  const icoPath = 'windows/runner/resources/app_icon.ico';
  const assetPath = 'assets/branding/anime_library_icon.png';

  test('Windows app icon contains every required resolution as RGBA PNG', () {
    final bytes = _readIco(icoPath);
    final entries = _parseIcoEntries(bytes);

    expect(entries.map((entry) => entry.width).toList(), [
      16,
      20,
      24,
      32,
      40,
      48,
      64,
      128,
      256,
    ]);
    expect(entries.map((entry) => entry.height).toList(), [
      16,
      20,
      24,
      32,
      40,
      48,
      64,
      128,
      256,
    ]);

    const pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
    for (final entry in entries) {
      expect(entry.bitCount, 32, reason: '${entry.width}px must be 32bpp');
      expect(
        entry.imageOffset + entry.bytesInRes,
        lessThanOrEqualTo(bytes.length),
        reason: '${entry.width}px payload must fit inside the file',
      );
      for (var i = 0; i < pngSignature.length; i++) {
        expect(
          bytes[entry.imageOffset + i],
          pngSignature[i],
          reason: '${entry.width}px payload must be an embedded PNG',
        );
      }
      // The PNG IHDR stores the real pixel dimensions; they must match the
      // directory entry and confirm a square image.
      expect(bytes[entry.imageOffset + 12], 0x49); // 'I'
      expect(bytes[entry.imageOffset + 13], 0x48); // 'H'
      expect(bytes[entry.imageOffset + 14], 0x44); // 'D'
      expect(bytes[entry.imageOffset + 15], 0x52); // 'R'
      expect(_beU32(bytes, entry.imageOffset + 16), entry.width);
      expect(_beU32(bytes, entry.imageOffset + 20), entry.height);
      // PNG colour type 6 (RGBA) with 8 bits per channel at IHDR+8..+9.
      expect(bytes[entry.imageOffset + 24], 8);
      expect(bytes[entry.imageOffset + 25], 6);
    }

    // Entries are stored back to back without overlapping payloads.
    for (var i = 0; i < entries.length; i++) {
      for (var j = i + 1; j < entries.length; j++) {
        final a = entries[i];
        final b = entries[j];
        final overlap =
            a.imageOffset < b.imageOffset + b.bytesInRes &&
            b.imageOffset < a.imageOffset + a.bytesInRes;
        expect(overlap, isFalse);
      }
    }
  });

  test(
    'Windows runner references the generated icon and source asset exists',
    () {
      final runnerRc = File('windows/runner/Runner.rc').readAsStringSync();
      expect(runnerRc, contains('IDI_APP_ICON'));
      expect(runnerRc, contains('resources\\\\app_icon.ico'));

      final asset = File(assetPath);
      expect(asset.existsSync(), isTrue);
      expect(asset.lengthSync(), greaterThan(0));
      final assetBytes = asset.readAsBytesSync();
      // Source asset is a PNG with RGBA colour type.
      const pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];
      for (var i = 0; i < pngSignature.length; i++) {
        expect(assetBytes[i], pngSignature[i]);
      }
      expect(assetBytes[25], 6);
    },
  );

  testWidgets('icon frames keep transparent corners and visible content', (
    tester,
  ) async {
    final bytes = _readIco(icoPath);
    final entries = _parseIcoEntries(bytes);
    await tester.runAsync(() async {
      for (final entry in entries) {
        final payload = Uint8List.sublistView(
          bytes,
          entry.imageOffset,
          entry.imageOffset + entry.bytesInRes,
        );
        final codec = await ui.instantiateImageCodec(payload);
        final frame = await codec.getNextFrame();
        final image = frame.image;
        expect(image.width, entry.width);
        expect(image.height, entry.height);
        final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
        expect(data, isNotNull);
        final rgba = data!.buffer.asUint8List();
        int alphaAt(int x, int y) => rgba[(y * entry.width + x) * 4 + 3];

        // Transparent corners (the artwork must not sit on an opaque square).
        expect(alphaAt(0, 0), 0, reason: '${entry.width}px top-left');
        expect(alphaAt(entry.width - 1, 0), 0);
        expect(alphaAt(0, entry.height - 1), 0);
        expect(alphaAt(entry.width - 1, entry.height - 1), 0);

        // The visible artwork must fill a sensible portion of the frame, not
        // collapse into a tiny speck at small taskbar sizes.
        var minX = entry.width;
        var maxX = -1;
        var minY = entry.height;
        var maxY = -1;
        for (var y = 0; y < entry.height; y++) {
          for (var x = 0; x < entry.width; x++) {
            if (alphaAt(x, y) < 24) {
              continue;
            }
            if (x < minX) minX = x;
            if (x > maxX) maxX = x;
            if (y < minY) minY = y;
            if (y > maxY) maxY = y;
          }
        }
        expect(maxX, greaterThanOrEqualTo(minX), reason: '${entry.width}px');
        expect(maxY, greaterThanOrEqualTo(minY), reason: '${entry.width}px');
        final contentWidth = maxX - minX + 1;
        final contentHeight = maxY - minY + 1;
        final widthFraction = contentWidth / entry.width;
        final heightFraction = contentHeight / entry.height;
        expect(
          widthFraction,
          inInclusiveRange(0.6, 1.0),
          reason: '${entry.width}px content width fraction',
        );
        expect(
          heightFraction,
          inInclusiveRange(0.6, 1.0),
          reason: '${entry.width}px content height fraction',
        );
        // Content is centred (within a pixel of rounding).
        expect(
          (minX + maxX) / 2,
          closeTo((entry.width - 1) / 2, 1.5),
          reason: '${entry.width}px horizontal centring',
        );
        image.dispose();
        codec.dispose();
      }
    });
  });
}
