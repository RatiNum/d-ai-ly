// 시간표 사진 → 일정: 실제 OCR(macOS Vision)로 fixture 를 읽어 격자 해석까지 돈다.
//
// 단위 테스트(test/timetable_grid_test.dart)는 이미지에서 잰 상자 좌표를 쓴다. 이
// 테스트는 그 좌표를 실제 Vision 이 주는 값으로 바꿔, 붙은 줄·오독·좌표 어긋남이 있어도
// 같은 결과가 나오는지 본다. 결과는 JSON 으로 남겨 차이를 사람이 볼 수 있게 한다.
//
// 실행(맥). 앱은 샌드박스라 저장소 경로를 못 읽으므로 사진을 컨테이너 tmp 로 복사한다:
//   C=~/Library/Containers/com.ratinum.daily/Data/tmp
//   cp ../docs/experiments/fixtures/timetable_grid_sample.jpg $C/
//   flutter test integration_test/timetable_ocr_test.dart -d macos \
//     --dart-define=TIMETABLE_IMAGE=$C/timetable_grid_sample.jpg \
//     --dart-define=TIMETABLE_OUT=$C/timetable_ocr.json
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/image_pixels.dart';
import 'package:daily_app/features/calendar/data/timetable_grid.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

const _image = String.fromEnvironment('TIMETABLE_IMAGE');
const _out = String.fromEnvironment(
  'TIMETABLE_OUT',
  defaultValue: '/tmp/timetable_ocr.json',
);

/// fixtures/README.md 의 기대값(화·수·목 같은 수업은 요일마다 한 건).
const _expected = [
  '1 10:00~12:00 소프트웨어공학',
  '1 18:00~21:00 AIML응용프로젝트1',
  '2 11:00~12:00 컴퓨터그래픽스와메타버스',
  '3 10:00~11:00 소프트웨어공학',
  '3 11:00~12:00 컴퓨터그래픽스와메타버스',
  '4 11:00~12:00 컴퓨터그래픽스와메타버스',
  '5 14:00~17:00 정보보안',
];

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Vision 상자 + 사진 색 → 기대 수업 7건, 시간 없는 수업 1건', (tester) async {
    expect(_image, isNotEmpty, reason: '--dart-define=TIMETABLE_IMAGE=<절대 경로>');
    final raw = await const MethodChannel(
      'daily/vision_ocr',
    ).invokeListMethod<Map<dynamic, dynamic>>('recognizeBoxes', _image);
    final decoded = await decodeRgba(File(_image).readAsBytesSync());
    final px = decoded.pixels;
    final boxes = scaleBoxes(
      [for (final m in raw ?? const []) OcrBox.fromMap(m)],
      px.width.toDouble(),
      px.height.toDouble(),
    );
    final r = parseTimetable(boxes, cellBottom: cellBottomFrom(px));
    final got = [
      for (final e in r.entries) '${e.weekday} ${e.start}~${e.end} ${e.title}',
    ];
    File(_out).writeAsStringSync(
      const JsonEncoder.withIndent(' ').convert({
        'boxes': [
          for (final b in boxes)
            {
              'text': b.text,
              'x': b.left,
              'y': b.top,
              'w': b.width,
              'h': b.height,
            },
        ],
        'entries': [
          for (final e in r.entries)
            {
              'weekday': e.weekday,
              'start': e.start,
              'end': e.end,
              'title': e.title,
              'detail': e.detail,
            },
        ],
        'untimed': r.untimed,
        'expected': _expected,
      }),
    );
    // ignore: avoid_print
    print('timetable entries:\n${got.join('\n')}\nuntimed: ${r.untimed}');
    expect(r.isGrid, isTrue);
    expect(got, _expected);
    expect(r.untimed, contains('협상의기술'));
  });
}
