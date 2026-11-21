// 문장 묶음 측정 도구 — compare_50.json·redteam_cases.json 처럼 같은 형식(expect·none·날짜 규칙)의
// 묶음을 앱이 실제로 저장하는 값으로 채점한다. 측정용이라 CASES_EVAL 이 없으면 건너뛴다.
//
//   (app/ 에서)
//   CASES_EVAL=../docs/experiments/redteam/redteam_cases.json flutter test test/tool/cases_eval_test.dart
//
// 환경변수
//   CASES_EVAL     묶음 JSON(필수). today 가 없으면 CASES_TODAY(YYYY-MM-DD)를 쓴다.
//   CASES_TODAY    기준일(묶음의 today 보다 우선).
//   CASES_VERBOSE  1 이면 문장별 결과와 실패 사유를 찍는다.
//   CASES_NORM_OUT 주면 문장별 정규화 결과({"id": 정규화 문장})를 쓴다 — 서버 측정 스크립트
//                  (finetune/cases_online_eval.py)가 앱처럼 정규화한 문장을 보내는 데 쓴다.
//   CASES_ONLINE   finetune/cases_online_eval.py 의 결과. 서버 출력에 앱의 보정
//                  (harmonizeBackendCalls)을 덧입혀 채점하고, 여러 번 돌렸으면(run) 회차별 점수와
//                  회차 사이에 결과가 갈린 문장, 되묻기 비율을 함께 낸다.
//   CASES_RAW      1 이면 온라인 결과를 앱 보정 없이 채점한다(대조군).
//   CASES_OUT      오프라인·온라인 채점 요약을 JSON 으로 쓴다.
//
// 오프라인 갈래는 앱의 오프라인 체인 중 규칙 몫(고치기·지우기 규칙 → 규칙 파서 → 후처리)이다.
// 기기 모델(FunctionGemma)은 이 환경에서 돌지 않으므로 빠진다 — '규칙만' 점수다.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/record_edit_rules.dart';
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:daily_app/features/input/data/input_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/compare_scorer.dart';

final _env = Platform.environment;
final _path = _env['CASES_EVAL'] ?? '';

/// 1 이면 서버 출력을 앱 보정 없이 그대로 채점한다(앱 보정이 더한 몫을 보는 대조군).
final _rawOnly = (_env['CASES_RAW'] ?? '').isNotEmpty;

void main() {
  test('문장 묶음 측정 — 규칙만(오프라인)과 서버+앱 보정(온라인)', () async {
    final data =
        jsonDecode(File(_path).readAsStringSync()) as Map<String, dynamic>;
    final todayText = _env['CASES_TODAY'] ?? data['today'] as String?;
    if (todayText == null) fail('기준일이 없다 — 묶음에 today 를 두거나 CASES_TODAY 를 준다');
    final p = todayText.split('-').map(int.parse).toList();
    // 오전 10시 — 서버 측정 스크립트와 같은 now.
    final now = DateTime(p[0], p[1], p[2], 10);
    final today = DateTime(p[0], p[1], p[2]);
    final types = ((data['types'] as Map?) ?? const {}).cast<String, String>();
    final cases = (data['cases'] as List).cast<Map<String, dynamic>>();
    final verbose = (_env['CASES_VERBOSE'] ?? '').isNotEmpty;

    final buf = StringBuffer()
      ..writeln('${_path.split('/').last} — 기준일 $todayText, ${cases.length}문장');

    // ── 오프라인(규칙만) ──
    final offline = <String, List<int>>{};
    final normalized = <String, String>{};
    final offlineFails = <String>[];
    for (final c in cases) {
      if (c['online_only'] == true) continue;
      final norm = parseInputOf(c['text'] as String);
      normalized['${c['id']}'] = norm;
      var calls = editCallsFromText(norm);
      if (calls.isEmpty) calls = await offlineRulePath(norm, now);
      final s = scoreCase(c, calls, today);
      final cell = offline.putIfAbsent('${c['type']}', () => [0, 0]);
      cell[0] += s.score;
      cell[1] += 1;
      if (s.score == 0) {
        offlineFails.add(
          '${'${c['id']}'.padLeft(3)} ${c['type']} ${c['text']}'
          '${norm != c['text'] ? '  → $norm' : ''}  ← ${s.why}',
        );
      }
    }
    buf.writeln('\n[규칙만 — 기기 규칙 경로, 모델 없음]');
    _table(buf, types, {'rules': offline});
    if (verbose && offlineFails.isNotEmpty) {
      buf.writeln('\n실패(규칙만):');
      offlineFails.forEach(buf.writeln);
    }

    final summary = <String, Object?>{
      'cases': _path.split('/').last,
      'today': todayText,
      'rules': _sum(offline),
    };

    // ── 이상적인 서버 응답 + 앱 보정 ──
    // 기대값 그대로의 호출(모델이 완벽히 답했다고 치고)에 앱의 보정을 덧입힌다. 여기서 틀리면
    // 모델이 아니라 앱 보정이 맞는 답을 망친 것이다 — 전시 전에 고칠 대상.
    final ideal = <String, List<int>>{};
    final idealFails = <String>[];
    for (final c in cases) {
      final calls = harmonizeBackendCalls(
        idealCalls(c, today),
        normalized['${c['id']}'] ?? parseInputOf(c['text'] as String),
        now: now,
      );
      final s = scoreCase(c, calls, today);
      final cell = ideal.putIfAbsent('${c['type']}', () => [0, 0]);
      cell[0] += s.score;
      cell[1] += 1;
      if (s.score == 0) {
        idealFails.add('${'${c['id']}'.padLeft(3)} ${c['text']}  ← ${s.why}');
      }
    }
    buf.writeln('\n[이상적인 서버 응답 + 앱 보정 — 보정이 맞는 답을 망치지 않는가]');
    _table(buf, types, {'ideal': ideal});
    if (idealFails.isNotEmpty) {
      buf.writeln('\n보정이 망친 문장:');
      idealFails.forEach(buf.writeln);
    }
    summary['ideal'] = _sum(ideal);

    // ── 온라인(서버 출력 + 앱 보정) ──
    final onlinePath = _env['CASES_ONLINE'] ?? '';
    if (onlinePath.isNotEmpty) {
      final byId = {for (final c in cases) '${c['id']}': c};
      final rows =
          ((jsonDecode(File(onlinePath).readAsStringSync()) as Map)['results']
                  as List)
              .cast<Map<String, dynamic>>();
      // [run][type] = (맞음, 전체)
      final runs = <String, Map<String, List<int>>>{};
      final perCase = <String, Map<String, int>>{};
      final why = <String, String>{};
      var asked = 0, total = 0, errors = 0;
      for (final r in rows) {
        final c = byId['${r['id']}'];
        if (c == null) continue;
        final run = 'run ${r['run'] ?? 1}';
        total++;
        if (r['q'] == true) asked++;
        if (r['error'] != null) errors++;
        final raw = [
          for (final x in (r['calls'] as List? ?? const []))
            Map<String, dynamic>.from(x as Map),
        ];
        final calls = r['error'] != null
            ? <Map<String, dynamic>>[]
            : _rawOnly
            ? raw
            : harmonizeBackendCalls(raw, r['text'] as String, now: now);
        final s = scoreCase(c, calls, today);
        final cell = runs
            .putIfAbsent(run, () => {})
            .putIfAbsent('${c['type']}', () => [0, 0]);
        cell[0] += s.score;
        cell[1] += 1;
        perCase.putIfAbsent('${c['id']}', () => {})[run] = s.score;
        if (s.score == 0) {
          why['${c['id']}'] = r['error'] != null
              ? 'error ${r['error']}'
              : s.why;
        }
      }
      buf.writeln(
        _rawOnly
            ? '\n[서버 출력 그대로 — 앱 보정 없음(대조군)]'
            : '\n[서버 + 앱 보정 — 앱이 실제로 저장하는 값]',
      );
      _table(buf, types, runs);
      final split = [
        for (final e in perCase.entries)
          if (e.value.values.toSet().length > 1) e.key,
      ];
      buf
        ..writeln(
          '\n되묻기 ${total == 0 ? 0 : (100 * asked / total).toStringAsFixed(1)}% '
          '($asked/$total), 오류 $errors건',
        )
        ..writeln(
          runs.length > 1
              ? '회차 사이에 결과가 갈린 문장 ${split.length}개${split.isEmpty ? '' : ': ${split.join(', ')}'}'
              : '',
        );
      if (verbose) {
        buf.writeln('\n실패(서버 + 앱 보정):');
        for (final id in why.keys) {
          buf.writeln('${id.padLeft(3)} ${byId[id]!['text']}  ← ${why[id]}');
        }
      }
      summary['online'] = {for (final e in runs.entries) e.key: _sum(e.value)};
      summary['clarify_rate'] = total == 0 ? 0 : asked / total;
      summary['split_between_runs'] = split;
    }

    // ignore: avoid_print
    print(buf);
    final normOut = _env['CASES_NORM_OUT'] ?? '';
    if (normOut.isNotEmpty) {
      File(normOut).writeAsStringSync(
        const JsonEncoder.withIndent(' ').convert(normalized),
      );
    }
    final out = _env['CASES_OUT'] ?? '';
    if (out.isNotEmpty) {
      File(
        out,
      ).writeAsStringSync(const JsonEncoder.withIndent(' ').convert(summary));
    }
  }, skip: _path.isEmpty ? 'CASES_EVAL 이 없으면 건너뛴다(측정 도구)' : false);
}

void _table(
  StringBuffer buf,
  Map<String, String> types,
  Map<String, Map<String, List<int>>> cols,
) {
  final keys = {...types.keys, for (final m in cols.values) ...m.keys}.toList();
  buf
    ..writeln('| 유형 | ${cols.keys.join(' | ')} |')
    ..writeln('|------|${cols.keys.map((_) => '---').join('|')}|');
  for (final t in keys) {
    if (cols.values.every((m) => m[t] == null)) continue;
    buf.writeln(
      '| $t ${types[t] ?? ''} | '
      '${cols.values.map((m) => m[t] == null ? '' : '${m[t]![0]}/${m[t]![1]}').join(' | ')} |',
    );
  }
  buf.writeln(
    '| 합계 | ${cols.values.map((m) {
      final s = _sum(m);
      return '${s[0]}/${s[1]}';
    }).join(' | ')} |',
  );
}

List<int> _sum(Map<String, List<int>> m) => [
  m.values.fold(0, (a, b) => a + b[0]),
  m.values.fold(0, (a, b) => a + b[1]),
];

/// 기대값을 그대로 옮긴 호출 — 모델이 완벽히 답한 경우.
List<Map<String, dynamic>> idealCalls(Map<String, dynamic> c, DateTime today) {
  if (c['none'] == true) return const [];
  String? date(Object? rule) {
    final set = resolveDateRule(rule as String?, today);
    if (set == null || set.isEmpty) return null;
    return (set.toList()..sort()).first;
  }

  return [
    for (final e in (c['expect'] as List).cast<Map<String, dynamic>>())
      switch ((e['kind'] as String).split('|').first) {
        'calendar' => {
          'name': 'add_calendar',
          'arguments': {
            'title': ((e['title'] as List?) ?? const []).firstOrNull ?? '일정',
            'date': ?date(e['date']),
            if (((e['time'] as List?) ?? const []).isNotEmpty)
              'time': (e['time'] as List).first,
          },
        },
        'alarm' => {
          'name': 'set_alarm',
          'arguments': {
            'label': ((e['title'] as List?) ?? const []).firstOrNull ?? '알람',
            if (((e['time'] as List?) ?? const []).isNotEmpty)
              'time': (e['time'] as List).first,
          },
        },
        'expense' => {
          'name': 'add_expense',
          'arguments': {'amount': e['amount'], 'date': ?date(e['date'])},
        },
        'income' => {
          'name': 'add_income',
          'arguments': {'amount': e['amount']},
        },
        'task' => {
          'name': 'add_task',
          'arguments': {'title': (e['title'] as List?)?.firstOrNull ?? '할 일'},
        },
        'goal' => {
          'name': 'create_goal',
          'arguments': {'title': (e['title'] as List?)?.firstOrNull ?? '목표'},
        },
        final k => {'name': k, 'arguments': <String, dynamic>{}},
      },
  ];
}
