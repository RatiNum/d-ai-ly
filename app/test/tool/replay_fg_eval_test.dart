// FG_EVAL 기기 로그에 앱의 묶기 정책(FunctionGemmaLlm.assemble)을 다시 적용한다 — 모델을
// 다시 돌리지 않고 정책·후처리 변경의 결과와 지연을 본다(범위 E). 로그가 없으면 건너뛴다.
//
//   flutter test test/tool/replay_fg_eval_test.dart \
//     --dart-define=FG_LOG=$PWD/../docs/experiments/ondevice/fg_eval_android_<날짜>.log
//
// 같은 폴더에 <로그>.current.log(지금 정책)와 <로그>.reask.log(후보: 조각마다 다시 묻기)를
// 쓴다. 로그와 다른 문장이 몇 개 남는 것은 정상이다 — 같은 입력에도 기기 모델 출력이 실행마다
// 조금 달라서, 앱 parse 의 조각 질의와 진단용 조각 질의(segments)가 다른 답을 낼 수 있다. 각각 finetune/score_device_eval.py 로 채점한다. reask 의 ms 는 기기에서 잰
// 조각별 지연을 더한 추정값이다. 조각별 출력(segments)이 없는 옛 로그는 원래 값을 쓴다.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/korean_datetime.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:flutter_test/flutter_test.dart';

const _log = String.fromEnvironment('FG_LOG');

/// 비교용 정규형 — 인자 키 순서(모델 출력과 규칙 파서의 순서가 다르다)와 정수·실수
/// 표기(12000 · 12000.0)를 맞춘다. 10-05 맥 재측정에서 이 둘만 다른 두 문장이 불일치로
/// 잡혔다.
String _canon(List<Map<String, dynamic>> calls) => jsonEncode([
  for (final c in calls)
    {
      'name': c['name'],
      'arguments': {
        for (final k
            in ((c['arguments'] as Map).keys.cast<String>().toList()..sort()))
          k: switch ((c['arguments'] as Map)[k]) {
            final num n => n.toDouble(),
            final v => v,
          },
      },
    },
]);

List<Map<String, dynamic>> _calls(dynamic v) => [
  for (final c in v as List) Map<String, dynamic>.from(c as Map),
];

void main() {
  test('FG_EVAL 로그 정책 리플레이', () async {
    final now = DateTime(2026, 8, 10); // 훅의 평가 기준일
    FunctionGemmaLlm.debugNow = now;
    final re = RegExp(r'FG_EVAL#(\d+)\s+(\{.*\})\s*$');
    final out = {'current': StringBuffer(), 'reask': StringBuffer()};
    var same = 0, compared = 0, missing = 0, changed = 0;
    for (final line in File(_log).readAsLinesSync()) {
      final m = re.firstMatch(line);
      if (m == null) continue;
      final d = jsonDecode(m.group(2)!) as Map<String, dynamic>;
      final text = d['input'] as String;
      final whole = _calls(d['whole']);
      final segs = intentSegments(text);
      final logged = (d['segments'] as List?) ?? const [];
      final segCalls = logged.length == segs.length && segs.length > 1
          ? [for (final s in logged) _calls((s as Map)['calls'])]
          : null;
      final segMs = [
        for (final s in logged) ((s as Map)['ms'] as num?)?.toInt() ?? 0,
      ].fold<int>(0, (a, b) => a + b);
      final asksNow = segs.length > 1 && whole.length < segs.length;
      if (asksNow && segCalls == null) missing++;
      for (final policy in ['current', 'reask']) {
        final reask = policy == 'reask';
        var calls = asksNow && segCalls == null
            ? _calls(d['calls'])
            : FunctionGemmaLlm.assemble(
                text,
                whole,
                asksNow || reask ? segCalls : null,
                now: now,
                reaskAll: reask,
              );
        final chain = calls.isNotEmpty
            ? calls
            : await RuleBasedOfflineLlm(now: now).parse(text);
        var ms = (d['ms'] as num?)?.toInt();
        // 후보 정책은 통째 호출 수 = 조각 수일 때도 조각을 묻는다 → 그 지연을 더한다.
        if (reask && ms != null && segCalls != null && !asksNow) ms += segMs;
        if (!reask && !(asksNow && segCalls == null)) {
          compared++;
          if (_canon(calls) == _canon(_calls(d['calls']))) same++;
        } else if (_canon(calls) != _canon(_calls(d['calls']))) {
          changed++;
        }
        out[policy]!.writeln(
          'FG_EVAL#${m.group(1)} ${jsonEncode({...d, 'calls': calls, 'chain': chain, 'ms': ms})}',
        );
      }
    }
    for (final e in out.entries) {
      File('$_log.${e.key}.log').writeAsStringSync(e.value.toString());
    }
    // ignore: avoid_print
    print(
      'REPLAY 다시 계산한 $compared문장 중 로그와 같은 값 $same · 조각 출력 없어 원래 값 $missing'
      ' · 후보 정책에서 달라진 문장 $changed',
    );
  }, skip: _log.isEmpty ? 'FG_LOG 로 로그 경로를 넘길 때만' : false);
}
