import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/learning/learning_source.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import 'expenses_repository.dart';
import 'quick_money_catalog.dart';

/// 자주 쓰는 기록 하나 — 종류·분류·사용처(수입은 메모)·금액이 같은 내역의 묶음.
@immutable
class FrequentCombo {
  const FrequentCombo({
    required this.kind,
    required this.category,
    required this.note,
    required this.amount,
    required this.count,
    required this.lastDate,
  });

  final QuickMoneyKind kind;
  final String? category;

  /// 지출은 사용처, 수입은 메모(비면 null).
  final String? note;
  final int amount;

  /// 최근 기간에 적은 횟수.
  final int count;

  /// 가장 최근에 쓴 날 'YYYY-MM-DD'.
  final String lastDate;

  bool get isIncome => kind == QuickMoneyKind.income;

  /// 숨기기 목록에 적는 키.
  String get key =>
      frequentComboKey(kind, category: category, note: note, amount: amount);

  /// 타일·사실에 보이는 이름 — 사용처(메모), 없으면 분류, 그것도 없으면 '지출'·'수입'.
  String label(AppLocalizations l) =>
      note ?? category ?? (isIncome ? l.incomeLabel : l.expenseLabel);

  /// '오늘 다시 기록'이 받는 내역 행 모양.
  Map<String, dynamic> toRow() => {
    'amount': amount,
    'category': category,
    if (isIncome) 'memo': note else 'merchant': note,
  };
}

String frequentComboKey(
  QuickMoneyKind kind, {
  required String? category,
  required String? note,
  required int amount,
}) => '${kind.name}|${category ?? ''}|${note ?? ''}|$amount';

/// 묶음을 세는 중간 값.
class _Tally {
  _Tally(
    this.kind,
    this.category,
    this.note,
    this.amount,
    this.last,
    this.date,
  );

  final QuickMoneyKind kind;
  final String? category;
  final String? note;
  final int amount;

  /// 가장 최근 '날짜 기록시각' — 같은 횟수면 이것으로 앞뒤를 가른다.
  String last;
  String date;
  int count = 0;

  FrequentCombo toCombo() => FrequentCombo(
    kind: kind,
    category: category,
    note: note,
    amount: amount,
    count: count,
    lastDate: date,
  );
}

String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

/// 지출·수입 행([ExpensesRepository.quickHistory] 모양: category·note·amount·date·
/// created_at)에서 자주 쓰는 묶음을 고른다 — [minCount]번 이상 적은 것만, 많이 쓴 순
/// (같으면 최근에 쓴 순)으로 최대 [limit]개. [hidden] 키는 뺀다.
List<FrequentCombo> rankFrequentCombos({
  required Iterable<Map<String, Object?>> expenses,
  required Iterable<Map<String, Object?>> incomes,
  Set<String> hidden = const {},
  int minCount = FrequentMoneyLearning.minCount,
  int limit = FrequentMoneyLearning.limit,
}) {
  final tallies = <String, _Tally>{};
  void tally(QuickMoneyKind kind, Map<String, Object?> row) {
    final amount = (row['amount'] as num?)?.round() ?? 0;
    final date = row['date'] as String?;
    if (amount < 1 || date == null) return;
    final category = _text(row['category']);
    final note = _text(row['note']);
    final key = frequentComboKey(
      kind,
      category: category,
      note: note,
      amount: amount,
    );
    if (hidden.contains(key)) return;
    final at = '$date ${row['created_at'] ?? ''}';
    final t = tallies.putIfAbsent(
      key,
      () => _Tally(kind, category, note, amount, at, date),
    );
    t.count++;
    if (at.compareTo(t.last) > 0) {
      t.last = at;
      t.date = date;
    }
  }

  for (final r in expenses) {
    tally(QuickMoneyKind.expense, r);
  }
  for (final r in incomes) {
    tally(QuickMoneyKind.income, r);
  }
  final list =
      [
        for (final t in tallies.values)
          if (t.count >= minCount) t,
      ]..sort((a, b) {
        final c = b.count.compareTo(a.count);
        return c != 0 ? c : b.last.compareTo(a.last);
      });
  return [for (final t in list.take(limit)) t.toCombo()];
}

/// 자주 쓰는 기록 — 최근 [days]일 동안 [minCount]번 이상 적은 지출·수입 묶음을 가계부
/// 내역 위에 타일로 띄운다. 한 번 누르면 오늘 날짜로 기록한다('오늘 다시 기록'과 같은 길).
///
/// 꺼져 있으면 타일이 없다. 초기화하면 숨긴 타일을 지우고 그 시각 이후 기록만 센다.
/// 정기 템플릿과 앱이 펼친 정기 회차는 세지 않는다(quickHistory 의 규칙).
class FrequentMoneyLearning extends LearningSource {
  const FrequentMoneyLearning(this._repo);

  final ExpensesRepository _repo;

  static const sourceId = 'frequent_money';
  static const days = 60;
  static const minCount = 2;
  static const limit = 6;
  static const _hiddenKey = 'learning.$sourceId.hidden';

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.frequentMoneyLearnTitle;

  @override
  String description(AppLocalizations l) => l.frequentMoneyLearnDesc;

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async => [
    for (final c in await combos())
      LearnedFact(
        l.frequentMoneyFact(c.label(l), l.amountWon(c.amount), c.count),
        icon: c.isIncome ? Icons.payments : Icons.receipt_long,
      ),
  ];

  @override
  Future<void> reset() async {
    await super.reset();
    await (await SharedPreferences.getInstance()).remove(_hiddenKey);
  }

  /// 지금 보일 타일(앞에 올 것부터). 꺼져 있으면 빈 목록.
  Future<List<FrequentCombo>> combos({DateTime? now}) async {
    if (!await isEnabled()) return const [];
    final today = now ?? DateTime.now();
    final from = ymd(DateTime(today.year, today.month, today.day - days));
    final resetAt = await LearningPrefs.since(id);
    List<Map<String, Object?>> sinceReset(List<Map<String, Object?>> rows) => [
      for (final r in rows)
        if (_createdSince(r, resetAt)) r,
    ];
    return rankFrequentCombos(
      expenses: sinceReset(
        await _repo.quickHistory(income: false, since: from),
      ),
      incomes: sinceReset(await _repo.quickHistory(income: true, since: from)),
      hidden: await hidden(),
    );
  }

  /// 숨긴 묶음의 키.
  Future<Set<String>> hidden() async =>
      ((await SharedPreferences.getInstance()).getStringList(_hiddenKey) ??
              const <String>[])
          .toSet();

  /// 이 묶음은 다시 보이지 않는다(초기화하면 돌아온다).
  Future<void> hide(FrequentCombo c) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_hiddenKey, [...await hidden(), c.key]);
  }

  /// 초기화 뒤에 기록한 행만. 기록 시각이 없는 옛 행은 초기화한 적이 있으면 뺀다.
  static bool _createdSince(Map<String, Object?> row, DateTime? since) {
    if (since == null) return true;
    final created = DateTime.tryParse(row['created_at'] as String? ?? '');
    return created != null && !created.isBefore(since);
  }
}

final frequentMoneyLearningProvider = Provider<FrequentMoneyLearning>(
  (ref) => FrequentMoneyLearning(ref.watch(expensesRepositoryProvider)),
);

/// 가계부 내역 위 타일 — 이번 달 내역이 바뀌면(기록·삭제·되돌리기) 다시 센다.
final frequentMoneyProvider = FutureProvider.autoDispose<List<FrequentCombo>>((
  ref,
) async {
  final today = ref.watch(currentDayProvider);
  ref.watch(expensesProvider(ym(today)));
  ref.watch(incomesProvider(ym(today)));
  return ref.watch(frequentMoneyLearningProvider).combos(now: today);
});
