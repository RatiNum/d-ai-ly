// finetune/compare_score.py 의 채점 규칙(score_case)을 옮긴 것 — compare_50.json 과
// docs/experiments/noisy/noisy_cases.json 처럼 같은 형식(expect·none·date 규칙)의 문장 묶음을
// 앱 테스트 안에서 채점한다. 파이썬 쪽을 바꾸면 이쪽도 바꾼다(noisy_eval 도구가 결과 JSON 을
// 남기므로 `python finetune/noisy_score.py <결과>` 로 두 채점이 같은지 대조할 수 있다).
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/core/utils/date_keys.dart' as keys;
import 'package:daily_app/features/input/data/input_submission_controller.dart';

/// 오프라인 규칙 경로 한 번 — 제출 컨트롤러의 오프라인 체인에서 기기 모델만 뺀 것
/// (규칙 파서 → 앱과 같은 후처리). 정규화는 부르는 쪽이 한다.
Future<List<Map<String, dynamic>>> offlineRulePath(
  String text,
  DateTime now,
) async {
  final funcs = await RuleBasedOfflineLlm(now: now).parse(text);
  return postProcessOnDeviceCalls(funcs, text, now: now);
}

const _kindOf = {
  'add_calendar': 'calendar',
  'set_alarm': 'alarm',
  'add_expense': 'expense',
  'add_income': 'income',
  'create_goal': 'goal',
  'request_clarification': 'q',
  // 사전 점검 묶음(docs/experiments/redteam)용 — compare_50·noisy 의 기대값에는 나오지 않는다.
  'add_task': 'task',
  'complete_task': 'task_done',
  'edit_record': 'edit',
  'delete_record': 'delete',
};

/// 채점 결과 한 건. [score] 는 0 또는 1.
typedef CaseScore = ({int score, bool h, bool confirmed, String why});

/// date 규칙 → 허용 날짜 집합. null 이면 날짜 무관.
Set<String>? resolveDateRule(String? rule, DateTime today) {
  if (rule == null || rule == 'none') return null;
  String d(DateTime x) => keys.ymd(x);
  DateTime plus(int n) => DateTime(today.year, today.month, today.day + n);
  switch (rule) {
    case 'today':
      return {d(today)};
    case 'tomorrow':
      return {d(plus(1))};
    case 'day_after':
      return {d(plus(2))};
    case 'month_end':
      return {d(DateTime(today.year, today.month + 1, 0))};
    case 'weekend':
      final monday = plus(-(today.weekday - 1));
      var sat = DateTime(monday.year, monday.month, monday.day + 5);
      var sun = DateTime(monday.year, monday.month, monday.day + 6);
      if (sun.isBefore(DateTime(today.year, today.month, today.day))) {
        sat = DateTime(sat.year, sat.month, sat.day + 7);
        sun = DateTime(sun.year, sun.month, sun.day + 7);
      }
      return {d(sat), d(sun)};
  }
  final parts = rule.split(':');
  switch (parts.first) {
    case 'plus':
      return {d(plus(int.parse(parts[1])))};
    case 'weekday':
      final w = int.parse(parts[1]);
      final k = int.parse(parts[2]);
      return {d(plus(-(today.weekday - 1) + k * 7 + w - 1))};
    case 'bare':
      final w = int.parse(parts[1]);
      return {d(plus((w - today.weekday) % 7))};
    case 'abs':
      final md = parts[1].split('-').map(int.parse).toList();
      var x = DateTime(today.year, md[0], md[1]);
      if (x.isBefore(DateTime(today.year, today.month, today.day))) {
        x = DateTime(today.year + 1, md[0], md[1]);
      }
      return {d(x)};
    case 'next_month':
      return {d(DateTime(today.year, today.month + 1, int.parse(parts[1])))};
  }
  throw ArgumentError('unknown date rule $rule');
}

String _norm(Object? s) =>
    (s ?? '').toString().replaceAll(RegExp(r'\s+'), '').toLowerCase();

bool _titleOk(Map e, Map args) {
  final ks = (e['title'] as List?) ?? const [];
  if (ks.isEmpty) return true;
  final got = _norm(args['title'] ?? args['label'] ?? '');
  return ks.any((k) => got.contains(_norm(k)));
}

(bool, bool) _timeOk(Map e, Map args) {
  final want = (e['time'] as List?) ?? const [];
  final alt = (e['time_with_confirm'] as List?) ?? const [];
  final got = args['time'];
  if (got == null) return (want.isEmpty || e['time_optional'] == true, false);
  if (want.contains(got)) return (true, false);
  final inferred = num.tryParse('${args['ampm_inferred'] ?? 0}') == 1;
  if (alt.contains(got) && inferred) return (true, true);
  return (false, false);
}

(bool, bool, String) _match(Map e, Map call, DateTime today) {
  final kinds = (e['kind'] as String).split('|');
  final kind = _kindOf[call['name']] ?? '${call['name']}';
  if (!kinds.contains(kind)) return (false, false, 'kind $kind');
  final args = (call['arguments'] as Map?) ?? const {};
  final todayKey = keys.ymd(today);
  if (kind == 'expense' || kind == 'income') {
    final amt = num.tryParse('${args['amount']}');
    if (amt == null) return (false, false, 'amount');
    if (e['amount'] != null && (amt - (e['amount'] as num)).abs() > 0.5) {
      return (false, false, 'amount $amt');
    }
    if (e['date'] != null) {
      final allowed = resolveDateRule(e['date'] as String, today);
      final got = args['date'] ?? todayKey;
      if (allowed != null && !allowed.contains(got)) {
        return (false, false, 'date $got');
      }
    }
    return (true, false, '');
  }
  if (kind == 'goal' || kind == 'task') {
    final ok = _titleOk(e, args);
    return (ok, false, ok ? '' : 'title');
  }
  if (!_titleOk(e, args)) {
    return (false, false, 'title ${args['title'] ?? args['label']}');
  }
  final allowed = resolveDateRule(e['date'] as String?, today);
  if (allowed != null && kind == 'calendar') {
    // 앱 디스패처는 날짜가 없으면 오늘로 넣는다.
    final got = args['date'] ?? todayKey;
    if (!allowed.contains(got)) return (false, false, 'date $got');
  }
  final (ok, confirmed) = _timeOk(e, args);
  if (!ok) return (false, false, 'time ${args['time']}');
  return (true, confirmed, '');
}

/// 문장 하나의 결과([calls])를 채점한다 — compare_score.py score_case 와 같은 규칙.
/// 오프라인 경로만 채점하므로 되묻기(q)·미처리·오류 갈래는 없다.
CaseScore scoreCase(
  Map<String, dynamic> c,
  List<Map<String, dynamic>> allCalls,
  DateTime today,
) {
  // none 문장의 allow: 새 기록을 만들면 안 되지만 고치기·지우기는 맞는 답이다('치과 취소됐어').
  final allow = ((c['allow'] as List?) ?? const []).cast<String>();
  final calls = allCalls
      .where((x) => x['name'] != 'request_clarification')
      .where((x) => !allow.contains(_kindOf[x['name']]))
      .toList();
  if (c['none'] == true) {
    if (calls.isNotEmpty) {
      return (
        score: 0,
        h: true,
        confirmed: false,
        why: 'created ${calls.map((x) => x['name']).toList()}',
      );
    }
    return (score: 1, h: false, confirmed: false, why: '');
  }
  final expects = [
    for (final e in c['expect'] as List) Map<String, dynamic>.from(e as Map),
  ];
  if (calls.isEmpty) {
    return (score: 0, h: false, confirmed: false, why: 'no call');
  }
  final used = <int>{};
  final unmatched = <Map<String, dynamic>>[];
  var confirmedAny = false;
  for (final e in expects) {
    int? hit;
    for (var i = 0; i < calls.length; i++) {
      if (used.contains(i)) continue;
      final (ok, confirmed, _) = _match(e, calls[i], today);
      if (ok) {
        hit = i;
        confirmedAny = confirmedAny || confirmed;
        break;
      }
    }
    if (hit == null) {
      unmatched.add(e);
    } else {
      used.add(hit);
    }
  }
  final leftover = [
    for (var i = 0; i < calls.length; i++)
      if (!used.contains(i)) calls[i],
  ];
  final why = <String>[];
  for (final e in unmatched) {
    final kinds = (e['kind'] as String).split('|');
    final same = leftover
        .where((x) => kinds.contains(_kindOf[x['name']] ?? x['name']))
        .toList();
    final pool = same.isNotEmpty ? same : leftover;
    final reason = pool.isNotEmpty
        ? _match(e, pool.first, today).$3
        : 'missing';
    why.add('${e['kind']}: $reason');
  }
  final extra = calls.length - expects.length;
  var invented = false;
  for (final x in leftover) {
    final kind = _kindOf[x['name']] ?? '${x['name']}';
    final args = (x['arguments'] as Map?) ?? const {};
    for (final e in unmatched) {
      if ((e['kind'] as String).split('|').contains(kind) &&
          (kind == 'calendar' || kind == 'alarm') &&
          args['time'] != null &&
          ((e['time'] as List?) ?? const []).isEmpty &&
          ((e['time_with_confirm'] as List?) ?? const []).isEmpty) {
        invented = true;
      }
    }
  }
  if (extra > 0) why.add('extra $extra');
  if (invented) why.add('invented time');
  return (
    score: why.isEmpty ? 1 : 0,
    h: extra > 0 || invented,
    confirmed: confirmedAny,
    why: why.join('; '),
  );
}
