// 규칙 기반 오프라인 파서(BASIC 4함수) 검증. 순수 로직 — 어느 디바이스에서든 동일.
// 실행: flutter test integration_test/offline_parser_test.dart -d windows
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

import 'package:daily_app/core/services/rule_based_offline_llm.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  const llm = RuleBasedOfflineLlm();

  test('지출: 금액·사용처·어제 날짜', () async {
    final r = await llm.parse('어제 스타벅스에서 4500원 썼어');
    expect(r.single['name'], 'add_expense');
    final a = r.single['arguments'] as Map;
    expect(a['amount'], 4500);
    expect(a['merchant'], '스타벅스');
    final yesterday = DateTime.now()
        .subtract(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);
    expect(a['date'], yesterday);
  });

  test('지출: 만원·천원 단위', () async {
    expect(((await llm.parse('점심으로 3만원 결제')).single['arguments'] as Map)['amount'],
        30000);
    expect(((await llm.parse('9천원 냈어')).single['arguments'] as Map)['amount'], 9000);
    expect(
        ((await llm.parse('3만 5천원 지출')).single['arguments'] as Map)['amount'], 35000);
  });

  test('수입: 월급 + 정기', () async {
    final r = await llm.parse('매월 월급 300만원 입금');
    expect(r.single['name'], 'add_income');
    final a = r.single['arguments'] as Map;
    expect(a['amount'], 3000000);
    expect(a['category'], '급여');
    expect(a['is_recurring'], 1);
  });

  test('알람: 오후·반·매일', () async {
    final r = await llm.parse('매일 오후 7시 반 알람');
    expect(r.single['name'], 'set_alarm');
    final a = r.single['arguments'] as Map;
    expect(a['time'], '19:30');
    expect(a['repeat'], 'daily');
  });

  test('알람: 아침 기상', () async {
    final a =
        (await llm.parse('아침 7시에 깨워줘')).single['arguments'] as Map;
    expect(a['time'], '07:00');
    expect(a['label'], '기상');
  });

  test('일정: 내일 + 시각 + 제목', () async {
    final r = await llm.parse('내일 오후 3시 팀 미팅');
    expect(r.single['name'], 'add_calendar');
    final a = r.single['arguments'] as Map;
    expect(a['title'], '팀 미팅');
    expect(a['time'], '15:00');
    final tomorrow = DateTime.now()
        .add(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);
    expect(a['date'], tomorrow);
  });

  test('모호한 입력은 빈 결과(추측 금지)', () async {
    expect(await llm.parse('오늘 기분 좋다'), isEmpty);
    expect(await llm.parse('돈 썼어'), isEmpty); // 금액 없음
  });
}
