// 10-06 전시 리허설(범위 G)에서 나온 결함 — 지출 날짜, 버튼 달린 스낵바.
import 'dart:io';

import 'package:daily_app/core/services/expense_category.dart';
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
      // 공용 헬퍼는 스크린리더가 켜졌을 때만 남긴다 — 그 규칙은 app_snack_test 가 본다.
      if (f.path.endsWith('app_snack.dart')) continue;
      final s = f.readAsStringSync();
      final actions = 'SnackBarAction('.allMatches(s).length;
      final persists = 'persist: false'.allMatches(s).length;
      if (actions > persists) offenders.add(f.path);
    }
    expect(offenders, isEmpty);
  });

  group('오프라인 지출 분류 채우기(확인 리허설 관찰)', () {
    test('낱말로 분류를 고르고, 모르면 비워 둔다', () {
      expect(guessExpenseCategory('점심값 9천원 썼어'), '식비');
      expect(guessExpenseCategory('아메리카노랑 케이크 6천원'), '카페');
      expect(guessExpenseCategory('어제 택시 만 2천원'), '교통');
      expect(guessExpenseCategory('5만원 이체했어'), isNull);
    });

    test('금액이 든 조각의 낱말을 보고, 이미 있는 분류는 두며, 다른 호출은 건드리지 않는다', () {
      final out = fillExpenseCategories([
        {
          'name': 'add_calendar',
          'arguments': {'title': '치과 예약'},
        },
        {
          'name': 'add_expense',
          'arguments': {'amount': 9000},
        },
        {
          'name': 'add_expense',
          'arguments': {'amount': 4500, 'category': '생활'},
        },
      ], '내일 치과 예약하고 점심값 9천원 썼고 4,500원은 생필품');
      expect(out[0]['arguments'], {'title': '치과 예약'});
      expect(out[1]['arguments']['category'], '식비');
      expect(out[2]['arguments']['category'], '생활');
    });
  });
}
