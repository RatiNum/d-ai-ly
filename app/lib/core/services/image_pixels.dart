/// 사진 → RGBA 픽셀(왼쪽 위 원점). 시간표 칸의 색 범위를 읽는 데 쓴다.
library;

import 'dart:typed_data';
import 'dart:ui' as ui;

/// 사진 픽셀 — RGBA 8비트, 왼쪽 위 원점. 칸 색으로 끝 시각을 찾는 데만 쓴다.
class RgbaPixels {
  const RgbaPixels(this.width, this.height, this.bytes);

  final int width;
  final int height;
  final Uint8List bytes;

  /// (r, g, b). 범위 밖이면 null.
  (int, int, int)? at(int x, int y) {
    if (x < 0 || y < 0 || x >= width || y >= height) return null;
    final i = (y * width + x) * 4;
    return (bytes[i], bytes[i + 1], bytes[i + 2]);
  }
}

/// 이미지 바이트를 디코드한다. 긴 변이 [maxSide] 를 넘으면 줄인다(1200만 화소
/// 사진을 그대로 풀면 RGBA 로 48MB 다). [scale] 은 원본 좌표 → 디코드 좌표 배율이다.
Future<
  ({RgbaPixels pixels, double scale, int originalWidth, int originalHeight})
>
decodeRgba(Uint8List encoded, {int maxSide = 1600}) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(encoded);
  final desc = await ui.ImageDescriptor.encoded(buffer);
  final w = desc.width, h = desc.height;
  final longer = w > h ? w : h;
  final scale = longer > maxSide ? maxSide / longer : 1.0;
  final codec = await desc.instantiateCodec(
    targetWidth: (w * scale).round(),
    targetHeight: (h * scale).round(),
  );
  final frame = await codec.getNextFrame();
  final img = frame.image;
  final data = await img.toByteData(format: ui.ImageByteFormat.rawRgba);
  final px = RgbaPixels(img.width, img.height, data!.buffer.asUint8List());
  img.dispose();
  codec.dispose();
  desc.dispose();
  buffer.dispose();
  return (pixels: px, scale: scale, originalWidth: w, originalHeight: h);
}
