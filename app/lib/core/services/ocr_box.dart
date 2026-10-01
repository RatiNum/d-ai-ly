/// OCR 글자 상자 — 영수증·시간표 캡처가 공유하는 좌표 모델.
library;

/// OCR 이 돌려준 글자 상자 한 개. 좌표는 왼쪽 위 원점, 단위는 무엇이든 같기만 하면
/// 된다(픽셀이든 0~1 정규화든 — 해석기는 상대 거리만 쓴다).
class OcrBox {
  const OcrBox(this.text, this.left, this.top, this.width, this.height);

  final String text;
  final double left;
  final double top;
  final double width;
  final double height;

  double get right => left + width;
  double get bottom => top + height;
  double get cx => left + width / 2;
  double get cy => top + height / 2;

  /// macOS Vision 채널의 `{text, x, y, w, h}` 맵에서.
  factory OcrBox.fromMap(Map<dynamic, dynamic> m) => OcrBox(
    '${m['text'] ?? ''}',
    (m['x'] as num).toDouble(),
    (m['y'] as num).toDouble(),
    (m['w'] as num).toDouble(),
    (m['h'] as num).toDouble(),
  );

  @override
  String toString() => 'OcrBox($text @ $left,$top ${width}x$height)';
}
