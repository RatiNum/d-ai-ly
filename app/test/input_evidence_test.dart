// 근거 만들기 — 저장한 값마다 출처(문장의 말·기기 시계·규칙·모델)를 맞대어 붙인다.
import 'package:daily_app/core/services/verification_note.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:daily_app/features/input/data/input_evidence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = DateTime(2026, 11, 9, 10);

  Map<String, dynamic> call(String name, Map<String, dynamic> args) => {
    'name': name,
    'arguments': args,
  };

  InputEvidence build(
    String text,
    List<Map<String, dynamic>> calls,
    List<AppliedRecord> applied, {
    EvidenceOrigin origin = EvidenceOrigin.server,
    List<VerificationNote> notes = const [],
    List<int>? from,
  }) => buildInputEvidence(
    text: text,
    origin: origin,
    calls: calls,
    applied: applied,
    appliedFrom: from ?? [for (var i = 0; i < applied.length; i++) i],
    notes: notes,
    now: monday,
  );

  test('회식: 날짜는 기기 시계, 시각은 지운 것, 원문에 날짜·무엇·때 말 밑줄', () {
    const text = '이번주 금욜 저녁 회식 있음';
    final h = harmonizeBackendCallsWithNotes(
      [
        call('add_calendar', {
          'title': '회식',
          'date': '2026-11-12',
          'time': '19:00',
        }),
      ],
      text,
      now: monday,
    );
    final e = build(text, h.calls, const [
      AppliedRecord(kind: 'calendar', id: 1, title: '회식', date: '2026-11-13'),
    ], notes: h.notes);
    final row = e.rows.single;
    final date = row.item(EvidenceField.date)!;
    expect((date.source, date.span?.text), (EvidenceSource.clock, '이번주 금욜'));
    expect(row.item(EvidenceField.time)!.source, EvidenceSource.removed);
    final title = row.item(EvidenceField.title)!;
    expect((title.source, title.span?.text), (EvidenceSource.sentence, '회식'));
    expect(
      [for (final s in e.spans) (s.text, s.kind)],
      [
        ('이번주 금욜', EvidenceSpanKind.date),
        ('저녁', EvidenceSpanKind.cue),
        ('회식', EvidenceSpanKind.what),
      ],
    );
    expect(
      e.changes.map((n) => n.kind),
      containsAll([NoteKind.inventedTimeRemoved, NoteKind.dateComputed]),
    );
  });

  test('기기 규칙 지출: 금액은 문장의 말, 분류는 낱말 단서, 날짜는 오늘', () {
    const text = '점심값 9천원 썼어';
    final e = build(
      text,
      [
        call('add_expense', {'amount': 9000, 'category': '식비'}),
      ],
      const [
        AppliedRecord(
          kind: 'expense',
          id: 1,
          title: '식비',
          amount: 9000,
          category: '식비',
        ),
      ],
      origin: EvidenceOrigin.deviceRules,
    );
    final row = e.rows.single;
    final amount = row.item(EvidenceField.amount)!;
    expect(
      (amount.source, amount.span?.text),
      (EvidenceSource.sentence, '9천원'),
    );
    final category = row.item(EvidenceField.category)!;
    expect(
      (category.source, category.cue?.text),
      (EvidenceSource.categoryCue, '점심'),
    );
    expect(row.item(EvidenceField.date)!.source, EvidenceSource.today);
    expect(row.item(EvidenceField.title), isNull, reason: '분류와 같은 이름은 한 번만');
    expect(e.changes, isEmpty);
  });

  test("한글 수사 금액 '만오천원'", () {
    final e = build(
      '어제 택시 만오천원 나옴',
      [
        call('add_expense', {'amount': 15000, 'merchant': '택시'}),
      ],
      const [
        AppliedRecord(
          kind: 'expense',
          id: 1,
          title: '택시',
          amount: 15000,
          date: '2026-11-08',
          category: '교통',
        ),
      ],
      origin: EvidenceOrigin.deviceRules,
    );
    final row = e.rows.single;
    expect(row.item(EvidenceField.amount)!.span?.text, '만오천원');
    final date = row.item(EvidenceField.date)!;
    expect((date.source, date.span?.text), (EvidenceSource.clock, '어제'));
  });

  test("오전/오후: 말하지 않으면 규칙의 추정, 낱말이 있으면 그 단서, 배운 선호면 배움", () {
    EvidenceItem time(String text, Map<String, dynamic> args, String saved) =>
        build(
          text,
          [call('add_calendar', args)],
          [
            AppliedRecord(
              kind: 'calendar',
              id: 1,
              title: '회의',
              date: '2026-11-10',
              time: saved,
            ),
          ],
        ).rows.single.item(EvidenceField.time)!;

    final guess = time('내일 9시 회의', {
      'title': '회의',
      'time': '21:00',
      'ampm_inferred': 1,
    }, '21:00');
    expect((guess.source, guess.span?.text), (EvidenceSource.ampmGuess, '9시'));

    final cue = time('금요일 8시 회식', {'title': '회식', 'time': '20:00'}, '20:00');
    expect((cue.source, cue.cue?.text), (EvidenceSource.ampmCue, '회식'));

    final learned = time('내일 9시 회의', {
      'title': '회의',
      'time': '21:00',
      'ampm_inferred': 1,
    }, '09:00');
    expect(learned.source, EvidenceSource.learned);

    final said = time('내일 오후 3시 회의', {'title': '회의', 'time': '15:00'}, '15:00');
    expect((said.source, said.span?.text), (EvidenceSource.sentence, '오후 3시'));
  });

  test('평소 길이로 채운 끝·모델이 요약한 제목', () {
    final row = build(
      '내일 오후 3시 치과 가야 함',
      [
        call('add_calendar', {'title': '치과 진료', 'time': '15:00'}),
      ],
      const [
        AppliedRecord(
          kind: 'calendar',
          id: 1,
          title: '치과 진료',
          date: '2026-11-10',
          time: '15:00',
          endTime: '16:00',
          usualMinutes: 60,
        ),
      ],
    ).rows.single;
    final end = row.item(EvidenceField.endTime)!;
    expect((end.source, end.minutes), (EvidenceSource.usualLength, 60));
    expect(row.item(EvidenceField.title)!.source, EvidenceSource.model);
  });

  test('디스패처가 걸러 낸 0원 지출은 바꾼 것으로 남긴다', () {
    final e = build('편의점', [
      call('add_expense', {'amount': 0, 'merchant': '편의점'}),
    ], const []);
    expect(e.rows, isEmpty);
    expect(e.changes.single.kind, NoteKind.zeroAmountSkipped);
    expect(e.isEmpty, isFalse);
  });

  test('사진: 영수증 지출은 오늘로 기록한다고 밝힌다', () {
    final e = build(
      '스타벅스\n아메리카노 4,500원\n합계 4,500원',
      [
        call('add_expense', {'amount': 4500, 'merchant': '스타벅스'}),
      ],
      const [
        AppliedRecord(kind: 'expense', id: 1, title: '스타벅스', amount: 4500),
      ],
      origin: EvidenceOrigin.photo,
    );
    final row = e.rows.single;
    expect(row.item(EvidenceField.date)!.source, EvidenceSource.receiptToday);
    expect(row.item(EvidenceField.amount)!.span?.text, '4,500원');
  });
}
