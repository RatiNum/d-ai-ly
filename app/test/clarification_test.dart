// 되묻기 답 — 칩 고르기와 원문 합치기.
//
// 서버가 되물으면 예전에는 질문만 보이고 입력창이 비어, 사용자가 문장 전체를 다시 쳐야
// 했다. 앱이 원문을 붙들고 답(칩·짧은 말)과 합친 한 문장을 다시 보낸다. 합친 문장은
// 서버도 기기 규칙 파서도 그 자체로 읽을 수 있어야 한다 — 마지막 묶음이 그것을 본다.
import 'package:daily_app/core/services/korean_datetime.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/input/data/clarification.dart';
import 'package:flutter_test/flutter_test.dart';

ClarificationRequest _ask(
  List<String> missing, {
  String question = '조금 더 알려주세요.',
  String? intent,
}) =>
    ClarificationRequest(question: question, intent: intent, missing: missing);

PendingClarification _pending(
  String text,
  ClarificationRequest r, {
  bool savedOthers = false,
  DateTime? now,
}) => PendingClarification.from(
  text: text,
  request: r,
  savedOthers: savedOthers,
  now: now,
)!;

void main() {
  group('응답에서 되묻기 꺼내기', () {
    test('request_clarification 인자를 읽는다', () {
      final r = ClarificationRequest.fromResponse(
        {'success': true, 'needs_clarification': true, 'message': '질문'},
        [
          {
            'name': 'request_clarification',
            'arguments': {
              'intent': 'reschedule_goal',
              'missing_fields': ['goal_hint'],
              'question_ko': '어느 목표를 말씀하시는지 알려주세요.',
            },
          },
        ],
      )!;
      expect(r.intent, 'reschedule_goal');
      expect(r.missing, ['goal_hint']);
      expect(r.question, '어느 목표를 말씀하시는지 알려주세요.');
    });

    test('호출 없이 표식만 오면 메시지가 질문이다', () {
      final r = ClarificationRequest.fromResponse({
        'needs_clarification': true,
        'message': '언제로 잡을까요?',
      }, const [])!;
      expect(r.question, '언제로 잡을까요?');
      expect(r.missing, isEmpty);
    });

    test('되묻기가 없으면 null', () {
      expect(
        ClarificationRequest.fromResponse(
          {'success': true, 'message': '처리했어요.'},
          [
            {
              'name': 'add_expense',
              'arguments': {'amount': 4500},
            },
          ],
        ),
        isNull,
      );
    });
  });

  group('물은 것 → 답의 종류', () {
    test('목표·할 일', () {
      expect(
        PendingClarification.kindOf(_ask(['goal_hint']), '그거 미뤄줘'),
        ClarifyKind.goal,
      );
      expect(
        PendingClarification.kindOf(_ask(['task_hint']), '방금 끝냈어'),
        ClarifyKind.task,
      );
    });

    test('문장에 단서 없는 시각이 있으면 오전/오후를 묻는 것이다', () {
      final p = _pending(
        '8시 알람',
        _ask(['time'], question: '8시는 오전인가요, 오후인가요?'),
      );
      expect(p.kind, ClarifyKind.ampm);
      expect(p.hour, 8);
      // missing 이 비어도 질문이 오전/오후를 물으면 같다.
      expect(
        PendingClarification.kindOf(
          _ask(const [], question: '아홉 시는 오전인가요, 오후인가요?'),
          '아홉 시 회의',
        ),
        ClarifyKind.ampm,
      );
    });

    test('시각 값이 없으면 시각, 날짜가 없으면 날짜, 그 밖은 칩 없음', () {
      expect(
        PendingClarification.kindOf(_ask(['time']), '내일 회의'),
        ClarifyKind.time,
      );
      expect(
        PendingClarification.kindOf(_ask(['date', 'time']), '회의 잡아줘'),
        ClarifyKind.date,
      );
      final other = _pending('기록해줘', _ask(const []));
      expect(other.kind, ClarifyKind.other);
      expect(other.options(), isEmpty);
    });
  });

  group('답 칩', () {
    test('오전/오후 두 개', () {
      final p = _pending('8시 회의', _ask(['time']));
      expect(p.options().map((o) => o.pm), [false, true]);
    });

    test('날짜는 오늘·내일·모레 + 날짜 고르기', () {
      final p = _pending('회의 잡아줘', _ask(['date']));
      final o = p.options();
      expect(o.take(3).map((x) => x.answer), ['오늘', '내일', '모레']);
      expect(o.last.action, ClarifyAction.pickDate);
    });

    test('시각은 용도에 맞는 자주 쓰는 시각 + 시간 고르기', () {
      final alarm = _pending('알람 맞춰줘', _ask(['time'], intent: 'set_alarm'));
      expect(alarm.options().map((o) => o.hour), [6, 7, 8, null]);
      expect(alarm.options().last.action, ClarifyAction.pickTime);
      final event = _pending('내일 회의', _ask(['time'], intent: 'add_calendar'));
      expect(event.options().map((o) => o.answer).take(3), [
        '오전 10시',
        '오후 3시',
        '오후 7시',
      ]);
    });

    test('목표·할 일 제목은 겹치지 않게 다섯 개까지', () {
      final p = _pending('그거 미뤄줘', _ask(['goal_hint']));
      final titles = ['토익', '토익', '헬스', ' ', '독서', '저축', '코딩', '요가'];
      expect(p.options(goalTitles: titles).map((o) => o.answer), [
        '토익',
        '헬스',
        '독서',
        '저축',
        '코딩',
      ]);
    });
  });

  group('원문과 답 합치기', () {
    test('목표: 가리키는 말을 목표 제목으로 바꾼다(조사째)', () {
      final ask = _ask(['goal_hint']);
      expect(
        _pending('그거 다음 주로 미뤄줘', ask).compose('토익 900점'),
        '토익 900점 다음 주로 미뤄줘',
      );
      expect(_pending('그거를 미뤄줘', ask).compose('토익'), '토익 미뤄줘');
      expect(_pending('목표 진행 어때', ask).compose('토익'), '토익 목표 진행 어때');
    });

    test('할 일: 가리키는 말이 없으면 "<할 일> 완료"', () {
      final ask = _ask(['task_hint']);
      expect(_pending('방금 끝냈어! 완료 처리 부탁해', ask).compose('헬스 30분'), '헬스 30분 완료');
      expect(_pending('그거 끝냈어', ask).compose('영어 단어'), '영어 단어 끝냈어');
    });

    test('오전/오후: 그 시 앞에 넣는다(한글 수사 시각도)', () {
      final ask = _ask(['time']);
      expect(_pending('8시 알람', ask).compose('오후'), '오후 8시 알람');
      expect(_pending('여덟 시에 깨워줘', ask).compose('오전'), '오전 8시에 깨워줘');
      // 시각째로 답하면 그 시각으로 바꾼다.
      expect(_pending('8시 회의', ask).compose('오후 8시 반'), '오후 8시 반 회의');
    });

    test('날짜는 앞에, 시각은 앞의 날짜 말 뒤에', () {
      expect(_pending('회의 잡아줘', _ask(['date'])).compose('내일'), '내일 회의 잡아줘');
      final time = _ask(['time']);
      expect(_pending('내일 회의', time).compose('오후 3시'), '내일 오후 3시 회의');
      expect(_pending('회의 잡아줘', time).compose('오후 3시'), '오후 3시 회의 잡아줘');
      expect(
        _pending('다음 주 금요일 치과', time).compose('오전 10시'),
        '다음 주 금요일 오전 10시 치과',
      );
    });

    test('그 밖: 뒤에 붙인다', () {
      expect(
        _pending('일정 잡아줘', _ask(const [])).compose('내일 3시 치과'),
        '일정 잡아줘 내일 3시 치과',
      );
    });
  });

  group('같이 저장된 것이 있으면 되물은 조각만 붙든다', () {
    test('지출 + 오전/오후 → 알람 조각만(지출이 두 번 들어가지 않게)', () {
      final p = _pending(
        '커피 4500원 쓰고 8시 알람',
        _ask(['time'], question: '8시는 오전인가요, 오후인가요?'),
        savedOthers: true,
      );
      expect(p.sentence, '8시 알람');
      expect(p.compose('오전'), '오전 8시 알람');
    });

    test('조각이 앞 조각의 날을 물려받았으면 그 날을 붙여 둔다', () {
      final p = _pending(
        '내일 오후 3시 치과, 8시 알람',
        _ask(const [], question: '8시는 오전인가요, 오후인가요?'),
        savedOthers: true,
        now: DateTime(2026, 10, 14, 9),
      );
      expect(p.kind, ClarifyKind.ampm);
      expect(p.compose('오후'), '10월 15일 오후 8시 알람');
    });

    test('어느 조각을 물었는지 모르면 붙들지 않는다(질문만)', () {
      expect(
        PendingClarification.from(
          text: '커피 4500원 쓰고 회의 잡아줘',
          request: _ask(['date']),
          savedOthers: true,
        ),
        isNull,
      );
    });
  });

  group('직접 친 말이 답인가', () {
    test('물은 것에 맞는 짧은 말만 답이다', () {
      final goal = _pending('그거 미뤄줘', _ask(['goal_hint']));
      expect(goal.looksLikeAnswer('토익'), isTrue);
      expect(goal.looksLikeAnswer('커피 4500'), isFalse, reason: '금액이면 새 문장');
      expect(goal.looksLikeAnswer('내일 3시 회의'), isFalse, reason: '날짜·시각이면 새 문장');
      expect(goal.looksLikeAnswer('오늘 점심 김밥 먹고 산책했어'), isFalse);

      final ampm = _pending('8시 알람', _ask(['time']));
      expect(ampm.looksLikeAnswer('오후'), isTrue);
      expect(ampm.looksLikeAnswer('저녁 8시'), isTrue);
      expect(ampm.looksLikeAnswer('토익'), isFalse);

      final date = _pending('회의 잡아줘', _ask(['date']));
      expect(date.looksLikeAnswer('금요일'), isTrue);
      expect(date.looksLikeAnswer('오후'), isFalse);
    });

    test('3분이 지나면 끝난 되묻기다', () {
      final asked = DateTime(2026, 10, 14, 9);
      final p = _pending('그거 미뤄줘', _ask(['goal_hint']), now: asked);
      expect(p.expiredAt(asked.add(const Duration(minutes: 2))), isFalse);
      expect(p.expiredAt(asked.add(const Duration(minutes: 3))), isTrue);
    });
  });

  group('칩이 만드는 말은 파서가 그대로 읽는다', () {
    test('시각 답', () {
      expect(koreanTimeAnswer(7, 0), '오전 7시');
      expect(koreanTimeAnswer(15, 30), '오후 3시 30분');
      for (final (h, m) in [
        (0, 0),
        (0, 30),
        (7, 0),
        (12, 0),
        (15, 30),
        (23, 5),
      ]) {
        final hhmm =
            '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
        final info = extractKoreanTimeInfo('${koreanTimeAnswer(h, m)} 회의');
        expect(info?.time, hhmm, reason: koreanTimeAnswer(h, m));
        expect(info?.inferred, isFalse);
      }
    });

    test('날짜 답 — 지난 날짜·다른 해는 연도를 붙인다', () {
      final today = DateTime(2026, 10, 14);
      for (final d in [
        DateTime(2026, 10, 20),
        DateTime(2026, 10, 1),
        DateTime(2027, 1, 3),
      ]) {
        final answer = koreanDateAnswer(d, today: today);
        expect(
          extractKoreanDate('$answer 회의', now: today),
          ymd(d),
          reason: answer,
        );
      }
      expect(koreanDateAnswer(DateTime(2026, 10, 20), today: today), '10월 20일');
    });

    test('합친 문장을 기기 규칙 파서가 저장 호출로 읽는다', () async {
      final now = DateTime(2026, 10, 14, 9);
      final rule = RuleBasedOfflineLlm(now: now);

      final alarm = _pending('8시 알람', _ask(['time'])).compose('오후');
      final a = (await rule.parse(alarm)).single;
      expect(a['name'], 'set_alarm');
      expect(a['arguments']['time'], '20:00');
      expect(a['arguments'].containsKey('ampm_inferred'), isFalse);

      final event = _pending('내일 회의', _ask(['time'])).compose('오후 3시');
      final e = (await rule.parse(event)).single;
      expect(e['name'], 'add_calendar');
      expect(e['arguments']['date'], '2026-10-15');
      expect(e['arguments']['time'], '15:00');
      expect(e['arguments']['title'], '회의');
    });
  });
}
