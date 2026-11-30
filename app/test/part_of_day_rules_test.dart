// 때 말의 기본 시각 — '오늘 저녁까지'가 종일로 들어간다는 사용자 테스트 피드백(11-27).
// 새벽 5시·아침 8시·점심 12시·저녁 6시·밤 9시를 앱이 정한 값으로 넣고, 근거 보기와
// '종일로' 칩으로 밝힌다.
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/core/services/verification_note.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:daily_app/features/input/data/input_evidence.dart';
import 'package:daily_app/features/input/data/part_of_day_rules.dart';
import 'package:daily_app/features/input/data/user_note_rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = DateTime(2026, 11, 30, 10);

  Map<String, dynamic> cal(Map<String, dynamic> args) => {
    'name': 'add_calendar',
    'arguments': args,
  };

  String? timeOf(Map<String, dynamic> c) =>
      (c['arguments'] as Map)['time'] as String?;

  /// 서버 경로와 같은 순서 — 검증 층, 알려 준 습관, 때 말.
  ({List<Map<String, dynamic>> calls, List<VerificationNote> notes}) server(
    List<Map<String, dynamic>> calls,
    String text, {
    List<String> userNotes = const [],
  }) {
    final h = harmonizeBackendCallsWithNotes(calls, text, now: monday);
    final noted = applyNoteTimes(h.calls, text, userNotes);
    final timed = applyPartOfDayTimes(noted.calls, text);
    return (
      calls: timed.calls,
      notes: supersedeRemovedTimes([
        ...h.notes,
        ...noted.notes,
        ...timed.notes,
      ], timed.notes),
    );
  }

  group('기본 시각', () {
    test('새벽 5시·아침 8시·점심 12시·저녁 6시·밤 9시', () {
      for (final (text, time) in [
        ('내일 새벽 운동', '05:00'),
        ('모레 새벽에 공항 가야 돼', '05:00'),
        ('내일 아침 운동', '08:00'),
        ('내일 점심 약속', '12:00'),
        ('오늘 저녁까지 보고서 제출', '18:00'),
        ('오늘저녁 회식', '18:00'),
        ('오늘 밤 영화', '21:00'),
        ('오늘밤 야식', '21:00'),
        ('금요일 밤늦게 통화', '21:00'),
      ]) {
        final out = applyPartOfDayTimes([
          cal({'title': 'x', 'date': '2026-12-01'}),
        ], text);
        expect(timeOf(out.calls.single), time, reason: text);
        final n = out.notes.single;
        expect((n.kind, n.call, n.after), (NoteKind.partOfDayTime, 0, time));
        expect(text, contains(n.before!));
      }
    });

    test('시각을 말했거나 이미 시각이 있으면 그대로다', () {
      for (final text in ['내일 저녁 7시 회식', '저녁 7:30 영화', '1시간 뒤에 저녁 약속']) {
        final out = applyPartOfDayTimes([
          cal({'title': '회식'}),
        ], text);
        expect(timeOf(out.calls.single), isNull, reason: text);
        expect(out.notes, isEmpty);
      }
      final timed = applyPartOfDayTimes([
        cal({'title': '회식', 'time': '19:30'}),
      ], '내일 저녁 회식');
      expect(timeOf(timed.calls.single), '19:30');
      expect(timed.notes, isEmpty);
    });

    test("다른 낱말 속의 '밤'(군밤·밤새·밤샘·밤나무)과 한밤중은 때 말이 아니다", () {
      for (final text in [
        '내일 군밤 사기',
        '내일 밤새 과제',
        '금요일 밤샘 작업',
        '토요일 밤나무 공원',
        '오늘 한밤중 배송',
      ]) {
        final out = applyPartOfDayTimes([
          cal({'title': 'x'}),
        ], text);
        expect(timeOf(out.calls.single), isNull, reason: text);
      }
      // 이런 낱말이 있어도 따로 쓴 '밤'은 때 말이다.
      final night = applyPartOfDayTimes([
        cal({'title': '군밤 파티'}),
      ], '토요일 밤 군밤 파티');
      expect(timeOf(night.calls.single), '21:00');
    });

    test('때 말이 둘이면 고르지 않는다(아침 저녁으로)', () {
      final out = applyPartOfDayTimes([
        cal({'title': '약 먹기'}),
      ], '내일 아침 저녁으로 약 먹기');
      expect(timeOf(out.calls.single), isNull);
      final late = applyPartOfDayTimes([
        cal({'title': '야근'}),
      ], '내일 밤부터 새벽까지 야근');
      expect(timeOf(late.calls.single), isNull);
    });

    test('지출·알람은 건드리지 않는다', () {
      final calls = [
        {
          'name': 'add_expense',
          'arguments': {'amount': 9000, 'merchant': '점심'},
        },
      ];
      final out = applyPartOfDayTimes(calls, '점심 9천원');
      expect(out.calls, same(calls));
      expect(out.notes, isEmpty);
    });

    test('조각마다 자기 때 말 — 때 말 없는 조각은 종일', () {
      final out = applyPartOfDayTimes([
        cal({'title': '헬스', 'date': '2026-12-01'}),
        cal({'title': '회식', 'date': '2026-12-01'}),
      ], '내일 아침 헬스, 저녁 회식');
      expect(out.calls.map(timeOf), ['08:00', '18:00']);
      final mixed = applyPartOfDayTimes([
        cal({'title': '회식'}),
        cal({'title': '영화'}),
      ], '내일 저녁 회식, 모레 영화 예매');
      expect(mixed.calls.map(timeOf), ['18:00', null]);
    });

    test('조각으로 짝짓지 못하면 시각 없는 일정이 둘일 때 채우지 않는다', () {
      final out = applyPartOfDayTimes([
        cal({'title': '회식'}),
        cal({'title': '영화'}),
      ], '저녁 회식 영화');
      expect(out.calls.map(timeOf), [null, null]);
    });
  });

  group('서버 경로', () {
    test('모델이 지어낸 19:00 은 지우고 저녁의 기본 시각 18:00 — 지운 기록은 남기지 않는다', () {
      final out = server([
        cal({
          'title': '보고서 제출',
          'date': '2026-11-30',
          'time': '19:00',
        }),
      ], '오늘 저녁까지 보고서 제출');
      expect(timeOf(out.calls.single), '18:00');
      final kinds = out.notes.map((n) => n.kind);
      expect(kinds, contains(NoteKind.partOfDayTime));
      expect(kinds, isNot(contains(NoteKind.inventedTimeRemoved)));
    });

    test('알려 준 습관의 시각이 먼저다', () {
      final out = server(
        [
          cal({'title': '회식', 'date': '2026-12-01'}),
        ],
        '내일 저녁 회식',
        userNotes: ['회식은 늘 저녁 7시에 해'],
      );
      expect(timeOf(out.calls.single), '19:00');
      expect(out.notes.map((n) => n.kind), contains(NoteKind.timeFromNote));
      expect(
        out.notes.map((n) => n.kind),
        isNot(contains(NoteKind.partOfDayTime)),
      );
    });

    test('규칙 파서(오프라인)도 같은 값', () async {
      const text = '오늘 저녁까지 보고서 제출';
      final rule = await RuleBasedOfflineLlm(now: monday).parse(text);
      final out = applyPartOfDayTimes(rule, text);
      expect(timeOf(out.calls.single), '18:00');
    });
  });

  test('근거 보기: 밤의 기본 시각도 그 낱말에 밑줄', () {
    const text = '오늘 밤 영화';
    final out = server([
      cal({'title': '영화', 'time': '20:00'}),
    ], text);
    expect(timeOf(out.calls.single), '21:00');
    final e = buildInputEvidence(
      text: text,
      origin: EvidenceOrigin.server,
      calls: out.calls,
      applied: const [
        AppliedRecord(
          kind: 'calendar',
          id: 1,
          title: '영화',
          date: '2026-11-30',
          time: '21:00',
        ),
      ],
      appliedFrom: const [0],
      notes: out.notes,
      now: monday,
    );
    final time = e.rows.single.item(EvidenceField.time)!;
    expect((time.source, time.span?.text), (EvidenceSource.partOfDay, '밤'));
  });

  test('근거 보기: 시각은 때 말의 기본 시각, 그 낱말에 밑줄', () {
    const text = '오늘 저녁까지 보고서 제출';
    final out = server([
      cal({'title': '보고서 제출', 'time': '19:00'}),
    ], text);
    final e = buildInputEvidence(
      text: text,
      origin: EvidenceOrigin.server,
      calls: out.calls,
      applied: const [
        AppliedRecord(
          kind: 'calendar',
          id: 1,
          title: '보고서 제출',
          date: '2026-11-30',
          time: '18:00',
        ),
      ],
      appliedFrom: const [0],
      notes: out.notes,
      now: monday,
    );
    final time = e.rows.single.item(EvidenceField.time)!;
    expect((time.source, time.value, time.span?.text), (
      EvidenceSource.partOfDay,
      '18:00',
      '저녁',
    ));
    expect(e.changes.map((n) => n.kind), contains(NoteKind.partOfDayTime));
    expect(
      e.changes.map((n) => n.kind),
      isNot(contains(NoteKind.inventedTimeRemoved)),
    );
  });

  test('기기 모델의 지운 기록(자리 없음)은 제목으로 짝지어 뺀다', () {
    const removed = VerificationNote(
      NoteKind.inventedTimeRemoved,
      subject: '회식',
      before: '19:00',
    );
    const other = VerificationNote(
      NoteKind.inventedTimeRemoved,
      subject: '영화',
      before: '20:00',
    );
    const filled = VerificationNote(
      NoteKind.partOfDayTime,
      call: 0,
      subject: '회식',
      before: '저녁',
      after: '18:00',
    );
    expect(supersedeRemovedTimes([removed, other, filled], [filled]), [
      other,
      filled,
    ]);
    expect(supersedeRemovedTimes([removed], const []), [removed]);
  });
}
