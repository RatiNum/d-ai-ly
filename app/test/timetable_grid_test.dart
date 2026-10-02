// 시간표 사진 → 매주 반복 일정: OCR 상자 좌표로 격자를 해석한다(기능 A 1단계).
import 'dart:io';
import 'dart:typed_data';

import 'package:daily_app/core/services/image_pixels.dart';
import 'package:daily_app/features/calendar/data/timetable_grid.dart';
import 'package:flutter_test/flutter_test.dart';

/// 에브리타임식 시간표를 흉내 낸 상자 묶음.
/// 열 중심 x = 100 + 80*i (월~금), 머리글 y = 10, 1시간 = 60px, 9시 눈금 중심 y = 50.
List<OcrBox> _everytime({List<String> days = const ['월', '화', '수', '목', '금']}) {
  OcrBox at(String t, double cx, double top, {double w = 40, double h = 12}) =>
      OcrBox(t, cx - w / 2, top, w, h);
  final boxes = <OcrBox>[
    for (var i = 0; i < days.length; i++) at(days[i], 100 + 80.0 * i, 10),
    // 왼쪽 눈금 9 … 12, 1 … 5 (오후는 1부터 다시)
    for (var k = 0; k < 9; k++)
      at('${k < 4 ? 9 + k : k - 3}', 30, 44 + 60.0 * k, w: 16),
    // 월 9:00 자료구조 / 공학관 301 (두 줄 칸, 칸 위 여백 4px)
    at('자료구조', 100, 54), at('공학관 301', 100, 68),
    // 화 10:30 운영체제
    at('운영체제', 180, 54 + 90),
    // 수 13:00 데이터베이스 / 김교수
    at('데이터베이스', 260, 54 + 240), at('김교수', 260, 54 + 254),
    // 금 16:00 캡스톤
    at('캡스톤', 420, 54 + 420),
  ];
  return boxes;
}

void main() {
  fixtureTests();
  group('weekdayOfHeader', () {
    test('한글·영문·괄호 표기', () {
      expect(weekdayOfHeader('월'), 1);
      expect(weekdayOfHeader('화요일'), 2);
      expect(weekdayOfHeader('(수)'), 3);
      expect(weekdayOfHeader('THU'), 4);
      expect(weekdayOfHeader('Friday'), 5);
      expect(weekdayOfHeader('일'), 7);
      expect(weekdayOfHeader('월세'), isNull);
      expect(weekdayOfHeader('자료구조'), isNull);
    });
  });

  group('parseTimetable', () {
    test('요일 열·시간 눈금·두 줄 칸·오후 전환을 읽는다', () {
      final r = parseTimetable(_everytime());
      expect(r.isGrid, isTrue);
      expect(r.entries, [
        const TimetableEntry(
          title: '자료구조',
          weekday: 1,
          start: '09:00',
          detail: '공학관 301',
        ),
        const TimetableEntry(title: '운영체제', weekday: 2, start: '10:30'),
        const TimetableEntry(
          title: '데이터베이스',
          weekday: 3,
          start: '13:00',
          detail: '김교수',
        ),
        const TimetableEntry(title: '캡스톤', weekday: 5, start: '16:00'),
      ]);
    });

    test('영문 머리글·HH:MM 눈금도 같다', () {
      final boxes = _everytime(days: const ['MON', 'TUE', 'WED', 'THU', 'FRI'])
          .map((b) {
            final n = int.tryParse(b.text);
            if (n == null || b.cx > 60) return b;
            final h = n < 9 ? n + 12 : n;
            return OcrBox('$h:00', b.left, b.top, b.width, b.height);
          })
          .toList();
      final r = parseTimetable(boxes);
      expect(r.isGrid, isTrue);
      expect(r.entries.map((e) => '${e.weekday} ${e.start} ${e.title}'), [
        '1 09:00 자료구조',
        '2 10:30 운영체제',
        '3 13:00 데이터베이스',
        '5 16:00 캡스톤',
      ]);
    });

    test('사진이 조금 기울거나 배율이 달라도(정규화 좌표) 같은 결과', () {
      final scaled = _everytime()
          .map(
            (b) => OcrBox(
              b.text,
              b.left / 500,
              b.top / 600,
              b.width / 500,
              b.height / 600,
            ),
          )
          .toList();
      expect(parseTimetable(scaled).entries.map((e) => e.start), [
        '09:00',
        '10:30',
        '13:00',
        '16:00',
      ]);
    });

    test('머리글이 3개 미만이거나 눈금이 없으면 격자가 아니다', () {
      final receipt = [
        const OcrBox('스타벅스 강남점', 10, 10, 120, 12),
        const OcrBox('아메리카노', 10, 30, 80, 12),
        const OcrBox('4,500', 120, 30, 40, 12),
        const OcrBox('합계', 10, 50, 30, 12),
        const OcrBox('4,500', 120, 50, 40, 12),
      ];
      expect(parseTimetable(receipt).isGrid, isFalse);
      final noLabels = _everytime().where((b) => b.cx > 60).toList();
      expect(parseTimetable(noLabels).isGrid, isFalse);
    });
  });

  group('timetableToCalls', () {
    test('돌아오는 그 요일부터 매주 반복, 오늘이 그 요일이면 오늘', () {
      final wed = DateTime(2026, 10, 7);
      final calls = timetableToCalls(const [
        TimetableEntry(
          title: '자료구조',
          weekday: 1,
          start: '09:00',
          detail: '공학관 301',
        ),
        TimetableEntry(title: '데이터베이스', weekday: 3, start: '13:00'),
      ], now: wed);
      expect(calls[0], {
        'name': 'add_calendar',
        'arguments': {
          'title': '자료구조',
          'date': '2026-10-12',
          'time': '09:00',
          'repeat': 'weekly',
          'memo': '공학관 301',
        },
      });
      expect((calls[1]['arguments'] as Map)['date'], '2026-10-07');
      expect((calls[1]['arguments'] as Map).containsKey('memo'), isFalse);
    });
  });
}

/// docs/experiments/fixtures/timetable_grid_sample.jpg (1131×1791) 를 OCR 이 줄 단위로
/// 읽었을 때의 상자 — 이미지에서 잰 좌표. 실제 OCR 처럼 눈금 숫자와 옆 칸 과목명이
/// 한 줄로 붙은 상자('10 소프트웨어공', '6 AIML응용프')와 T 를 1로 오독한 강의실을 넣었다.
List<OcrBox> _fixtureBoxes() => const [
  OcrBox('월', 158, 17, 23, 26),
  OcrBox('화', 374, 17, 24, 26),
  OcrBox('수', 589, 17, 24, 26),
  OcrBox('목', 806, 17, 24, 26),
  OcrBox('금', 1022, 17, 24, 26),
  OcrBox('9', 42, 70, 16, 22),
  OcrBox('10 소프트웨어공', 28, 205, 226, 35),
  OcrBox('학', 70, 251, 30, 33),
  OcrBox('T0801', 70, 296, 85, 23),
  OcrBox('소프트웨어공', 502, 206, 186, 35),
  OcrBox('학', 502, 251, 30, 33),
  OcrBox('T0801', 502, 296, 85, 23),
  OcrBox('11', 33, 341, 23, 21),
  OcrBox('컴퓨터그래픽', 286, 343, 182, 33),
  OcrBox('컴퓨터그래픽', 502, 343, 182, 33),
  OcrBox('컴퓨터그래픽', 718, 343, 182, 33),
  OcrBox('스와메타버스', 286, 384, 184, 39),
  OcrBox('스와메타버스', 502, 384, 184, 39),
  OcrBox('스와메타버스', 718, 384, 184, 39),
  OcrBox('T0101', 286, 431, 80, 23),
  OcrBox('T0101', 502, 431, 80, 23),
  OcrBox('T0101', 718, 431, 80, 23),
  OcrBox('12', 29, 475, 28, 22),
  OcrBox('1', 46, 612, 12, 22),
  OcrBox('2', 44, 746, 14, 22),
  OcrBox('정보보안', 934, 745, 124, 36),
  OcrBox('10503', 934, 794, 92, 23),
  OcrBox('3', 44, 881, 14, 22),
  OcrBox('4', 43, 1016, 15, 22),
  OcrBox('5', 44, 1151, 14, 22),
  OcrBox('6 AIML응용프', 42, 1286, 208, 35),
  OcrBox('로젝트1', 70, 1330, 107, 35),
  OcrBox('T0605', 70, 1376, 92, 23),
  OcrBox('7', 44, 1421, 14, 21),
  OcrBox('8', 44, 1556, 14, 22),
  OcrBox('협상의기술', 49, 1721, 152, 32),
  OcrBox('담당교수', 230, 1721, 121, 32),
];

const _fixtureExpected = [
  TimetableEntry(
    title: '소프트웨어공학',
    weekday: 1,
    start: '10:00',
    end: '12:00',
    detail: 'T0801',
  ),
  TimetableEntry(
    title: 'AIML응용프로젝트1',
    weekday: 1,
    start: '18:00',
    end: '21:00',
    detail: 'T0605',
  ),
  TimetableEntry(
    title: '컴퓨터그래픽스와메타버스',
    weekday: 2,
    start: '11:00',
    end: '12:00',
    detail: 'T0101',
  ),
  TimetableEntry(
    title: '소프트웨어공학',
    weekday: 3,
    start: '10:00',
    end: '11:00',
    detail: 'T0801',
  ),
  TimetableEntry(
    title: '컴퓨터그래픽스와메타버스',
    weekday: 3,
    start: '11:00',
    end: '12:00',
    detail: 'T0101',
  ),
  TimetableEntry(
    title: '컴퓨터그래픽스와메타버스',
    weekday: 4,
    start: '11:00',
    end: '12:00',
    detail: 'T0101',
  ),
  TimetableEntry(
    title: '정보보안',
    weekday: 5,
    start: '14:00',
    end: '17:00',
    detail: '10503',
  ),
];

void fixtureTests() {
  group('실제 시간표 캡처(fixture)', () {
    test('픽셀 없이: 제목 잇기·붙은 눈금 분리·강의실 분리·시간 없는 수업, 끝 시각은 비움', () {
      final r = parseTimetable(_fixtureBoxes());
      expect(r.isGrid, isTrue);
      expect(
        r.entries.map((e) => '${e.weekday} ${e.start} ${e.title} ${e.detail}'),
        [
          for (final e in _fixtureExpected)
            '${e.weekday} ${e.start} ${e.title} ${e.detail}',
        ],
      );
      expect(r.entries.every((e) => e.end == null), isTrue);
      expect(r.untimed, ['협상의기술']);
    });

    testWidgets('사진 픽셀로 칸 색 범위를 읽어 끝 시각까지', (tester) async {
      final bytes = File(
        '../docs/experiments/fixtures/timetable_grid_sample.jpg',
      ).readAsBytesSync();
      final decoded = (await tester.runAsync(() => decodeRgba(bytes)))!;
      expect(decoded.pixels.height, 1600, reason: '긴 변 1600 으로 줄여 디코드');
      final r = parseTimetable(
        scaleBoxes(_fixtureBoxes(), decoded.scale),
        cellBottom: cellBottomFrom(decoded.pixels),
      );
      expect(r.entries, _fixtureExpected);
      expect(r.untimed, ['협상의기술']);
    });

    test('흰 칸(색칠 안 한 시간표)이면 끝 시각을 모른다', () {
      final white = RgbaPixels(
        10,
        10,
        Uint8List.fromList(List.filled(400, 255)),
      );
      expect(cellBottomFrom(white)(2, 2), isNull);
    });
  });

  group('isDetailLine', () {
    test('강의실·교수 줄', () {
      for (final t in [
        'T0801',
        '10503',
        '공학관 301',
        '301호',
        'B-102',
        '김교수',
        '담당교수',
      ]) {
        expect(isDetailLine(t), isTrue, reason: t);
      }
      for (final t in ['학', '로젝트1', '스와메타버스', 'Data Structures']) {
        expect(isDetailLine(t), isFalse, reason: t);
      }
    });
  });
}
