// 지저분한 입력 벤치마크(docs/experiments/noisy) — 오프라인 규칙 경로의 원문·정규화 전후 정확도.
//
// 앱의 오프라인 체인 중 규칙 파서 몫(RuleBasedOfflineLlm → postProcessOnDeviceCalls, test/support/compare_scorer.dart)을 그대로
// 지난다. 기기 모델(FunctionGemma)은 이 환경에서 돌지 않으므로 빠진다. 문장마다 세 갈래:
//   raw   — 사용자가 친 그대로
//   norm  — 제출 컨트롤러가 파서에 넘기는 문장(parseInputOf: 정규화 + 요일 줄임)
//   clean — 같은 뜻의 깔끔한 문장(상한)
// 측정용이라 NOISY_EVAL 이 없으면 건너뛴다.
//
//   NOISY_EVAL=1 flutter test test/tool/noisy_eval_test.dart
//   NOISY_EVAL=1 NOISY_VERBOSE=dev NOISY_OUT=/tmp/noisy_offline.json \
//     flutter test test/tool/noisy_eval_test.dart
//
// NOISY_VERBOSE=dev|test|all 이면 그 갈래의 문장별 결과(norm 기준 실패 사유)를 찍는다.
// NOISY_OUT 을 주면 compare_score.py 형식의 결과 JSON 을 쓴다(mode=offline_raw·offline_norm·
// offline_clean) — `python finetune/noisy_score.py <결과>` 로 파이썬 채점과 대조한다.
// NOISY_ONLINE 에 finetune/noisy_online_eval.py 의 결과(서버 출력)를 주면, 앱이 서버 응답에
// 덧입히는 harmonizeBackendCalls 를 보낸 문장 그대로 적용해 '앱이 저장하는 값'으로도 채점한다.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:daily_app/features/input/data/input_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/compare_scorer.dart';

final _env = Platform.environment;
final _on = (_env['NOISY_EVAL'] ?? '').isNotEmpty;
final _verbose = _env['NOISY_VERBOSE'] ?? '';
final _out = _env['NOISY_OUT'] ?? '';
final _online = _env['NOISY_ONLINE'] ?? '';

const _variants = ['raw', 'norm', 'clean'];

void main() {
  test('noisy 벤치마크 — 오프라인 규칙 경로 원문·정규화 전후', () async {
    final data =
        jsonDecode(
              File(
                '../docs/experiments/noisy/noisy_cases.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final p = (data['today'] as String).split('-').map(int.parse).toList();
    // 오전 10시 — '밤 12시'·'3분 뒤' 같은 문장이 날짜 경계에 걸리지 않게.
    final now = DateTime(p[0], p[1], p[2], 10);
    final today = DateTime(p[0], p[1], p[2]);
    final types = (data['types'] as Map).cast<String, String>();
    final cases = (data['cases'] as List).cast<Map<String, dynamic>>();

    // [split][type][variant] = (맞음, 전체)
    final tally = <String, Map<String, Map<String, List<int>>>>{};
    final results = <Map<String, dynamic>>[];
    final lines = <String>[];
    for (final c in cases) {
      final scores = <String, CaseScore>{};
      final texts = <String, String>{};
      for (final v in _variants) {
        final text = switch (v) {
          'raw' => c['text'] as String,
          'norm' => parseInputOf(c['text'] as String),
          _ => c['clean'] as String,
        };
        texts[v] = text;
        final calls = await offlineRulePath(text, now);
        final s = scoreCase(c, calls, today);
        scores[v] = s;
        results.add({
          'id': c['id'],
          'mode': 'offline_$v',
          'text': text,
          'calls': calls,
          'q': false,
          'route': calls.isEmpty ? 'none' : 'rules',
        });
        for (final split in [c['split'] as String, 'all']) {
          final cell = tally
              .putIfAbsent(split, () => {})
              .putIfAbsent(c['type'] as String, () => {})
              .putIfAbsent(v, () => [0, 0]);
          cell[0] += s.score;
          cell[1] += 1;
        }
      }
      if (_verbose == 'all' || _verbose == c['split']) {
        final mark = _variants.map((v) => scores[v]!.score == 1 ? 'o' : 'x');
        lines.add(
          '${'${c['id']}'.padLeft(3)} ${c['type']} ${mark.join()} '
          '${c['text']}'
          '${texts['norm'] != c['text'] ? '  → ${texts['norm']}' : ''}'
          '${scores['norm']!.why.isNotEmpty ? '  ← ${scores['norm']!.why}' : ''}',
        );
      }
    }

    final buf = StringBuffer()
      ..writeln('noisy 벤치마크 — 기준일 ${data['today']}, 오프라인 규칙 경로');
    for (final split in ['dev', 'test', 'all']) {
      buf
        ..writeln('\n[$split]')
        ..writeln('| 유형 | 문장 | 원문 | 정규화 | 깔끔한 문장(상한) |')
        ..writeln('|------|------|------|--------|-------------------|');
      final sum = {
        for (final v in _variants) v: [0, 0],
      };
      for (final t in types.keys) {
        final row = tally[split]?[t];
        if (row == null) continue;
        for (final v in _variants) {
          sum[v]![0] += row[v]![0];
          sum[v]![1] += row[v]![1];
        }
        buf.writeln(
          '| $t ${types[t]} | ${row['raw']![1]} | '
          '${_variants.map((v) => '${row[v]![0]}').join(' | ')} |',
        );
      }
      String pct(String v) =>
          '${sum[v]![0]} (${(100 * sum[v]![0] / sum[v]![1]).toStringAsFixed(1)}%)';
      buf.writeln(
        '| 합계 | ${sum['raw']![1]} | '
        '${_variants.map(pct).join(' | ')} |',
      );
    }
    if (_online.isNotEmpty) {
      final byId = {for (final c in cases) c['id']: c};
      final rows =
          ((jsonDecode(File(_online).readAsStringSync()) as Map)['results']
                  as List)
              .cast<Map<String, dynamic>>();
      // [mode][type] = (맞음, 전체)
      final on = <String, Map<String, List<int>>>{};
      for (final r in rows) {
        final c = byId[r['id']];
        if (c == null) continue;
        final calls = r['error'] != null
            ? <Map<String, dynamic>>[]
            : harmonizeBackendCalls(
                [
                  for (final x in r['calls'] as List)
                    Map<String, dynamic>.from(x as Map),
                ],
                r['text'] as String,
                now: now,
              );
        final cell = on
            .putIfAbsent('${r['mode']}', () => {})
            .putIfAbsent(c['type'] as String, () => [0, 0]);
        cell[0] += scoreCase(c, calls, today).score;
        cell[1] += 1;
      }
      buf
        ..writeln('\n[온라인 — 서버 출력에 앱 보정(harmonizeBackendCalls)을 덧입힌 값]')
        ..writeln('| 유형 | ${on.keys.join(' | ')} |')
        ..writeln('|------|${on.keys.map((_) => '---').join('|')}|');
      for (final t in types.keys) {
        buf.writeln(
          '| $t ${types[t]} | '
          '${on.values.map((m) => m[t] == null ? '' : '${m[t]![0]}/${m[t]![1]}').join(' | ')} |',
        );
      }
    }

    // 비교 50문장(깨끗한 문장) — 정규화가 망치지 않는지. 기준일은 compare_50.md 예시(화).
    final c50 =
        ((jsonDecode(
                      File(
                        '../docs/experiments/compare_50.json',
                      ).readAsStringSync(),
                    )
                    as Map)['cases']
                as List)
            .cast<Map<String, dynamic>>()
            .where((c) => c['online_only'] != true);
    final c50now = DateTime(2026, 10, 13, 10);
    final c50day = DateTime(2026, 10, 13);
    final c50tally = <String, List<int>>{};
    var changed = 0;
    for (final c in c50) {
      final text = c['text'] as String;
      final norm = parseInputOf(text);
      if (norm != text) changed++;
      final a = scoreCase(c, await offlineRulePath(text, c50now), c50day);
      final b = scoreCase(c, await offlineRulePath(norm, c50now), c50day);
      final cell = c50tally.putIfAbsent(c['type'] as String, () => [0, 0, 0]);
      cell[0] += a.score;
      cell[1] += b.score;
      cell[2] += 1;
    }
    buf
      ..writeln('\n[compare_50 오프라인 규칙 경로, 기준일 2026-10-13] 정규화로 바뀐 문장 $changed')
      ..writeln('| 유형 | 문장 | 원문 | 정규화 |')
      ..writeln('|------|------|------|--------|');
    for (final e in c50tally.entries) {
      buf.writeln(
        '| ${e.key} | ${e.value[2]} | ${e.value[0]} | ${e.value[1]} |',
      );
    }
    final tot = c50tally.values.fold([
      0,
      0,
      0,
    ], (s, v) => [s[0] + v[0], s[1] + v[1], s[2] + v[2]]);
    buf.writeln('| 합계 | ${tot[2]} | ${tot[0]} | ${tot[1]} |');
    // ignore: avoid_print
    print(buf);
    // ignore: avoid_print
    if (lines.isNotEmpty) print('문장별 (raw·norm·clean)\n${lines.join('\n')}');
    if (_out.isNotEmpty) {
      File(_out).writeAsStringSync(
        const JsonEncoder.withIndent(
          ' ',
        ).convert({'today': data['today'], 'results': results}),
      );
      // ignore: avoid_print
      print('wrote $_out');
    }
  }, skip: _on ? false : 'NOISY_EVAL=1 로 돌릴 때만');
}
