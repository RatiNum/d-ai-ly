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

/// 좌표를 [s] 배 한다 — OCR 좌표(원본 픽셀 또는 0~1 정규화)를 디코드한 픽셀 좌표에 맞춘다.
List<OcrBox> scaleBoxes(Iterable<OcrBox> boxes, double sx, [double? sy]) => [
  for (final b in boxes)
    OcrBox(
      b.text,
      b.left * sx,
      b.top * (sy ?? sx),
      b.width * sx,
      b.height * (sy ?? sx),
    ),
];

/// 상자들을 읽는 순서(위→아래, 같은 줄이면 왼쪽→오른쪽)의 줄 텍스트로.
/// 같은 줄 판정은 세로 중심 차이가 글자 높이 절반 이내.
String linesText(Iterable<OcrBox> boxes) {
  final sorted = [...boxes]..sort((a, b) => a.cy.compareTo(b.cy));
  final lines = <List<OcrBox>>[];
  for (final b in sorted) {
    if (lines.isNotEmpty &&
        (b.cy - lines.last.first.cy).abs() <= lines.last.first.height / 2) {
      lines.last.add(b);
    } else {
      lines.add([b]);
    }
  }
  return [
    for (final l in lines)
      ((l..sort((a, b) => a.left.compareTo(b.left)))
          .map((b) => b.text.trim())
          .join(' ')),
  ].join('\n');
}
