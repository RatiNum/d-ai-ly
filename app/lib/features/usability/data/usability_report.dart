import 'package:flutter/foundation.dart';

import 'usability_models.dart';

/// CSV 열 — 발표 분석표(docs/exhibit/USABILITY_PROTOCOL.md 의 기록지 열)와 같은 순서.
const usabilityCsvColumns = [
  'participant',
  'task_id',
  'task',
  'expected_kind',
  'method',
  'taps',
  'seconds',
  'corrected',
  'success',
  'end',
  'wrong_saves',
  'started_at',
  'ended_at',
];

/// 시도 기록을 CSV 로 만든다(쉼표 구분, 줄 끝 \n, 따옴표 이스케이프).
///
/// [bom] 이면 앞에 UTF-8 BOM 을 붙인다 — 엑셀이 BOM 없는 UTF-8 CSV 의 한글을 깨뜨린다.
/// 클립보드 복사에는 붙이지 않는다(스프레드시트에 붙여 넣으면 첫 칸에 보이지 않는 글자가 남는다).
String usabilityCsv(List<UsabilityAttempt> attempts, {bool bom = false}) {
  final out = StringBuffer();
  if (bom) out.write('﻿');
  out.writeln(usabilityCsvColumns.join(','));
  for (final a in attempts) {
    final task = usabilityTaskById(a.taskId);
    out.writeln(
      [
        a.participant,
        a.taskId,
        task?.ko ?? '',
        task?.kind ?? '',
        a.method.name,
        '${a.taps}',
        a.seconds.toStringAsFixed(1),
        a.corrected ? '1' : '0',
        a.success ? '1' : '0',
        a.end.name,
        '${a.wrongSaves}',
        _stamp(a.startedAt),
        _stamp(a.endedAt),
      ].map(_cell).join(','),
    );
  }
  return out.toString();
}

/// 초 단위까지의 기기 현지 시각('2026-11-26T14:03:09').
String _stamp(DateTime t) => t.toIso8601String().split('.').first;

String _cell(String v) {
  if (!v.contains(RegExp(r'[",\n\r]'))) return v;
  return '"${v.replaceAll('"', '""')}"';
}

/// 입력 방식 하나의 요약 — 성공한 시도만 센다(끝내기·건너뛰기는 비교 대상이 아니다).
@immutable
class MethodStats {
  const MethodStats({
    required this.method,
    required this.count,
    required this.meanTaps,
    required this.medianTaps,
    required this.meanSeconds,
    required this.medianSeconds,
  });

  final UsabilityMethod method;
  final int count;
  final double meanTaps;
  final double medianTaps;
  final double meanSeconds;
  final double medianSeconds;
}

/// 입력 방식별 평균·중앙값. 성공한 시도가 있는 방식만 [UsabilityMethod] 순서대로 낸다.
List<MethodStats> statsByMethod(List<UsabilityAttempt> attempts) {
  final groups = <UsabilityMethod, List<UsabilityAttempt>>{};
  for (final a in attempts) {
    if (!a.success) continue;
    (groups[a.method] ??= []).add(a);
  }
  return [
    for (final m in UsabilityMethod.values)
      if (groups[m] case final list?)
        MethodStats(
          method: m,
          count: list.length,
          meanTaps: _mean([for (final a in list) a.taps.toDouble()]),
          medianTaps: _median([for (final a in list) a.taps.toDouble()]),
          meanSeconds: _mean([for (final a in list) a.seconds]),
          medianSeconds: _median([for (final a in list) a.seconds]),
        ),
  ];
}

double _mean(List<double> xs) =>
    xs.isEmpty ? 0 : xs.reduce((a, b) => a + b) / xs.length;

double _median(List<double> xs) {
  if (xs.isEmpty) return 0;
  final s = [...xs]..sort();
  final mid = s.length ~/ 2;
  return s.length.isOdd ? s[mid] : (s[mid - 1] + s[mid]) / 2;
}

/// 참가자별로 묶는다 — 참가자는 처음 나온 순서, 시도는 시작 시각 순서.
Map<String, List<UsabilityAttempt>> attemptsByParticipant(
  List<UsabilityAttempt> attempts,
) {
  final out = <String, List<UsabilityAttempt>>{};
  for (final a in attempts) {
    (out[a.participant] ??= []).add(a);
  }
  for (final list in out.values) {
    list.sort((a, b) => a.startedAt.compareTo(b.startedAt));
  }
  return out;
}

/// 숫자 표시 — 정수면 소수점 없이, 아니면 한 자리.
String formatStat(double v) =>
    v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
