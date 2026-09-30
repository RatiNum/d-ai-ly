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

    test('시각만 있어도 일정 어휘가 있으면 오늘 일정', () async {
      final r = await rules.parse('금요일 7시 회식');
      expect(r.single['name'], 'add_calendar');
      expect(r.single['arguments']['time'], '19:00');
      final s = await rules.parse('토요일 5시 영화');
      expect(s.single['arguments']['time'], '17:00');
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
