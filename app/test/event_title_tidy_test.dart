// 문장을 그대로 옮긴 일정 제목 — '아까 카페 갔다왔어'가 제목이 되던 사용자 테스트 피드백(11-27).
// 모델 제목이든 규칙 파서 제목이든 명사구로 다듬는다.
import 'package:daily_app/core/services/korean_datetime.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/core/services/verification_note.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = DateTime(2026, 11, 30, 15);

  Map<String, dynamic> call(String name, Map<String, dynamic> args) => {
    'name': name,
    'arguments': args,
  };

  String titleOf(Map<String, dynamic> c) =>
      (c['arguments'] as Map)['title'] as String;

  group('tidyEventTitle', () {
    test('때 부사와 끝난 일·할 일의 서술어를 뗀다', () {
      for (final (title, text, want) in [
        ('아까 카페 갔다왔어', '아까 카페 갔다왔어', '카페'),
        ('카페에 다녀왔어요', '카페에 다녀왔어요', '카페'),
        ('카페갔다왔어', '카페갔다왔어', '카페'),
        ('방금 운동했어', '방금 운동했어', '운동'),
        ('이따 저녁에 카페에 갈 거야', '이따 저녁에 카페에 갈 거야', '카페'),
        ('미용실 가야 돼', '미용실 가야 돼', '미용실'),
        ('영화 봤어', '영화 봤어', '영화'),
      ]) {
        expect(tidyEventTitle(title, text), want, reason: title);
      }
    });

    test('문장 전체가 제목이고 날짜·시각 말이 있으면 그 말을 걷는다', () {
      expect(tidyEventTitle('오늘 저녁에 팀 회식', '오늘 저녁에 팀 회식'), '팀 회식');
      expect(tidyEventTitle('토요일 점심에 엄마랑 밥', '토요일 점심에 엄마랑 밥'), '엄마랑 밥');
      expect(tidyEventTitle('오늘 카페 갔다왔어', '오늘 카페 갔다왔어'), '카페');
    });

    test('이미 명사구인 제목·이름의 일부인 때 말은 그대로다(null)', () {
      for (final (title, text) in [
        ('회식', '내일 저녁 회식'),
        ('보고서 제출', '오늘 저녁까지 보고서 제출'),
        ('저녁 식사', '저녁 식사'),
        ('점심 약속', '내일 점심 약속'),
        ('헬스 가기', '헬스 가기'),
        ('치과', '치과'),
      ]) {
        expect(tidyEventTitle(title, text), isNull, reason: title);
      }
    });

    test('다 떼면 남는 게 없을 때는 원래 제목을 둔다', () {
      expect(tidyEventTitle('아까', '아까'), isNull);
    });
  });

  group('서버 경로(검증 층)', () {
    test('모델이 문장을 제목으로 옮긴 일정 → 다듬고 근거에 남긴다', () {
      final h = harmonizeBackendCallsWithNotes(
        [
          call('add_calendar', {'title': '아까 카페 갔다왔어'}),
        ],
        '아까 카페 갔다왔어',
        now: monday,
      );
      expect(titleOf(h.calls.single), '카페');
      final n = h.notes.firstWhere((n) => n.kind == NoteKind.titleFixed);
      expect((n.before, n.after), ('아까 카페 갔다왔어', '카페'));
    });

    test('금액 없는 지출을 일정으로 바꿀 때도 다듬은 제목', () {
      final out = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 0, 'merchant': '카페'}),
        ],
        '아까 3시에 카페 갔다왔어',
        now: monday,
      );
      expect(out.single['name'], 'add_calendar');
      expect(titleOf(out.single), '카페');
      expect((out.single['arguments'] as Map)['time'], '15:00');
    });

    test('명사구 제목은 손대지 않는다', () {
      final h = harmonizeBackendCallsWithNotes(
        [
          call('add_calendar', {'title': '팀 회식', 'date': '2026-12-01'}),
        ],
        '내일 저녁에 팀 회식',
        now: monday,
      );
      expect(titleOf(h.calls.single), '팀 회식');
      expect(h.notes.map((n) => n.kind), isNot(contains(NoteKind.titleFixed)));
    });
  });

  group('기기 경로', () {
    test('규칙 파서: 일정 제목과 지출 품목에서 서술어를 뗀다', () async {
      final r = RuleBasedOfflineLlm(now: monday);
      final event = await r.parse('오늘 카페 갔다왔어');
      expect(titleOf(event.single), '카페');
      final trip = await r.parse('내일 미용실 가야 돼');
      expect(titleOf(trip.single), '미용실');
      final spend = await r.parse('아까 카페 갔다왔어 4500원');
      expect(spend.single['name'], 'add_expense');
      expect((spend.single['arguments'] as Map)['merchant'], '카페');
    });

    test('기기 모델 제목도 같은 규칙(tidyCalendarTitles)', () {
      final out = tidyCalendarTitles([
        call('add_calendar', {'title': '아까 카페 갔다왔어', 'date': '2026-11-30'}),
        call('set_alarm', {'label': '아까 갔다왔어', 'time': '07:00'}),
      ], '아까 카페 갔다왔어');
      expect(titleOf(out.calls.first), '카페');
      expect((out.calls.last['arguments'] as Map)['label'], '아까 갔다왔어');
      expect(out.notes.single.kind, NoteKind.titleFixed);
      expect(out.notes.single.call, 0);
    });
  });
}
