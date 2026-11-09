// 입력 정규화의 회귀 기준 — 매번 도는 테스트(측정 표는 test/tool/noisy_eval_test.dart).
//
//   · 비교 50문장(compare_50.json): 오프라인 규칙 경로에서 원문으로 맞던 문장은 정규화한
//     문장으로도 맞는다(정규화가 깨끗한 문장을 망치지 않는다).
//   · 지저분한 입력 벤치마크(noisy_cases.json): 원문으로 맞던 문장은 정규화 뒤에도 맞고,
//     정규화 뒤 정확도가 95% 아래로 내려가지 않는다.
//   · 두 번 정규화해도 같다.
//   · docs/experiments/noisy/noisy_normalized.json(온라인 측정 스크립트가 서버에 보내는
//     정규화 문장)이 지금 정규화기 출력과 같다. 정규화 규칙을 바꾸면 다시 쓴다:
//       NOISY_WRITE=1 flutter test test/noisy_benchmark_test.dart
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/features/input/data/input_normalizer.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/compare_scorer.dart';

const _dir = '../docs/experiments';

List<Map<String, dynamic>> _cases(String path) =>
    ((jsonDecode(File(path).readAsStringSync()) as Map)['cases'] as List)
        .cast<Map<String, dynamic>>();

/// 원문·정규화 문장 각각의 채점 — 원문으로 맞고 정규화로 틀린 문장 목록과 합계.
Future<({List<String> regressed, int raw, int norm, int n})> _compare(
  List<Map<String, dynamic>> cases,
  DateTime now,
) async {
  final today = DateTime(now.year, now.month, now.day);
  final regressed = <String>[];
  var raw = 0, norm = 0;
  for (final c in cases) {
    final text = c['text'] as String;
    final a = scoreCase(c, await offlineRulePath(text, now), today);
    final b = scoreCase(
      c,
      await offlineRulePath(parseInputOf(text), now),
      today,
    );
    raw += a.score;
    norm += b.score;
    if (a.score == 1 && b.score == 0) {
      regressed.add('${c['id']} $text → ${parseInputOf(text)} (${b.why})');
    }
  }
  return (regressed: regressed, raw: raw, norm: norm, n: cases.length);
}

void main() {
  final compare50 = _cases(
    '$_dir/compare_50.json',
  ).where((c) => c['online_only'] != true).toList();
  final noisyRaw =
      jsonDecode(File('$_dir/noisy/noisy_cases.json').readAsStringSync())
          as Map<String, dynamic>;
  final noisy = (noisyRaw['cases'] as List).cast<Map<String, dynamic>>();

  test('비교 50문장 — 정규화가 오프라인 규칙 경로 결과를 망치지 않는다', () async {
    // compare_50.md 의 예시 기준일(화요일).
    final r = await _compare(compare50, DateTime(2026, 10, 13, 10));
    expect(r.regressed, isEmpty);
    expect(r.norm, greaterThanOrEqualTo(r.raw));
  });

  test('지저분한 입력 벤치마크 — 회귀 없음, 정규화 뒤 95% 이상', () async {
    final p = (noisyRaw['today'] as String).split('-').map(int.parse).toList();
    final r = await _compare(noisy, DateTime(p[0], p[1], p[2], 10));
    expect(r.regressed, isEmpty);
    expect(r.norm, greaterThan(r.raw));
    expect(r.norm / r.n, greaterThanOrEqualTo(0.95));
  });

  test('두 번 정규화해도 같다', () {
    for (final c in [...compare50, ...noisy]) {
      final once = normalizeKoreanInput(c['text'] as String);
      expect(normalizeKoreanInput(once), once, reason: c['text'] as String);
    }
  });

  test('noisy_normalized.json 이 지금 정규화기 출력과 같다', () {
    final rows = [
      for (final c in noisy)
        {
          'id': c['id'],
          'text': c['text'],
          'normalized': parseInputOf(c['text'] as String),
          'rules': normalizeKoreanInputDetailed(
            c['text'] as String,
          ).rules.map((r) => r.name).toList(),
        },
    ];
    final file = File('$_dir/noisy/noisy_normalized.json');
    final body = StringBuffer()
      ..writeln('{')
      ..writeln(
        '  "_note": "app/lib/features/input/data/input_normalizer.dart 의 parseInputOf 출력. '
        'finetune/noisy_online_eval.py 가 정규화 문장으로 읽는다. 손으로 고치지 말고 '
        'NOISY_WRITE=1 flutter test test/noisy_benchmark_test.dart 로 다시 쓴다.",',
      )
      ..writeln('  "rows": [');
    for (var i = 0; i < rows.length; i++) {
      body.writeln(
        '    ${jsonEncode(rows[i])}${i == rows.length - 1 ? '' : ','}',
      );
    }
    body
      ..writeln('  ]')
      ..writeln('}');
    if ((Platform.environment['NOISY_WRITE'] ?? '').isNotEmpty) {
      file.writeAsStringSync(body.toString());
    }
    expect(
      file.existsSync() ? file.readAsStringSync() : '',
      body.toString(),
      reason: '정규화 규칙이 바뀌었다 — NOISY_WRITE=1 로 다시 쓴다',
    );
  });
}
