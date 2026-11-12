// 백엔드 응답에 앱의 결정적 규칙을 덧입히는 후처리 — 클라우드 경로와 온디바이스
// 경로가 같은 날짜·시각 규칙을 지나야 한다(리허설에서 갈라졌던 두 사례를 고정).
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sunday = DateTime(2026, 9, 27); // 일요일 — 월요일 시작 주의 마지막 날

  Map<String, dynamic> call(String name, Map<String, dynamic> args) => {
    'name': name,
    'arguments': args,
  };

  group('harmonizeBackendCalls — 날짜', () {
    test('다음주 목요일: 모델이 다다음 주로 계산해도 돌아오는 목요일로 덮어쓴다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '회의',
            'date': '2026-10-08',
            'time': '15:00',
          }),
        ],
        '다음주 목요일 오후 3시 회의 잡아줘',
        now: sunday,
      );
      expect(out.single['arguments']['date'], '2026-10-01');
      expect(out.single['arguments']['time'], '15:00');
      expect(out.single['arguments']['ampm_inferred'], isNull, reason: '명시 시각');
    });

    test('날짜 표현이 없거나 둘 이상이면 모델 값을 둔다', () {
      final none = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '회의', 'date': '2026-10-08'}),
        ],
        '회의 일정 넣어줘',
        now: sunday,
      );
      expect(none.single['arguments']['date'], '2026-10-08');
      final two = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '회의', 'date': '2026-09-28'}),
        ],
        '내일이나 모레 회의',
        now: sunday,
      );
      expect(two.single['arguments']['date'], '2026-09-28');
    });

    test("'지난 금요일'은 서버의 지난 날짜를 다음 금요일로 덮지 않는다", () {
      final wednesday = DateTime(2026, 9, 23);
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '회의', 'date': '2026-09-18'}),
        ],
        '지난 금요일 회의 기록해줘',
        now: wednesday,
      );
      expect(out.single['arguments']['date'], '2026-09-18');
      final spent = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 4500, 'date': '2026-09-16'}),
        ],
        '저번 수요일 커피 4500원 썼어',
        now: wednesday,
      );
      expect(spent.single['arguments']['date'], '2026-09-16');
    });

    test("13번: 'N일 뒤'도 코드가 계산한다", () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '병원', 'date': '2026-10-03'}),
        ],
        '3일 뒤 오후 2시 병원',
        now: sunday,
      );
      expect(out.single['arguments']['date'], '2026-09-30');
    });

    // 10-06 전시 리허설 결함 1 로 바뀐 기대값: 예전에는 지출도 '내일'을 공유했다. 이미 쓴
    // 돈('썼어')이고 그 조각에 날짜 말이 없으니 오늘이다(past_spend.dart).
    test('호출이 둘이고 날짜 표현이 하나여도, 이미 쓴 지출은 그 날짜를 물려받지 않는다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '치과',
            'date': '2026-09-29',
            'time': '15:00',
          }),
          call('add_expense', {'amount': 9000}),
        ],
        '내일 오후 3시 치과 예약하고 점심값 9천원 썼어',
        now: sunday,
      );
      expect(out[0]['arguments']['date'], '2026-09-28');
      expect(out[0]['arguments']['time'], '15:00');
      expect(out[1]['arguments']['amount'], 9000);
      expect(out[1]['arguments']['date'], '2026-09-27', reason: '오늘(일요일)');
    });

    test('30번: 월요일 회의 + 지출 — 작년 요일로 돌아온 날짜를 돌아오는 월요일로', () {
      final wed = DateTime(2026, 9, 30);
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '회의',
            'date': '2025-10-06',
            'time': '09:00',
          }),
          call('add_expense', {'amount': 10000, 'date': '2025-10-06'}),
        ],
        '월요일 아침 9시 회의 잡고 점심값 만 원 기록',
        now: wed,
      );
      expect(out[0]['arguments']['date'], '2026-10-05');
      expect(
        out[1]['arguments']['date'],
        '2026-10-05',
        reason: '같은 날짜 표현을 공유한다',
      );
    });

    test('15번: 기준일이 말일이면 이번 달 말일은 오늘', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '월세 송금',
            'date': '2026-10-31',
            'time': '17:00',
          }),
        ],
        '이번 달 말일 오후 5시 월세 송금',
        now: DateTime(2026, 9, 30),
      );
      expect(out.single['arguments']['date'], '2026-09-30');
    });

    test("'N월 N일'이 지났으면 내년 — 온라인과 규칙 파서가 같은 해를 저장한다", () async {
      final may = DateTime(2026, 5, 1);
      const text = '3월 5일 오후 2시 건강검진';
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '건강검진',
            'date': '2027-03-05',
            'time': '14:00',
          }),
        ],
        text,
        now: may,
      );
      final offline = await RuleBasedOfflineLlm(now: may).parse(text);
      expect(out.single['arguments']['date'], '2027-03-05');
      expect(offline.single['arguments']['date'], '2027-03-05');
    });

    test('지난 월·일에 쓴 돈은 올해 그 날 — 온라인·오프라인 같게', () async {
      final may = DateTime(2026, 5, 1);
      const text = '3월 5일에 커피 4500원 썼어';
      final out = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 4500, 'date': '2026-03-05'}),
        ],
        text,
        now: may,
      );
      final offline = await RuleBasedOfflineLlm(now: may).parse(text);
      expect(out.single['arguments']['date'], '2026-03-05');
      expect(offline.single['arguments']['date'], '2026-03-05');
    });

    test('연도를 말한 문장은 그대로 둔다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '동창회', 'date': '2025-10-06'}),
        ],
        '2025년 10월 6일 동창회 기록',
        now: DateTime(2026, 9, 30),
      );
      expect(out.single['arguments']['date'], '2025-10-06');
    });
  });

  group('harmonizeBackendCalls — 호출 수 = 의도 조각 수이면 조각 날짜', () {
    final wed = DateTime(2026, 9, 30);

    test('33번: 서버가 헬스를 금요일에 둬도 조각의 토요일로', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '회식', 'date': '2026-10-02'}),
          call('add_calendar', {
            'title': '헬스',
            'date': '2026-10-02',
            'time': '10:00',
          }),
        ],
        '이번 주 금요일 저녁 회식하고 토요일 아침 10시 헬스',
        now: wed,
      );
      expect(out[0]['arguments']['date'], '2026-10-02');
      expect(out[1]['arguments']['date'], '2026-10-03');
      expect(out[1]['arguments']['time'], '10:00');
    });

    // 10-03 알람 날짜 칸 이후: 날짜 없는 알람이 오늘 밤에 울리지 않게 전날로 맞춘다.
    test('35번: 하루 전 알림 조각 — 알람은 면접 전날', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '면접',
            'date': '2026-10-20',
            'time': '14:00',
          }),
          call('set_alarm', {'label': '알림', 'time': '20:00'}),
        ],
        '10월 20일 오후 2시 면접 넣고 하루 전 저녁 8시에 알림',
        now: wed,
      );
      expect(out[0]['arguments']['date'], '2026-10-20');
      expect(out[1]['arguments']['date'], '2026-10-19');
      expect(out[1]['arguments']['time'], '20:00');
    });

    test('조각 수와 호출 수가 다르면 날짜 표현이 여럿일 때 서버 값을 둔다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '회식', 'date': '2026-10-02'}),
        ],
        '이번 주 금요일 저녁 회식하고 토요일 아침 10시 헬스',
        now: wed,
      );
      expect(out.single['arguments']['date'], '2026-10-02');
    });
  });

  group('harmonizeBackendCalls — 문장에 없던 시각 제거', () {
    final wed = DateTime(2026, 9, 30);

    test("40번: '저녁'만 있고 시가 없으면 종일 일정", () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '회식',
            'date': '2026-10-02',
            'time': '19:00',
          }),
        ],
        '이번주 금욜 저녁 회식 있음',
        now: wed,
      );
      expect(out.single['arguments'].containsKey('time'), isFalse);
      expect(out.single['arguments']['date'], '2026-10-02');
    });

    test('29번: 두 일정 중 시가 없는 쪽만 지운다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '병원',
            'date': '2026-10-01',
            'time': '14:00',
          }),
          call('add_calendar', {
            'title': '영화 예매',
            'date': '2026-10-01',
            'time': '19:00',
          }),
        ],
        '내일 2시 병원 가고 저녁엔 영화 예매',
        now: wed,
      );
      expect(out[0]['arguments']['time'], '14:00');
      expect(out[1]['arguments'].containsKey('time'), isFalse);
    });

    test('한글 수사·HH:MM 표기·반 시각은 문장에 있는 시각이다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '발표',
            'date': '2026-10-12',
            'time': '10:00',
          }),
          call('add_calendar', {
            'title': '야근',
            'date': '2026-10-02',
            'time': '23:30',
          }),
        ],
        '다담주 월요일 오전 열시 발표 잡고 금요일 밤 열한시 반 야근',
        now: wed,
      );
      expect(out[0]['arguments']['time'], '10:00');
      expect(out[1]['arguments']['time'], '23:30');
      final colon = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': 'a', 'time': '15:00'}),
          call('add_calendar', {'title': 'b', 'time': '17:00'}),
        ],
        '15:00 회의랑 17:00 미팅',
        now: wed,
      );
      expect(colon[0]['arguments']['time'], '15:00');
      expect(colon[1]['arguments']['time'], '17:00');
    });

    test('알람은 시각을 지우지 않는다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '동창회', 'time': '19:00'}),
          call('set_alarm', {'label': '동창회', 'time': '06:30'}),
        ],
        '다음 주 화요일 저녁 7시 동창회 넣고 6시 반 알람도',
        now: wed,
      );
      expect(out[1]['arguments']['time'], '06:30');
    });
  });

  group('harmonizeBackendCalls — 오전/오후 표식', () {
    test('9시 회의: 서버가 표식 없이 시각만 주면 규칙 기본값(오후) + 표식을 붙인다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '회의',
            'date': '2026-09-29',
            'time': '09:00',
          }),
        ],
        '모레 9시 회의 잡아줘',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '21:00');
      expect(out.single['arguments']['ampm_inferred'], 1);
    });

    test('알람은 오전 기본값 + 표식', () {
      final out = harmonizeBackendCalls(
        [
          call('set_alarm', {'label': '알람', 'time': '20:00'}),
        ],
        '8시에 알람 맞춰줘',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '08:00');
      expect(out.single['arguments']['ampm_inferred'], 1);
    });

    test('서버가 이미 표식을 붙였으면 서버 값을 존중한다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '회의',
            'time': '09:00',
            'ampm_inferred': 1,
          }),
        ],
        '모레 9시 회의 잡아줘',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '09:00');
      expect(out.single['arguments']['ampm_inferred'], 1);
    });

    test('밤 12시는 그 날 밤의 자정 — 서버가 낮 12시로 읽어도 다음 날 00:00', () {
      final out = harmonizeBackendCalls(
        [
          call('set_alarm', {
            'label': '과제 제출',
            'time': '12:00',
            'date': '2026-09-27',
          }),
        ],
        '오늘 밤 12시에 과제 제출 알람',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '00:00');
      expect(out.single['arguments']['date'], '2026-09-28');
      expect(out.single['arguments']['ampm_inferred'], isNull);
    });

    test('명시 단서가 있으면 규칙 시각으로 맞추되 표식은 없다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {'title': '회의', 'time': '09:00'}),
        ],
        '내일 저녁 9시 회의',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '21:00');
      expect(out.single['arguments']['ampm_inferred'], isNull);
    });

    test('짧은 입력은 서버 결과 그대로 — 단위 없는 금액·완료·내일 3시 회의', () {
      final taxi = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 15000, 'merchant': '택시'}),
        ],
        '택시비 15000 썼어',
        now: sunday,
      );
      expect(taxi.single['name'], 'add_expense', reason: '금액 없음으로 버리지 않는다');
      expect(taxi.single['arguments']['amount'], 15000);
      final yesterday = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 15000, 'date': '2026-09-26'}),
        ],
        '어제 택시비 15000 썼어',
        now: sunday,
      );
      expect(yesterday.single['name'], 'add_expense', reason: '일정으로 바꾸지 않는다');
      expect(yesterday.single['arguments']['date'], '2026-09-26');
      final coffee = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 4500, 'category': '카페'}),
        ],
        '커피 4500',
        now: sunday,
      );
      expect(coffee.single['name'], 'add_expense');
      expect(coffee.single['arguments']['amount'], 4500);
      final lunch = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 9000}),
        ],
        '점심 9000원',
        now: sunday,
      );
      expect(lunch.single['arguments']['amount'], 9000);
      final done = [
        call('complete_task', {'task_hint': '헬스'}),
      ];
      expect(harmonizeBackendCalls(done, '헬스 완료', now: sunday), done);
      final meeting = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '회의',
            'date': '2026-09-28',
            'time': '03:00',
          }),
        ],
        '내일 3시 회의',
        now: sunday,
      );
      expect(meeting.single['arguments']['date'], '2026-09-28');
      expect(meeting.single['arguments']['time'], '15:00');
      expect(meeting.single['arguments']['ampm_inferred'], isNull);
    });

    test('정기 수입에 서버가 빠뜨린 반복일을 채운다', () {
      final out = harmonizeBackendCalls(
        [
          call('add_income', {
            'amount': 3000000,
            'category': '급여',
            'is_recurring': 1,
          }),
        ],
        '매월 25일 월급 300만원 들어와',
        now: sunday,
      );
      expect(out.single['arguments']['recur_day'], 25);
    });

    test('금액·다른 함수는 건드리지 않는다', () {
      final calls = [
        call('add_expense', {'amount': 9000, 'date': '2026-09-27'}),
      ];
      final out = harmonizeBackendCalls(calls, '커피 4500원 두 잔 샀어', now: sunday);
      expect(out.single['arguments']['amount'], 9000);
    });

    test('서버가 빠뜨린 지출 분류는 문장 낱말로 채우고, 준 분류는 둔다', () {
      // 11-12 리허설: 서버 모델이 '점심값' 지출에 분류를 넣지 않아 미분류로 저장됐다.
      final out = harmonizeBackendCalls(
        [
          call('add_calendar', {
            'title': '치과 예약',
            'date': '2026-09-28',
            'time': '15:00',
          }),
          call('add_expense', {'amount': 9000, 'merchant': '점심값'}),
        ],
        '내일 오후 3시 치과 예약하고 점심값 9천원 썼어',
        now: sunday,
      );
      expect(out[1]['arguments']['category'], '식비', reason: '치과(의료) 조각이 아니다');

      final given = harmonizeBackendCalls(
        [
          call('add_expense', {'amount': 4500, 'category': '간식'}),
        ],
        '커피 4500',
        now: sunday,
      );
      expect(given.single['arguments']['category'], '간식');
    });
  });
}
