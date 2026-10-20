import 'package:flutter/foundation.dart';

import '../../core/utils/category.dart';
import '../../core/utils/date_keys.dart';

/// 기록에서 찾은 '매달 나가는(들어오는) 돈' 하나 — 가계부 맨 위 카드의 재료.
@immutable
class RecurringSeries {
  const RecurringSeries({
    required this.income,
    required this.category,
    required this.label,
    required this.amount,
    required this.day,
    required this.months,
    required this.latestId,
    required this.latestDate,
  });

  final bool income;

  /// 저장된 분류(수입은 월급 별칭을 모은 이름). 미분류면 null.
  final String? category;

  /// 지출 사용처·수입 메모(가장 최근 회차). 없으면 null.
  final String? label;

  /// 가장 최근 회차의 금액(원).
  final int amount;

  /// 가장 흔한 날(1~31) — 등록하면 recur_day 가 된다.
  final int day;

  /// 이어진 달 수.
  final int months;

  /// 가장 최근 회차의 행 id — 등록하면 이 행이 반복 템플릿이 된다.
  final int latestId;

  /// 가장 최근 회차의 날짜('YYYY-MM-DD').
  final String latestDate;

  /// 카드·사실에 보일 이름 — 사용처·메모가 있으면 그것, 없으면 분류.
  String get name => label ?? category ?? '';

  /// 같은 반복인가 — 종류·분류가 같고, 이름(사용처·메모)이 같으면 금액이 바뀌어도 같다.
  /// 한쪽이라도 이름이 없으면 금액이 ±5% 안일 때만 같다(이름 없는 '구독' 둘을 가르려고).
  bool sameAs({
    required bool income,
    required String? category,
    required String? label,
    required num amount,
  }) {
    if (income != this.income) return false;
    if (_categoryKey(income, category) != _categoryKey(income, this.category)) {
      return false;
    }
    final a = normalizeSeriesLabel(label);
    final b = normalizeSeriesLabel(this.label);
    if (a.isNotEmpty && b.isNotEmpty) return a == b;
    return _within(amount.round(), this.amount, _sameAmount);
  }
}

/// 사용처·메모 비교용 — 대소문자와 공백을 무시한다('Netflix ' = 'netflix').
String normalizeSeriesLabel(String? s) =>
    (s ?? '').toLowerCase().replaceAll(RegExp(r'\s+'), '');

/// 한 반복의 금액은 서로 ±5% 안.
const _sameAmount = 0.05;

/// 그 달에 '비슷한 돈'으로 볼 폭. 이 폭 안의 행이 한 달에 둘 이상이면 매달 한 번 나가는
/// 돈이 아니라 자주 사는 것이다(같은 카페 4,500원·4,700원). 사용처가 있으면 넓게(±20%),
/// 사용처 없이 분류만 같으면 좁게(±5%) 본다 — 이름 없는 '구독' 10,900원·13,500원은
/// 서로 다른 반복이다.
const _similarNamed = 0.20;
const _similarUnnamed = 0.05;

/// 한 반복의 날은 서로 ±3일 안(모두 7일 폭 안).
const _daySpread = 6;

/// 월급은 두 달이면 충분하다(한 해에 열두 번뿐이고 금액이 크다). 나머지는 석 달.
const _monthsNeeded = 3;
const _salaryMonthsNeeded = 2;

/// 반복으로 보지 않은 행들에서 매달 반복을 찾는다(순수 함수).
///
/// 같은 종류·같은 분류·같은 사용처(수입은 메모, 없으면 둘 다 빈 것끼리)이고 금액이 서로
/// ±5% 안, 날이 서로 ±3일 안인 행이 [_monthsNeeded]달 이상 이어지면 반복이다(월급은
/// [_salaryMonthsNeeded]달). 그 밖의 규칙:
///  - 가장 최근 회차가 이번 달이나 지난달이어야 한다(끊긴 구독은 묻지 않는다).
///  - 이어진 달마다 그 행이 그 묶음에서 '비슷한 돈'인 유일한 행이어야 한다(사용처가
///    있으면 ±20%, 없으면 ±5%).
///  - 같은 반복의 템플릿(is_recurring=1)이 이미 있거나 [dismissed] 에 있으면 뺀다.
///  - 분류도 사용처도 없는 돈은 카드로 말할 수 없어 뺀다.
/// [rows]·[templates] 는 한 종류([income])의 행이다. 최근 회차가 늦은 것부터 돌려준다.
List<RecurringSeries> detectRecurringSeries({
  required List<Map<String, dynamic>> rows,
  required bool income,
  required DateTime today,
  List<Map<String, dynamic>> templates = const [],
  List<RecurringSeries> dismissed = const [],
}) {
  final thisMonth = _monthIndex(today);
  final groups = <String, List<_Row>>{};
  for (final r in rows) {
    if (r['is_recurring'] == 1) continue;
    final id = r['id'];
    final date = DateTime.tryParse(r['date'] as String? ?? '');
    final amount = (r['amount'] as num?)?.round() ?? 0;
    if (id is! int || date == null || amount <= 0) continue;
    final category = _category(income, r['category'] as String?);
    final label = _label(income, r);
    if (category == null && label == null) continue;
    groups
        .putIfAbsent(
          '${category ?? ''}|${normalizeSeriesLabel(label)}',
          () => [],
        )
        .add(_Row(id, date, amount, category, label));
  }

  final out = <RecurringSeries>[];
  for (final group in groups.values) {
    // 최근 회차부터(같은 날은 나중에 넣은 행부터).
    group.sort((a, b) {
      final d = b.date.compareTo(a.date);
      return d != 0 ? d : b.id.compareTo(a.id);
    });
    final byMonth = <int, List<_Row>>{};
    for (final r in group) {
      byMonth.putIfAbsent(_monthIndex(r.date), () => []).add(r);
    }
    final used = <int>{};
    final similarRatio = group.first.label == null
        ? _similarUnnamed
        : _similarNamed;
    for (final latest in group) {
      final m0 = _monthIndex(latest.date);
      if (m0 > thisMonth || used.contains(latest.id)) continue;
      if (m0 < thisMonth - 1) break;
      // 지난달 회차인데 이번 달에 비슷한 돈이 있으면 그 행이 이 반복의 최근 회차다.
      if (m0 < thisMonth &&
          (byMonth[thisMonth] ?? const <_Row>[]).any(
            (r) => _within(r.amount, latest.amount, similarRatio),
          )) {
        continue;
      }
      final run = <_Row>[];
      for (var m = m0; ; m--) {
        final similar = [
          for (final r in byMonth[m] ?? const <_Row>[])
            if (_within(r.amount, latest.amount, similarRatio)) r,
        ];
        if (similar.length != 1 || !_fits([...run, similar.single])) break;
        run.add(similar.single);
      }
      used.addAll(run.map((r) => r.id));
      final needed = income && latest.category == salaryCategory
          ? _salaryMonthsNeeded
          : _monthsNeeded;
      if (run.length < needed) continue;
      final series = RecurringSeries(
        income: income,
        category: latest.category,
        label: latest.label,
        amount: latest.amount,
        day: _commonDay(run),
        months: run.length,
        latestId: latest.id,
        latestDate: ymd(latest.date),
      );
      final registered = templates.any(
        (t) => series.sameAs(
          income: income,
          category: t['category'] as String?,
          label: _label(income, t),
          amount: (t['amount'] as num?) ?? 0,
        ),
      );
      final declined = dismissed.any(
        (d) => series.sameAs(
          income: d.income,
          category: d.category,
          label: d.label,
          amount: d.amount,
        ),
      );
      if (registered || declined) continue;
      out.add(series);
    }
  }
  out.sort(compareRecurringSeries);
  return out;
}

/// 카드에 먼저 보일 순서 — 최근 회차가 늦은 것, 오래 이어진 것, 큰 돈 순.
int compareRecurringSeries(RecurringSeries a, RecurringSeries b) {
  final d = b.latestDate.compareTo(a.latestDate);
  if (d != 0) return d;
  final m = b.months.compareTo(a.months);
  if (m != 0) return m;
  return b.amount.compareTo(a.amount);
}

class _Row {
  const _Row(this.id, this.date, this.amount, this.category, this.label);

  final int id;
  final DateTime date;
  final int amount;
  final String? category;
  final String? label;
}

String? _category(bool income, String? raw) =>
    income ? normalizeIncomeCategory(raw) : normalizeCategory(raw);

String _categoryKey(bool income, String? raw) => _category(income, raw) ?? '';

/// 지출은 사용처, 수입은 메모가 이름이다.
String? _label(bool income, Map<String, dynamic> row) {
  final v = (income ? row['memo'] : row['merchant']) as String?;
  final t = v?.trim();
  return t == null || t.isEmpty ? null : t;
}

bool _within(int a, int b, double ratio) {
  final hi = a > b ? a : b;
  return (a - b).abs() <= hi * ratio;
}

/// 금액이 서로 ±5% 안이고 날이 7일 폭 안인가.
bool _fits(List<_Row> run) {
  var lo = run.first.amount, hi = lo;
  var first = run.first.date.day, last = first;
  for (final r in run) {
    if (r.amount < lo) lo = r.amount;
    if (r.amount > hi) hi = r.amount;
    if (r.date.day < first) first = r.date.day;
    if (r.date.day > last) last = r.date.day;
  }
  return hi - lo <= hi * _sameAmount && last - first <= _daySpread;
}

/// 가장 흔한 날. 같으면 최근 회차의 날([run] 은 최근 회차부터).
int _commonDay(List<_Row> run) {
  final counts = <int, int>{};
  for (final r in run) {
    counts[r.date.day] = (counts[r.date.day] ?? 0) + 1;
  }
  var best = run.first.date.day;
  for (final r in run) {
    if (counts[r.date.day]! > counts[best]!) best = r.date.day;
  }
  return best;
}

int _monthIndex(DateTime d) => d.year * 12 + d.month - 1;
