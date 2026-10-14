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

/// 색칠한 시간표 그림 — 요일 열 5개(왼쪽 경계 x = 60 + 160*i), 9시 가로선 y = 50,
/// 1시간 = 120px(1분 = 2px). 눈금 숫자는 가로선보다 24px(12분) 아래에 찍힌다(실제
/// 캡처처럼). 칸 글자는 칸 위 6px·왼쪽 8px 안쪽부터.
class _Sheet {
  _Sheet({required this.bg, required this.line, required this.ink});

  static const w = 880, h = 1400;
  final (int, int, int) bg, line, ink;
  final bytes = Uint8List(w * h * 4);
  final boxes = <OcrBox>[];

  static double colLeft(int col) => 60.0 + 160 * col;
  static double yAt(int minutes) => 50 + (minutes - 540) * 2.0;

  void fill(int x0, int y0, int x1, int y1, (int, int, int) c) {
    for (var y = y0; y < y1; y++) {
      for (var x = x0; x < x1; x++) {
        final i = (y * w + x) * 4;
        bytes[i] = c.$1;
        bytes[i + 1] = c.$2;
        bytes[i + 2] = c.$3;
        bytes[i + 3] = 255;
      }
    }
  }

  /// 바탕·격자선·머리글·눈금. [labels] 는 9시 줄부터 한 시간씩의 눈금 표기.
  void grid(List<String> labels) {
    fill(0, 0, w, h, bg);
    for (var k = 0; k <= labels.length; k++) {
      fill(
        0,
        yAt(540 + 60 * k).round(),
        w,
        yAt(540 + 60 * k).round() + 1,
        line,
      );
    }
    for (var i = 0; i <= 5; i++) {
      fill(colLeft(i).round(), 0, colLeft(i).round() + 1, h, line);
    }
    for (final (i, d) in ['월', '화', '수', '목', '금'].indexed) {
      boxes.add(OcrBox(d, colLeft(i) + 70, 12, 20, 20));
    }
    for (final (k, t) in labels.indexed) {
      boxes.add(OcrBox(t, 24, yAt(540 + 60 * k) + 14, 8.0 * t.length, 20));
    }
  }

  /// [col] 열의 [start]~[end](분) 칸. 제목·강의실 두 줄을 글자 덩어리로 그린다.
  void cell(
    int col,
    int start,
    int end,
    (int, int, int) color,
    String title, {
    String? room,
  }) {
    final x = colLeft(col).round() + 1, y0 = yAt(start).round();
    fill(x, y0, x + 159, yAt(end).round(), color);
    fill(x + 8, y0 + 8, x + 100, y0 + 22, ink);
    boxes.add(OcrBox(title, x + 8.0, y0 + 6.0, 92, 18));
    if (room != null) {
      fill(x + 8, y0 + 32, x + 60, y0 + 44, ink);
      boxes.add(OcrBox(room, x + 8.0, y0 + 30.0, 52, 16));
    }
  }

  RgbaPixels get pixels => RgbaPixels(w, h, bytes);
}

const _hourLabels = ['9', '10', '11', '12', '1', '2', '3', '4', '5', '6'];

String _key(TimetableEntry e) => '${e.weekday} ${e.start}~${e.end} ${e.title}';

void main() {
  fixtureTests();

  group('칸 색으로 끝 시각', () {
    test('50분·75분 수업은 5분 단위로 — 눈금이 가로선보다 아래 찍혀도', () {
      final s =
          _Sheet(bg: (255, 255, 255), line: (235, 235, 235), ink: (60, 60, 60))
            ..grid(_hourLabels)
            ..cell(0, 540, 590, (250, 215, 220), '자료구조', room: 'T0801')
            ..cell(1, 630, 705, (205, 240, 215), '운영체제', room: 'T0101')
            ..cell(4, 840, 1020, (250, 240, 200), '정보보안');
      final r = parseTimetable(s.boxes, cellSpan: cellSpanFrom(s.pixels));
      expect(r.entries.map(_key), [
        '1 09:00~09:50 자료구조',
        '2 10:30~11:45 운영체제',
        '5 14:00~17:00 정보보안',
      ]);
    });

    test('다크 모드 캡처 — 어두운 바탕을 칸으로 삼키지 않는다', () {
      final s =
          _Sheet(bg: (28, 28, 30), line: (58, 58, 60), ink: (235, 235, 235))
            ..grid(_hourLabels)
            ..cell(0, 540, 590, (88, 56, 120), '자료구조', room: 'T0801')
            ..cell(0, 660, 780, (40, 92, 84), '선형대수')
            ..cell(2, 780, 855, (120, 70, 50), '데이터베이스');
      final r = parseTimetable(s.boxes, cellSpan: cellSpanFrom(s.pixels));
      expect(r.entries.map(_key), [
        '1 09:00~09:50 자료구조',
        '1 11:00~13:00 선형대수',
        '3 13:00~14:15 데이터베이스',
      ]);
    });

    test('바로 아래 붙은 진한 칸은 다른 수업이다', () {
      final s =
          _Sheet(bg: (255, 255, 255), line: (235, 235, 235), ink: (60, 60, 60))
            ..grid(_hourLabels)
            ..cell(2, 780, 870, (250, 240, 200), '캡스톤디자인')
            ..cell(2, 870, 920, (40, 70, 140), '세미나');
      final r = parseTimetable(s.boxes, cellSpan: cellSpanFrom(s.pixels));
      expect(r.entries.map(_key), [
        '3 13:00~14:30 캡스톤디자인',
        '3 14:30~15:20 세미나',
      ]);
    });
  });

  group('시간 눈금', () {
    test('숫자 하나를 잘못 읽어도(11 → 1) 나머지 눈금으로 시각을 맞춘다', () {
      for (final misread in [('11', '1'), ('12', '2'), ('10', '0')]) {
        final boxes = _everytime()
            .map(
              (b) => b.text == misread.$1 && b.cx < 60
                  ? OcrBox(misread.$2, b.left, b.top, b.width, b.height)
                  : b,
            )
            .toList();
        expect(
          parseTimetable(boxes).entries.map((e) => '${e.weekday} ${e.start}'),
          ['1 09:00', '2 10:30', '3 13:00', '5 16:00'],
          reason: '${misread.$1} → ${misread.$2}',
        );
      }
    });

    test('저녁만 있는 12시간 표기(6 7 8 9 10)는 오후다', () {
      final s =
          _Sheet(bg: (255, 255, 255), line: (235, 235, 235), ink: (60, 60, 60))
            ..grid(const ['6', '7', '8', '9', '10'])
            ..cell(0, 540, 660, (250, 215, 220), '경영전략')
            ..cell(3, 630, 720, (205, 240, 215), '회계원리');
      final r = parseTimetable(s.boxes, cellSpan: cellSpanFrom(s.pixels));
      expect(r.entries.map(_key), ['1 18:00~20:00 경영전략', '4 19:30~21:00 회계원리']);
    });

    test('오후만 있는 시간표(1 2 3 4)도 오후, 오전 9시 시작은 그대로', () {
      final pm =
          _Sheet(bg: (255, 255, 255), line: (235, 235, 235), ink: (60, 60, 60))
            ..grid(const ['1', '2', '3', '4'])
            ..cell(1, 600, 660, (250, 215, 220), '체육');
      expect(parseTimetable(pm.boxes).entries.single.start, '14:00');
      final am =
          _Sheet(bg: (255, 255, 255), line: (235, 235, 235), ink: (60, 60, 60))
            ..grid(const ['9', '10', '11'])
            ..cell(1, 600, 660, (250, 215, 220), '체육');
      expect(parseTimetable(am.boxes).entries.single.start, '10:00');
    });
  });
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

/// 같은 사진을 맥의 실제 Vision 이 읽은 상자(integration_test/timetable_ocr_test.dart
/// 실측, 긴 변 1600 디코드 픽셀 좌표). 잰 상자와 달리 '수' 머리글이 넓게 잡혀 열
/// 중심이 몇 px 어긋나고, 시간 없는 수업과 교수 줄이 한 상자다('협상의기술 담당교수').
List<OcrBox> _visionBoxes() => const [
  OcrBox('월', 137.0, 14.0, 27.9, 30.2),
  OcrBox('화', 329.7, 14.0, 27.9, 30.2),
  OcrBox('수', 520.1, 9.3, 41.8, 37.2),
  OcrBox('목', 715.1, 14.0, 27.9, 30.2),
  OcrBox('금', 910.2, 14.0, 25.5, 27.9),
  OcrBox('9', 34.8, 62.8, 20.9, 25.6),
  OcrBox('10 소프트웨어공', 20.9, 181.2, 209.0, 37.5),
  OcrBox('소프트웨어공', 443.5, 185.7, 171.8, 35.2),
  OcrBox('학', 60.4, 220.9, 32.5, 37.2),
  OcrBox('학', 443.5, 220.9, 32.5, 39.5),
  OcrBox('T0801', 60.3, 260.4, 86.0, 30.4),
  OcrBox('T0801', 445.8, 262.5, 83.6, 28.6),
  OcrBox('11', 23.2, 300.0, 34.8, 30.4),
  OcrBox('컴퓨터그래픽', 250.7, 304.2, 169.7, 38.1),
  OcrBox('컴퓨터그래픽', 427.1, 303.7, 188.4, 36.7),
  OcrBox('컴퓨터그래픽', 638.4, 303.9, 169.8, 36.4),
  OcrBox('스와메타버스', 253.0, 343.9, 169.6, 35.4),
  OcrBox('스와메타버스', 431.9, 343.7, 183.4, 35.7),
  OcrBox('스와메타버스', 631.5, 343.8, 176.5, 33.0),
  OcrBox('T0101', 252.8, 380.5, 79.6, 31.9),
  OcrBox('T0101', 445.8, 381.3, 81.3, 30.4),
  OcrBox('T0101', 638.5, 383.7, 78.9, 25.6),
  OcrBox('12', 18.6, 416.1, 39.5, 37.5),
  OcrBox('1', 37.1, 546.5, 18.6, 20.9),
  OcrBox('2', 37.1, 665.1, 16.3, 23.3),
  OcrBox('정보보안', 831.2, 667.4, 113.8, 32.6),
  OcrBox('T0503', 831.2, 707.0, 88.2, 25.6),
  OcrBox('3', 34.8, 786.0, 16.3, 23.3),
  OcrBox('4', 34.8, 907.0, 16.3, 20.9),
  OcrBox('5', 34.8, 1027.9, 18.6, 23.3),
  OcrBox('6 AIML응용프', 33.9, 1143.7, 192.1, 42.2),
  OcrBox('로젝트1', 62.7, 1188.4, 99.8, 32.6),
  OcrBox('T0605', 60.3, 1225.4, 88.4, 28.3),
  OcrBox('7', 37.1, 1267.4, 18.6, 23.3),
  OcrBox('8', 34.8, 1388.4, 18.6, 23.3),
  OcrBox('협상의기술 담당교수', 41.8, 1534.8, 274.0, 33.0),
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
        cellSpan: cellSpanFrom(decoded.pixels),
      );
      expect(r.entries, _fixtureExpected);
      expect(r.untimed, ['협상의기술']);
    });

    testWidgets('실제 Vision 상자 + 사진 픽셀도 같은 수업 7건', (tester) async {
      final bytes = File(
        '../docs/experiments/fixtures/timetable_grid_sample.jpg',
      ).readAsBytesSync();
      final decoded = (await tester.runAsync(() => decodeRgba(bytes)))!;
      final r = parseTimetable(
        _visionBoxes(),
        cellSpan: cellSpanFrom(decoded.pixels),
      );
      String key(TimetableEntry e) =>
          '${e.weekday} ${e.start}~${e.end} ${e.title}';
      expect(r.entries.map(key), _fixtureExpected.map(key));
      expect(r.untimed, ['협상의기술']);
    });

    test('흰 칸(색칠 안 한 시간표)이면 끝 시각을 모른다', () {
      final white = RgbaPixels(
        10,
        10,
        Uint8List.fromList(List.filled(400, 255)),
      );
      expect(cellSpanFrom(white)(2, 2), isNull);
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
