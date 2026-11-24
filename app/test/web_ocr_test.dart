// 웹 빌드의 사진 글자 인식(Tesseract.js) 결과 → 앱 글자 상자 → 시간표 해석.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/image_pixels.dart';
import 'package:daily_app/core/services/ocr_word_merge.dart';
import 'package:daily_app/core/services/web_ocr.dart';
import 'package:daily_app/features/calendar/data/timetable_grid.dart';
import 'package:flutter_test/flutter_test.dart';

OcrWord w(String t, double x, double y, {int line = 0, double conf = 90}) =>
    OcrWord(
      text: t,
      confidence: conf,
      left: x,
      top: y,
      width: 30.0 * t.length,
      height: 30,
      line: line,
    );

void main() {
  group('낱말 묶기', () {
    test('음절마다 끊긴 한글은 잇고, 옆 칸과는 나눈다', () {
      final boxes = mergeOcrWords([
        w('컴', 0, 0),
        w('퓨', 32, 0),
        w('터그래픽', 64, 0),
        // 옆 칸 — 간격이 글자 높이의 절반보다 넓다.
        w('컴퓨터그래픽', 210, 0),
      ]);
      expect(boxes.map((b) => b.text), ['컴퓨터그래픽', '컴퓨터그래픽']);
      expect(boxes.first.left, 0);
      expect(boxes.first.right, 184);
    });

    test('여러 음절 낱말 사이는 띄어 쓰고, 믿음도가 낮은 낱말은 버린다', () {
      final boxes = mergeOcrWords([
        w('담당', 0, 0),
        w('교수', 72, 0),
        w('~|', 140, 0, conf: 12),
        w('합계', 0, 50, line: 1),
        w('5,600원', 300, 50, line: 1),
      ]);
      expect(boxes.map((b) => b.text), ['담당 교수', '합계', '5,600원']);
    });
  });

  test('브라우저 인식 결과 JSON 을 읽는다', () {
    final r = WebOcrResult.fromJson({
      'text': '합계 5,600원',
      'words': [
        {'text': '합계', 'conf': 91, 'x': 1, 'y': 2, 'w': 3, 'h': 4, 'line': 0},
      ],
      'width': 750,
      'height': 1100,
    });
    expect(r.words.single.text, '합계');
    expect(r.words.single.height, 4);
    expect(r.width, 750);
  });

  testWidgets('시간표 사진의 Tesseract 결과로도 수업 7건의 요일·시각이 맞다', (tester) async {
    final fixture =
        jsonDecode(
              File(
                '../docs/experiments/photo/timetable_tesseract_2026-11-24.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final words = [
      for (final m in fixture['words'] as List) OcrWord.fromMap(m as Map),
    ];
    final expected =
        (jsonDecode(
                  File(
                    '../docs/experiments/photo/timetable_vision_2026-10-02.json',
                  ).readAsStringSync(),
                )
                as Map<String, dynamic>)['expected']
            as List;
    final bytes = File(
      '../docs/experiments/fixtures/timetable_grid_sample.jpg',
    ).readAsBytesSync();
    final decoded = (await tester.runAsync(() => decodeRgba(bytes)))!;
    final r = parseTimetable(
      scaleBoxes(mergeOcrWords(words), decoded.scale),
      cellSpan: cellSpanFrom(decoded.pixels),
    );
    expect(r.isGrid, isTrue);
    // 요일·시작·끝은 기기 OCR(Vision)과 같다.
    expect(
      r.entries.map((e) => '${e.weekday} ${e.start}~${e.end}'),
      [for (final e in expected) '$e'.split(' ').take(2).join(' ')],
    );
    // 과목명은 Tesseract 가 틀리는 글자가 있다 — 7건 중 5건 이상이 정확히 같다.
    final titles = expected.map((e) => '$e'.split(' ').skip(2).join(' '));
    final same = [
      for (final (i, e) in r.entries.indexed)
        if (e.title.replaceAll(' ', '') == titles.elementAt(i)) e,
    ];
    expect(same.length, greaterThanOrEqualTo(5));
  });
}
