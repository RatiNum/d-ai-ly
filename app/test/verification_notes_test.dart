// 보정 규칙이 남기는 기록 — 근거 보기의 '검증이 바꾼 것'. 기록은 결과를 바꾸지 않는다:
// 같은 입력에서 기록판과 기존 함수가 같은 호출 목록을 낸다.
import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/verification_note.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = DateTime(2026, 11, 9, 10);

  Map<String, dynamic> call(String name, Map<String, dynamic> args) => {
    'name': name,
    'arguments': args,
  };

  ({List<Map<String, dynamic>> calls, List<VerificationNote> notes}) run(
    List<Map<String, dynamic>> calls,
    String text,
  ) {
    final withNotes = harmonizeBackendCallsWithNotes(calls, text, now: monday);
    // 기존 함수와 같은 결과여야 한다(기록은 부산물).
    expect(
      withNotes.calls,
      harmonizeBackendCalls(calls, text, now: monday),
      reason: '기록판이 결과를 바꿨다',
    );
    return withNotes;
  }

  VerificationNote only(List<VerificationNote> notes, NoteKind kind) =>
      notes.singleWhere((n) => n.kind == kind);

  group('서버 응답 보정의 기록', () {
    test("회식: 모델이 '저녁'만 듣고 넣은 19:00 을 지우고, 날짜는 기기 시계로", () {
      final r = run([
        call('add_calendar', {
          'title': '회식',
          'date': '2026-11-12',
          'time': '19:00',
        }),
      ], '이번주 금욜 저녁 회식 있음');
      expect(r.calls.single['arguments'], {
        'title': '회식',
        'date': '2026-11-13',
      });
      final removed = only(r.notes, NoteKind.inventedTimeRemoved);
      expect(
        (removed.call, removed.before, removed.subject),
        (0, '19:00', '회식'),
      );
      expect(removed.changed, isTrue);
      final date = only(r.notes, NoteKind.dateComputed);
      expect(
        (date.before, date.after, date.changed),
        ('2026-11-12', '2026-11-13', true),
      );
    });

    test('모델 날짜가 맞았으면 확인만 하고 바꾼 것으로 치지 않는다', () {
      final r = run([
        call('add_calendar', {
          'title': '치과',
          'date': '2026-11-10',
          'time': '15:00',
        }),
      ], '내일 오후 3시 치과');
      expect(only(r.notes, NoteKind.dateComputed).changed, isFalse);
      expect(only(r.notes, NoteKind.timeFromRule).changed, isFalse);
      expect(r.notes.where((n) => n.changed), isEmpty);
    });

    test("오전/오후 규칙: '내일 9시 회의' — 시각을 다시 읽고 추정 표식", () {
      final r = run([
        call('add_calendar', {'title': '회의', 'time': '09:00'}),
      ], '내일 9시 회의');
      final t = only(r.notes, NoteKind.timeFromRule);
      expect((t.before, t.after, t.changed), ('09:00', '21:00', true));
      expect(only(r.notes, NoteKind.ampmInferred).after, '21:00');
    });

    test('금액 없는 지출 → 일정(기록에 원래 함수와 지어낸 금액)', () {
      final r = run([
        call('add_expense', {'amount': 0, 'merchant': '야근'}),
      ], '금요일 밤 열한시 반 야근 끝');
      expect(r.calls.single['name'], 'add_calendar');
      final n = only(r.notes, NoteKind.amountlessToCalendar);
      expect((n.call, n.fn, n.before), (0, 'add_expense', '0'));
    });

    test('금액도 때도 없는 지출은 버리고 기록만 남긴다', () {
      final r = run([
        call('add_expense', {'amount': 50000, 'category': '주거'}),
      ], '월세 송금');
      expect(r.calls, isEmpty);
      final n = only(r.notes, NoteKind.amountlessDropped);
      expect((n.call, n.before, n.subject), (null, '50000', '주거'));
    });

    test('이미 쓴 돈은 오늘로 — 두 번째 호출 자리에 기록', () {
      final r = run([
        call('add_calendar', {'title': '치과 예약', 'time': '15:00'}),
        call('add_expense', {'amount': 9000, 'date': '2026-11-10'}),
      ], '내일 오후 3시 치과 예약하고 점심값 9천원 썼어');
      final n = only(r.notes, NoteKind.pastSpendClamped);
      expect((n.call, n.before, n.after), (1, '2026-11-10', '2026-11-09'));
    });

    test('모델이 맞게 낸 오늘 날짜는 덮었다 되돌린 두 줄 대신 바뀐 것 없음으로', () {
      final r = run([
        call('add_calendar', {'title': '치과 예약', 'time': '15:00'}),
        call('add_expense', {'amount': 9000, 'date': '2026-11-09'}),
      ], '내일 오후 3시 치과 예약하고 점심값 9천원 썼어');
      final mine = [
        for (final n in r.notes)
          if (n.call == 1) n,
      ];
      expect(mine.map((n) => n.kind), isNot(contains(NoteKind.dateComputed)));
      final n = only(r.notes, NoteKind.pastSpendClamped);
      expect((n.before, n.after, n.changed), ('2026-11-09', '2026-11-09', false));
    });

    test('연도 바로잡기', () {
      final r = run([
        call('add_calendar', {'title': '회의', 'date': '2025-11-20'}),
      ], '회의 일정 넣어줘');
      final n = only(r.notes, NoteKind.yearFixed);
      expect((n.before, n.after), ('2025-11-20', '2026-11-20'));
    });

    test('빠진 반복일 채우기', () {
      final r = run([
        call('add_income', {
          'amount': 3000000,
          'category': '월급',
          'is_recurring': 1,
        }),
      ], '매월 25일 월급 300만원');
      expect(only(r.notes, NoteKind.recurDayFilled).after, '25');
    });

    test('상대 시각을 기기 시계로', () {
      final r = run([
        call('set_alarm', {'label': '기상', 'time': '01:00'}),
      ], '1시간 뒤에 깨워줘');
      final n = only(r.notes, NoteKind.relativeTime);
      expect((n.call, n.before, n.after), (0, '01:00', '11:00'));
    });
  });

  group('기기 모델 보정의 기록(결과는 그대로)', () {
    test('문장에 없는 시각 지우기', () {
      final calls = [
        call('add_calendar', {'title': '회식', 'time': '19:00'}),
      ];
      final notes = <VerificationNote>[];
      final out = FunctionGemmaLlm.dropInventedTimes(
        calls,
        '금요일 저녁 회식',
        notes: notes,
      );
      expect(out, FunctionGemmaLlm.dropInventedTimes(calls, '금요일 저녁 회식'));
      expect(notes.single.kind, NoteKind.inventedTimeRemoved);
      expect(notes.single.before, '19:00');
    });

    test('종류 바로잡기 — 알람 말 없는 알람은 일정, 들어온 돈은 수입', () {
      final notes = <VerificationNote>[];
      FunctionGemmaLlm.retargetMisclassified(
        [
          call('set_alarm', {'label': '치과', 'time': '15:00'}),
        ],
        '내일 오후 3시 치과',
        notes: notes,
      );
      expect(notes.single.kind, NoteKind.alarmToCalendar);
      notes.clear();
      FunctionGemmaLlm.retargetMisclassified(
        [
          call('add_expense', {'amount': 3000000, 'category': '급여'}),
        ],
        '월급 300만원 들어왔어',
        notes: notes,
      );
      expect(notes.single.kind, NoteKind.expenseToIncome);
    });

    test('방해 숫자의 유령 금액 호출', () {
      final notes = <VerificationNote>[];
      final out = FunctionGemmaLlm.dropGhostAmountCalls(
        [
          call('add_expense', {'amount': 9000}),
          call('add_expense', {'amount': 5000}),
        ],
        '5시에 나온 점심값 9천원',
        notes: notes,
      );
      expect(out, hasLength(1));
      expect(notes.single.kind, NoteKind.ghostAmountDropped);
      expect(notes.single.before, '5000');
    });

    test('문장에 없는 제목을 조각의 말로', () {
      final notes = <VerificationNote>[];
      FunctionGemmaLlm.fixTitlesToSegment(
        [
          call('add_calendar', {'title': '식비', 'time': '19:30'}),
        ],
        '금요일 저녁 7시 반 회식',
        notes: notes,
      );
      expect((notes.single.before, notes.single.after), ('식비', '회식'));
    });
  });
}
