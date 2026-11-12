// 규칙 기반 오프라인 파서 — 비교 실험(compare_50)에서 온디바이스 체인이 빈손이던
// 문장들이 규칙만으로 일정이 되는지, 잡담·범위 밖 문장은 여전히 빈손인지.
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const rules = RuleBasedOfflineLlm();

  group('RuleBasedOfflineLlm — 일정 어휘 없는 일정 문장', () {
    test('날짜가 있으면 남는 명사구를 제목으로 일정을 만든다', () async {
      final r = await rules.parse('10월 31일 저녁 6시 핼러윈 파티');
      expect(r.single['name'], 'add_calendar');
      expect(r.single['arguments']['title'], '핼러윈 파티');
      expect(r.single['arguments']['time'], '18:00');
      expect(r.single['arguments']['date'], isNotNull);
    });

    test('줄임말·한글 수사 문장', () async {
      final a = await rules.parse('이번주 금욜 저녁 회식 있음');
      expect(a.single['name'], 'add_calendar');
      expect(a.single['arguments']['title'], '회식');
      expect(
        a.single['arguments'].containsKey('time'),
        isFalse,
        reason: '시가 없다',
      );
      final b = await rules.parse('담주 화욜 세시에 미팅ㅇㅇ');
      expect(b.single['arguments']['title'], '미팅');
      expect(b.single['arguments']['time'], '15:00');
      final c = await rules.parse('낼 저녁 7시 반 친구랑 밥');
      expect(c.single['arguments']['title'], '친구랑 밥');
      expect(c.single['arguments']['time'], '19:30');
    });

    test("'N시간'은 시각이 아니라 제목에 남는다", () async {
      final r = await rules.parse('내일 2시간 등산');
      expect(r.single['name'], 'add_calendar');
      expect(r.single['arguments']['title'], '2시간 등산');
      expect(r.single['arguments'].containsKey('time'), isFalse);
    });

    test('밤 12시·밤 1시는 자정 넘은 시각, 날짜도 다음 날', () async {
      final tuesday = RuleBasedOfflineLlm(now: DateTime(2026, 8, 11, 9));
      final r = await tuesday.parse('오늘 밤 12시 과제 제출 일정');
      expect(r.single['arguments']['time'], '00:00');
      expect(r.single['arguments']['date'], '2026-08-12');
      expect(r.single['arguments']['ampm_inferred'], isNull);
      final a = await tuesday.parse('밤 1시에 알람 맞춰줘');
      expect(a.single['name'], 'set_alarm');
      expect(a.single['arguments']['time'], '01:00');
      expect(a.single['arguments']['ampm_inferred'], isNull);
    });

    test('존댓말 요청(-습니다·-ㅂ니다)도 일정을 만든다', () async {
      final r = await rules.parse('내일 오후 3시 치과 예약 부탁드립니다');
      expect(r.single['name'], 'add_calendar');
      expect(r.single['arguments']['time'], '15:00');
    });

    test('시각만 있어도 일정 어휘가 있으면 오늘 일정', () async {
      final r = await rules.parse('금요일 7시 회식');
      expect(r.single['name'], 'add_calendar');
      expect(r.single['arguments']['time'], '19:00');
      final s = await rules.parse('토요일 5시 영화');
      expect(s.single['arguments']['time'], '17:00');
    });
  });

  group('RuleBasedOfflineLlm — 복합 의도 8문장(compare_50 D 유형)', () {
    test('29: 병원 14:00 + 영화 예매(시각 없음, 같은 날)', () async {
      final r = await rules.parse('내일 2시 병원 가고 저녁엔 영화 예매');
      expect(r.length, 2);
      expect(r[0]['arguments']['title'], '병원');
      expect(r[0]['arguments']['time'], '14:00');
      expect(r[1]['arguments']['title'], contains('영화'));
      expect(r[1]['arguments'].containsKey('time'), isFalse);
      expect(r[1]['arguments']['date'], r[0]['arguments']['date']);
    });

    test('30·36: 일정 + 지출', () async {
      final a = await rules.parse('월요일 아침 9시 회의 잡고 점심값 만 원 기록');
      expect(a.map((c) => c['name']), ['add_calendar', 'add_expense']);
      expect(a[0]['arguments']['title'], '회의');
      expect(a[0]['arguments']['time'], '09:00');
      expect(a[1]['arguments']['amount'], 10000);
      final b = await rules.parse('내일 오후 3시 치과 예약하고 점심값 9천원 썼어');
      expect(b.map((c) => c['name']), ['add_calendar', 'add_expense']);
      expect(b[0]['arguments']['title'], '치과 예약');
      expect(b[1]['arguments']['amount'], 9000);
    });

    test('31·34·35: 일정 + 알람', () async {
      final a = await rules.parse('다음 주 화요일 저녁 7시 동창회 넣고 6시 반 알람도');
      expect(a.map((c) => c['name']), ['add_calendar', 'set_alarm']);
      expect(a[0]['arguments']['title'], '동창회');
      expect(a[0]['arguments']['time'], '19:00');
      expect(a[1]['arguments']['time'], '18:30');
      expect(a[1]['arguments']['ampm_inferred'], 1);
      final b = await rules.parse('모레 아침 8시 출근 알람이랑 저녁 7시 요가');
      expect(b.map((c) => c['name']), ['set_alarm', 'add_calendar']);
      expect(b[0]['arguments']['label'], '출근');
      expect(b[0]['arguments']['time'], '08:00');
      expect(b[1]['arguments']['title'], '요가');
      expect(b[1]['arguments']['time'], '19:00');
      expect(b[1]['arguments']['date'], isNotNull, reason: "'모레'를 물려받는다");
      final c = await rules.parse('10월 20일 오후 2시 면접 넣고 하루 전 저녁 8시에 알림');
      expect(c.map((x) => x['name']), ['add_calendar', 'set_alarm']);
      expect(c[0]['arguments']['title'], '면접');
      expect(c[0]['arguments']['time'], '14:00');
      expect(c[1]['arguments']['time'], '20:00');
    });

    test('32·33: 일정 둘, 둘째는 날짜를 물려받거나 자기 날짜를 쓴다', () async {
      final a = await rules.parse('내일 오전 10시 치과, 오후 3시 은행');
      expect(a.length, 2);
      expect(a[0]['arguments']['title'], '치과');
      expect(a[0]['arguments']['time'], '10:00');
      expect(a[1]['arguments']['title'], '은행');
      expect(a[1]['arguments']['time'], '15:00');
      expect(a[1]['arguments']['date'], a[0]['arguments']['date']);
      final b = await rules.parse('이번 주 금요일 저녁 회식하고 토요일 아침 10시 헬스');
      expect(b.length, 2);
      expect(b[0]['arguments']['title'], '회식');
      expect(b[0]['arguments'].containsKey('time'), isFalse);
      expect(b[1]['arguments']['title'], '헬스');
      expect(b[1]['arguments']['time'], '10:00');
      expect(b[1]['arguments']['date'], isNot(b[0]['arguments']['date']));
    });
  });

  group('RuleBasedOfflineLlm — 만들지 말아야 하는 문장', () {
    test('잡담·질문은 날짜가 있어도 빈손', () async {
      expect(await rules.parse('오늘 점심 뭐 먹지'), isEmpty);
      expect(await rules.parse('내일 뭐 하지'), isEmpty);
    });

    test('시각이 있어도 일정 어휘가 없으면 빈손', () async {
      expect(await rules.parse('3시라는 숫자가 좋아'), isEmpty);
    });

    test('날짜도 시각도 없으면 빈손', () async {
      expect(await rules.parse('기록해줘'), isEmpty);
      expect(await rules.parse('회의 자료 좀 대신 만들어줘'), isEmpty);
      expect(await rules.parse('그거 다음 주로 미뤄줘'), isEmpty);
    });
  });

  group('RuleBasedOfflineLlm — 짧은 입력(최근 입력 칩)', () {
    final wed = RuleBasedOfflineLlm(now: DateTime(2026, 9, 30, 10));

    test("'커피 4500' · '점심 9000원'은 동사 없이도 지출", () async {
      final coffee = await wed.parse('커피 4500');
      expect(coffee.single['name'], 'add_expense');
      expect(coffee.single['arguments']['amount'], 4500);
      expect(coffee.single['arguments']['merchant'], '커피');
      expect(coffee.single['arguments'].containsKey('date'), isFalse);
      final lunch = await wed.parse('점심 9000원');
      expect(lunch.single['name'], 'add_expense');
      expect(lunch.single['arguments']['amount'], 9000);
      // '점심에'는 때 말 — 지출이지만 사용처는 비운다.
      final atLunch = await wed.parse('점심에 4천원');
      expect(atLunch.single['name'], 'add_expense');
      expect(atLunch.single['arguments'].containsKey('merchant'), isFalse);
    });

    test("'택시비 15000 썼어'는 단위 없는 금액의 지출, 어제면 어제 날짜", () async {
      final taxi = await wed.parse('택시비 15000 썼어');
      expect(taxi.single['name'], 'add_expense');
      expect(taxi.single['arguments']['amount'], 15000);
      final y = await wed.parse('어제 택시 15000');
      expect(y.single['name'], 'add_expense');
      expect(y.single['arguments']['date'], '2026-09-29');
      expect(
        (await wed.parse('택시비 1.5만원 썼어')).single['arguments']['amount'],
        15000,
      );
    });

    test('쓴 시각이 앞에 붙은 짧은 메모도 지출(11-12)', () async {
      final y = await wed.parse('어제 3시에 커피 4500원');
      expect(y.single['name'], 'add_expense');
      expect(y.single['arguments']['amount'], 4500);
      expect(y.single['arguments']['merchant'], '커피');
      expect(y.single['arguments']['date'], '2026-09-29');
      final today = await wed.parse('오늘 오후 2시 점심 9000원');
      expect(today.single['name'], 'add_expense');
      expect(today.single['arguments']['amount'], 9000);
      // 지난날이면 일정 어휘가 있어도 쓴 돈이다(지난 일정은 만들지 않는다).
      final dinner = await wed.parse('어제 저녁 7시 밥 9000원');
      expect(dinner.single['name'], 'add_expense');
      expect(dinner.single['arguments']['merchant'], '밥');
    });

    test('오늘·미래의 시각 + 일정 어휘 + 금액은 지금처럼 일정', () async {
      final meeting = await wed.parse('3시 회의 4500원');
      expect(meeting.single['name'], 'add_calendar');
      expect(meeting.single['arguments']['time'], '15:00');
      final dentist = await wed.parse('내일 3시에 치과 30000원');
      expect(dentist.single['name'], 'add_calendar');
      expect(dentist.single['arguments']['date'], '2026-10-01');
      // 미래 날짜의 메모는 아직 쓴 돈이 아니다.
      expect(
        (await wed.parse('내일 3시에 커피 4500원')).single['name'],
        isNot('add_expense'),
      );
    });

    test("'내일 3시 회의'는 내일 15:00 회의", () async {
      final r = await wed.parse('내일 3시 회의');
      expect(r.single['name'], 'add_calendar');
      expect(r.single['arguments']['title'], '회의');
      expect(r.single['arguments']['date'], '2026-10-01');
      expect(r.single['arguments']['time'], '15:00');
    });

    test("'헬스 완료'는 기록·일정을 지어내지 않는다", () async {
      expect(await wed.parse('헬스 완료'), isEmpty);
    });

    test('숫자만으로는 지출이 아니다 — 미래 날짜·수량 단위·문장 중간 숫자', () async {
      expect(await wed.parse('내일 헬스장 30000'), isEmpty);
      expect(await wed.parse('3000보 걷기'), isEmpty);
      final kickoff = await wed.parse('내일 2026 프로젝트 킥오프');
      expect(kickoff.single['name'], 'add_calendar');
    });

    test('일정과 짧은 지출 메모가 이어지면 둘 다', () async {
      final r = await wed.parse('내일 3시 회의하고 커피 4500');
      expect(r.map((c) => c['name']), ['add_calendar', 'add_expense']);
      expect(r[1]['arguments']['amount'], 4500);
      expect(
        r[1]['arguments'].containsKey('date'),
        isFalse,
        reason: '내일을 물려받지 않는다',
      );
    });

    test("'매월 25일 월급'은 반복일까지 채운 정기 수입", () async {
      final r = await wed.parse('매월 25일 월급 300만원 들어와');
      expect(r.single['name'], 'add_income');
      expect(r.single['arguments']['is_recurring'], 1);
      expect(r.single['arguments']['recur_day'], 25);
      expect(r.single['arguments']['category'], '월급');
    });
  });

  group('RuleBasedOfflineLlm — 기존 경로 유지', () {
    test('지출·수입·알람 우선순위', () async {
      expect((await rules.parse('어제 택시비 9500원')).single['name'], 'add_expense');
      expect((await rules.parse('월급 280만원 들어왔어')).single['name'], 'add_income');
      expect(
        (await rules.parse('내일 아침 8시 알람 맞춰줘')).single['name'],
        'set_alarm',
      );
    });
  });
}
