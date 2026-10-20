import 'package:flutter/material.dart';

import '../../../core/learning/learning_source.dart';
import '../../../l10n/app_localizations.dart';
import 'expenses_repository.dart';
import 'quick_learning.dart';
import 'quick_money_catalog.dart';

/// 메모 칸이 비어 있을 때 칩으로 보여 주는 메모는 이만큼은 써 본 것('자주 쓰는').
const memoSuggestMinUses = 2;

/// 메모 칸 아래 칩 수.
const memoSuggestMax = 3;

/// 한 분류에서 써 본 메모 하나.
@immutable
class MemoSuggestion {
  const MemoSuggestion({
    required this.text,
    required this.count,
    required this.amount,
  });

  /// 가장 최근에 쓴 표기 그대로.
  final String text;
  final int count;

  /// 이 분류에서 이 메모로 가장 자주 쓴 금액(같으면 최근에 쓴 금액).
  final int amount;
}

/// 한 분류에서 써 본 메모들 — 많이 쓴 순, 같으면 최근에 쓴 순.
@immutable
class MemoBook {
  const MemoBook(this.memos);

  final List<MemoSuggestion> memos;

  /// 메모 칸 아래 칩(최대 [memoSuggestMax]개). 칸이 비어 있으면 [memoSuggestMinUses]번
  /// 이상 쓴 메모, 치는 중이면 친 글자로 시작하는 메모를 먼저, 그다음 친 글자가 든
  /// 메모(대소문자 무시). 친 것과 똑같은 메모는 뺀다.
  List<MemoSuggestion> suggest(String typed) {
    final q = _key(typed);
    if (q.isEmpty) {
      return [
        for (final m in memos)
          if (m.count >= memoSuggestMinUses) m,
      ].take(memoSuggestMax).toList();
    }
    final starts = <MemoSuggestion>[];
    final contains = <MemoSuggestion>[];
    for (final m in memos) {
      final k = _key(m.text);
      if (k == q) continue;
      if (k.startsWith(q)) {
        starts.add(m);
      } else if (k.contains(q)) {
        contains.add(m);
      }
    }
    return [...starts, ...contains].take(memoSuggestMax).toList();
  }
}

/// 같은 메모로 보는 열쇠 — 앞뒤·겹친 공백과 대소문자를 무시한다.
String _key(String s) => s.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

/// 분류마다 메모 모음(분류 id → 메모). 메모를 쓴 적 없는 분류는 빠진다.
Map<String, MemoBook> memoBooks(Iterable<QuickRecord> records) {
  final byCategory = <String, Map<String, _Tally>>{};
  for (final r in records) {
    final note = r.note;
    if (note == null) continue;
    (byCategory[r.categoryId] ??= {})
        .putIfAbsent(_key(note), _Tally.new)
        .add(r, note);
  }
  return {
    for (final e in byCategory.entries)
      e.key: MemoBook([
        for (final t in e.value.values.toList()..sort(_Tally.compare))
          t.toSuggestion(),
      ]),
  };
}

/// 메모 하나를 센 것.
class _Tally {
  int count = 0;
  String text = '';
  String last = '';
  final _amounts = <int, (int, String)>{}; // 금액 → (횟수, 마지막 날)

  void add(QuickRecord r, String note) {
    count++;
    if (r.date.compareTo(last) >= 0) {
      last = r.date;
      text = note;
    }
    final (n, day) = _amounts[r.amount] ?? (0, '');
    _amounts[r.amount] = (n + 1, r.date.compareTo(day) > 0 ? r.date : day);
  }

  MemoSuggestion toSuggestion() {
    final best = _amounts.entries.reduce((a, b) {
      final d = a.value.$1.compareTo(b.value.$1);
      if (d != 0) return d > 0 ? a : b;
      return a.value.$2.compareTo(b.value.$2) >= 0 ? a : b;
    });
    return MemoSuggestion(text: text, count: count, amount: best.key);
  }

  static int compare(_Tally a, _Tally b) {
    final byCount = b.count.compareTo(a.count);
    if (byCount != 0) return byCount;
    final byLast = b.last.compareTo(a.last);
    return byLast != 0 ? byLast : a.text.compareTo(b.text);
  }
}

/// 메모 자동 완성(`memo_suggest`) — 간편 입력 2단계 메모 칸 아래에 이 분류에서 자주 쓴
/// 메모(지출은 사용처, 수입은 메모)를 칩으로 보여 준다. 칩을 누르면 메모를 채우고, 금액이
/// 0원이면 그 메모로 가장 자주 쓴 금액도 채운다.
class MemoSuggestLearning extends LearningSource {
  MemoSuggestLearning(this._repo, {DateTime Function() clock = DateTime.now})
    : _clock = clock;

  final ExpensesRepository _repo;
  final DateTime Function() _clock;

  @override
  String get id => 'memo_suggest';

  @override
  String title(AppLocalizations l) => l.memoSuggestLearnTitle;

  @override
  String description(AppLocalizations l) => l.memoSuggestLearnDesc;

  /// 시트에 쓸 분류별 메모 모음. 꺼져 있으면 빈 값.
  Future<Map<String, MemoBook>> books(List<QuickRecord> records) async {
    if (!await isEnabled()) return const {};
    return memoBooks(quickRecordsSince(records, await LearningPrefs.since(id)));
  }

  /// '자주 쓰는 카페: 스타벅스 · 메가커피' — 자주 쓴 메모가 있는 분류마다 한 줄(지출
  /// 먼저, 자주 쓴 메모가 많은 분류부터).
  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final now = _clock();
    final since = await LearningPrefs.since(id);
    final out = <LearnedFact>[];
    for (final kind in QuickMoneyKind.values) {
      final books = memoBooks(
        quickRecordsSince(await loadQuickRecords(_repo, kind, now: now), since),
      );
      final rows = <(String, List<MemoSuggestion>)>[
        for (final e in books.entries)
          if (e.value.suggest('') case final top when top.isNotEmpty)
            (e.key, top),
      ];
      int uses(List<MemoSuggestion> ms) => ms.fold(0, (s, m) => s + m.count);
      rows.sort((a, b) => uses(b.$2).compareTo(uses(a.$2)));
      for (final (id, top) in rows) {
        final name = quickCategoryById(kind, id)?.name ?? l.otherCategory;
        final memos = top.map((m) => m.text).join(' · ');
        out.add(
          LearnedFact(
            kind == QuickMoneyKind.expense
                ? l.memoSuggestFactExpense(name, memos)
                : l.memoSuggestFactIncome(name, memos),
            icon: Icons.edit_note_rounded,
          ),
        );
      }
    }
    return out;
  }
}
