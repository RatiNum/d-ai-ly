// 채점기(finetune/challenge_eval.py)와 앱 후처리의 **교차 언어 일치** 검증.
//
// 파이썬 채점기는 이 파일들의 손 옮김(미러)이다. 두 벌이 갈라지면
// finetune/README.md 의 도전 세트 수치는 앱이 실제로 내는 값이 아니게 되는데,
// 각자 자기 구현만 보는 기존 단위 테스트로는 그걸 잡을 수 없다.
//
// 골든은 `python finetune/parity_golden.py` 가 파이썬 출력으로 생성한다.
// 앱 쪽을 고치면 이 테스트가, 파이썬 쪽을 고치면 `parity_golden.py --check` 가 깨진다.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/korean_datetime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final raw = File('test/fixtures/parity_golden.json').readAsStringSync();
  final golden = jsonDecode(raw) as Map<String, dynamic>;
  final parts = (golden['today'] as String).split('-').map(int.parse).toList();
  final today = DateTime(parts[0], parts[1], parts[2]);
  final llm = FunctionGemmaLlm.instance;

  setUpAll(() => FunctionGemmaLlm.debugNow = today);
  tearDownAll(() => FunctionGemmaLlm.debugNow = null);

  List<String> strs(dynamic v) => (v as List).cast<String>();

  test('한국어 보정 헬퍼가 파이썬 채점기와 동일한 값을 낸다', () {
    for (final c in (golden['helpers'] as List).cast<Map<String, dynamic>>()) {
      final t = c['text'] as String;
      final why = 'text="$t"';
      expect(splitKoreanClauses(t), strs(c['splitClauses']), reason: why);
      expect(actionClauses(t), strs(c['actionClauses']), reason: why);
      expect(clauseHasContent(t), c['hasContent'], reason: why);
      expect(countKoreanAmountExprs(t), c['amountCount'], reason: why);
      expect(
        (koreanAmountValues(t).toList()..sort()),
        (c['amountValues'] as List).cast<int>(),
        reason: why,
      );
      expect(extractKoreanAmount(t), c['amount'], reason: why);
      expect(countKoreanDateExprs(t), c['dateCount'], reason: why);
      expect(extractKoreanDate(t, now: today), c['date'], reason: why);
      expect(countKoreanTimeExprs(t), c['timeCount'], reason: why);
      expect(extractKoreanTime(t), c['time'], reason: why);
      // 오전/오후 모호성 1층 규칙 — 용도 추정·기본값·추정 표식이 채점기와 같다.
      expect(timeIntentOf(t).name, c['timeIntent'], reason: why);
      expect(
        extractKoreanTimeInfo(t)?.inferred,
        c['timeInferred'],
        reason: why,
      );
      final inferred = c['ampmInferred'] as Map<String, dynamic>;
      for (final name in ['add_calendar', 'set_alarm']) {
        expect(
          ampmInferredFor(name, t, totalCalls: 1),
          inferred[name],
          reason: '$why name=$name',
        );
      }
    }
  });

  test('dropGhostAmountCalls 가 파이썬 채점기와 동일하게 걸러낸다', () {
    for (final c in (golden['ghost'] as List).cast<Map<String, dynamic>>()) {
      final calls = [
        for (final x in c['calls'] as List) Map<String, dynamic>.from(x as Map),
      ];
      final out = FunctionGemmaLlm.dropGhostAmountCalls(
        calls,
        c['text'] as String,
      );
      expect(
        jsonDecode(jsonEncode(out)),
        c['kept'],
        reason: 'text="${c['text']}"',
      );
    }
  });

  test('fixDateTime 이 파이썬 채점기와 동일한 인자를 낸다', () {
    for (final c in (golden['fix'] as List).cast<Map<String, dynamic>>()) {
      final out = llm.fixDateTime(
        c['name'] as String,
        Map<String, dynamic>.from(c['args'] as Map),
        c['text'] as String,
        totalCalls: c['totalCalls'] as int,
      );
      expect(
        jsonDecode(jsonEncode(out)),
        c['out'],
        reason: 'text="${c['text']}" name=${c['name']} n=${c['totalCalls']}',
      );
    }
  });
}
