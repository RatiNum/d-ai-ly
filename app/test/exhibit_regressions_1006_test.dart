// 10-06 전시 리허설(범위 G)에서 나온 결함 — 지출 날짜, 버튼 달린 스낵바.
import 'dart:io';

import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/past_spend.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime(2026, 10, 6, 10); // 화요일
  const text = '내일 오후 3시 치과 예약하고 점심값 9천원 썼어';

  group('이미 쓴 돈은 앞 조각의 미래 날짜를 물려받지 않는다(결함 1)', () {
    test('서버 응답 보정', () {
      final out = harmonizeBackendCalls(
        [
          {
            'name': 'add_calendar',
            'arguments': {
              'title': '치과 예약',
              'date': '2026-10-07',
              'time': '15:00',
            },
          },
          {
            'name': 'add_expense',
            'arguments': {
              'amount': 9000,
              'category': '식비',
              'date': '2026-10-07',
            },
          },
        ],
        text,
        now: now,
      );
      expect(out[0]['arguments']['date'], '2026-10-07');
      expect(out[1]['arguments']['date'], '2026-10-06');
    });

    test('규칙 파서', () async {
      final out = await RuleBasedOfflineLlm(now: now).parse(text);
      final exp = out.firstWhere((c) => c['name'] == 'add_expense');
      expect(exp['arguments']['date'], '2026-10-06');
      final cal = out.firstWhere((c) => c['name'] == 'add_calendar');
      expect(cal['arguments']['date'], '2026-10-07');
    });

    test('기기 모델 묶기(조각 짝짓기)', () {
      FunctionGemmaLlm.debugNow = now;
      addTearDown(() => FunctionGemmaLlm.debugNow = null);
      final out = FunctionGemmaLlm.assemble(
        text,
        [
          {
            'name': 'add_calendar',
            'arguments': {'title': '치과 예약', 'time': '15:00'},
          },
          {
            'name': 'add_expense',
            'arguments': {'amount': 9000},
          },
        ],
        null,
        now: now,
      );
      expect(out[0]['arguments']['date'], '2026-10-07');
      expect(out[1]['arguments']['date'], '2026-10-06');
    });

    test('조각에 날짜 말이 있거나 아직 안 쓴 돈이면 그대로', () {
      expect(
        clampPastSpendDate('2026-10-07', '내일 회비 3만원 냈어', now),
        '2026-10-07',
      );
      expect(
        clampPastSpendDate('2026-10-07', '회비 3만원 낼 예정', now),
        '2026-10-07',
      );
      expect(clampPastSpendDate('2026-10-05', '9천원 썼어', now), '2026-10-05');
    });
  });

  test('버튼 달린 스낵바는 모두 저절로 닫힌다(결함 3)', () {
    // Flutter 는 action 이 있으면 persist 기본값이 true 라 직접 닫기 전까지 남는다.
    final offenders = <String>[];
    for (final f in Directory('lib').listSync(recursive: true)) {
      if (f is! File || !f.path.endsWith('.dart')) continue;
      final s = f.readAsStringSync();
      final actions = 'SnackBarAction('.allMatches(s).length;
      final persists = 'persist: false'.allMatches(s).length;
      if (actions > persists) offenders.add(f.path);
    }
    expect(offenders, isEmpty);
  });
}
