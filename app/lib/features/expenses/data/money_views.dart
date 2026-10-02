/// 가계부 지출 달력·카테고리·주간 요약 뷰의 계산(순수 함수).
library;

double _amt(Map<String, dynamic> e) => (e['amount'] as num?)?.toDouble() ?? 0;

/// 날짜(YYYY-MM-DD)별 지출 합계.
Map<String, double> dailyTotals(List<Map<String, dynamic>> expenses) {
  final out = <String, double>{};
  for (final e in expenses) {
    final d = e['date'] as String?;
    if (d == null) continue;
    out.update(d, (v) => v + _amt(e), ifAbsent: () => _amt(e));
  }
  return out;
}

/// 카테고리별 합계(큰 순). 미분류는 [otherLabel] 로 묶는다.
List<({String category, double total, int count, double share})> categoryTotals(
  List<Map<String, dynamic>> expenses, {
  required String otherLabel,
}) {
  final sum = <String, double>{};
  final cnt = <String, int>{};
  var all = 0.0;
  for (final e in expenses) {
    final c = (e['category'] as String?)?.trim();
    final key = (c == null || c.isEmpty) ? otherLabel : c;
    sum.update(key, (v) => v + _amt(e), ifAbsent: () => _amt(e));
    cnt.update(key, (v) => v + 1, ifAbsent: () => 1);
    all += _amt(e);
  }
  final out = [
    for (final k in sum.keys)
      (
        category: k,
        total: sum[k]!,
        count: cnt[k]!,
        share: all == 0 ? 0.0 : sum[k]! / all,
      ),
  ]..sort((a, b) => b.total.compareTo(a.total));
  return out;
}

/// 달의 주(월~일)별 요약. 달의 첫 주·마지막 주는 그 달에 든 날만 센다.
class WeekSummary {
  const WeekSummary({
    required this.index,
    required this.start,
    required this.end,
    required this.expense,
    required this.income,
    required this.count,
    this.topCategory,
  });

  /// 1부터.
  final int index;
  final DateTime start;
  final DateTime end;
  final double expense;
  final double income;

  /// 지출 건수.
  final int count;
  final String? topCategory;
}

List<WeekSummary> weeklySummaries(
  String month, {
  required List<Map<String, dynamic>> expenses,
  required List<Map<String, dynamic>> incomes,
}) {
  final parts = month.split('-').map(int.parse).toList();
  final first = DateTime(parts[0], parts[1], 1);
  final last = DateTime(parts[0], parts[1] + 1, 0);
  final out = <WeekSummary>[];
  var start = first;
  var index = 1;
  while (!start.isAfter(last)) {
    final sunday = start.add(Duration(days: 7 - start.weekday));
    final end = sunday.isAfter(last) ? last : sunday;
    bool inWeek(Map<String, dynamic> e) {
      final d = DateTime.tryParse((e['date'] as String?) ?? '');
      return d != null && !d.isBefore(start) && !d.isAfter(end);
    }

    final ex = expenses.where(inWeek).toList();
    final inc = incomes.where(inWeek).toList();
    final byCat = <String, double>{};
    for (final e in ex) {
      final c = (e['category'] as String?)?.trim();
      if (c == null || c.isEmpty) continue;
      byCat.update(c, (v) => v + _amt(e), ifAbsent: () => _amt(e));
    }
    String? top;
    if (byCat.isNotEmpty) {
      top = (byCat.entries.toList()..sort((a, b) => b.value.compareTo(a.value)))
          .first
          .key;
    }
    out.add(
      WeekSummary(
        index: index++,
        start: start,
        end: end,
        expense: ex.fold(0.0, (s, e) => s + _amt(e)),
        income: inc.fold(0.0, (s, e) => s + _amt(e)),
        count: ex.length,
        topCategory: top,
      ),
    );
    start = end.add(const Duration(days: 1));
  }
  return out;
}
