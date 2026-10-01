// 시간표 사진 → 매주 반복 일정: OCR 상자 좌표로 격자를 해석한다(기능 A 1단계).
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
