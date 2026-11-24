import 'ocr_box.dart';

/// 웹 글자 인식(Tesseract)이 돌려준 낱말 하나 — [line] 은 같은 줄로 본 낱말끼리 같다.
class OcrWord {
  const OcrWord({
    required this.text,
    required this.confidence,
    required this.left,
    required this.top,
    required this.width,
    required this.height,
    required this.line,
  });

  final String text;

  /// 0~100.
  final double confidence;
  final double left;
  final double top;
  final double width;
  final double height;
  final int line;

  factory OcrWord.fromMap(Map<dynamic, dynamic> m) => OcrWord(
    text: '${m['text'] ?? ''}',
    confidence: (m['conf'] as num?)?.toDouble() ?? 0,
    left: (m['x'] as num).toDouble(),
    top: (m['y'] as num).toDouble(),
    width: (m['w'] as num).toDouble(),
    height: (m['h'] as num).toDouble(),
    line: (m['line'] as num?)?.toInt() ?? 0,
  );
}

final _hangul = RegExp(r'[가-힣]');

/// Tesseract 낱말을 앱의 글자 상자(ML Kit·Vision 의 줄 조각과 비슷한 크기)로 묶는다.
///
/// Tesseract 는 한글을 음절마다 낱말로 끊는 일이 많다("소 프 트 웨 어"). 같은 줄에서
/// 낱말 사이 간격이 글자 높이의 [joinGap] 배보다 좁으면 한 상자로 잇고, 넓으면(시간표의
/// 옆 칸, 영수증의 품목과 금액) 나눈다. 한글끼리 바짝 붙은 것은 띄우지 않고 잇는다.
/// 믿음도가 [minConfidence] 보다 낮은 낱말(격자선·얼룩을 글자로 읽은 것)은 버린다.
List<OcrBox> mergeOcrWords(
  Iterable<OcrWord> words, {
  double minConfidence = 30,
  double joinGap = 0.6,
}) {
  final byLine = <int, List<OcrWord>>{};
  for (final w in words) {
    final t = w.text.trim();
    if (t.isEmpty || w.confidence < minConfidence) continue;
    (byLine[w.line] ??= []).add(w);
  }
  final out = <OcrBox>[];
  for (final line in byLine.values) {
    line.sort((a, b) => a.left.compareTo(b.left));
    var text = StringBuffer(line.first.text.trim());
    var l = line.first.left, t = line.first.top;
    var r = line.first.left + line.first.width;
    var b = line.first.top + line.first.height;
    var lastText = line.first.text.trim();
    void flush() => out.add(OcrBox(text.toString(), l, t, r - l, b - t));
    for (final w in line.skip(1)) {
      final h = [w.height, b - t].reduce((x, y) => x > y ? x : y);
      final gap = w.left - r;
      final word = w.text.trim();
      if (gap <= h * joinGap) {
        // 한글끼리는 바짝 붙었거나, 한쪽이 음절 하나뿐이면(Tesseract 가 음절마다 끊은 것)
        // 띄우지 않는다 — '컴 퓨 터그래픽' → '컴퓨터그래픽'. 두 낱말 모두 여러 음절이면
        // 실제 띄어쓰기로 본다('담당 교수').
        final hangulPair =
            _hangul.hasMatch(lastText[lastText.length - 1]) &&
            _hangul.hasMatch(word[0]);
        final tight =
            hangulPair &&
            (gap <= h * 0.3 || lastText.length == 1 || word.length == 1);
        text.write(tight ? word : ' $word');
        r = [r, w.left + w.width].reduce((x, y) => x > y ? x : y);
        t = [t, w.top].reduce((x, y) => x < y ? x : y);
        b = [b, w.top + w.height].reduce((x, y) => x > y ? x : y);
      } else {
        flush();
        text = StringBuffer(word);
        l = w.left;
        t = w.top;
        r = w.left + w.width;
        b = w.top + w.height;
      }
      lastText = word;
    }
    flush();
  }
  return out;
}
