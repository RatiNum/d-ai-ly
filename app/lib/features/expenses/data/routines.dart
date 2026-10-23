import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/learning/learning_source.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../input/data/applied_record.dart';
import '../../suggestions/data/suggestion_saver.dart';
import '../../suggestions/data/time_patterns.dart'
    show DaySlot, minuteOf, slotOf, typicalAmount;
import 'expenses_repository.dart';
import 'frequent_money.dart';

/// 묶음 기록의 규칙 값.
abstract final class RoutineRules {
  /// 같은 날 이 시간 안에 적은 지출을 '같이 적었다'고 본다.
  static const window = Duration(hours: 2);

  /// 서로 다른 날 세 번 같이 적었으면 묶음 후보.
  static const minDays = 3;

  /// 지난 30일(오늘 포함)을 본다.
  static const lookbackDays = 30;

  /// 감지는 둘·셋까지, 손으로 만들 때는 다섯까지.
  static const minItems = 2;
  static const maxItems = 5;

  /// 후보는 이만큼까지 — 앞의 것부터 하나씩 묻는다.
  static const maxCandidates = 3;

  /// '아니요' 한 묶음은 이만큼만 기억한다.
  static const maxDismissed = 300;
}

/// 같은 지출인지 가르는 열쇠 — 분류와 띄어쓰기·대소문자를 걷은 사용처(금액은 빼고).
String routineItemKey(String? category, String? merchant) =>
    '${category ?? ''}|${merchant == null ? '' : merchant.replaceAll(RegExp(r'\s+'), '').toLowerCase()}';

/// 묶음 열쇠 — 든 지출의 열쇠를 정렬해 이은 것(순서·금액은 가리지 않는다).
String routineSetKey(Iterable<String> itemKeys) =>
    jsonEncode([...itemKeys]..sort());

/// 묶음에 든 지출 한 건 — 분류·사용처·금액.
@immutable
class RoutineItem {
  const RoutineItem({
    required this.category,
    required this.merchant,
    required this.amount,
  });

  final String? category;
  final String? merchant;
  final int amount;

  String get key => routineItemKey(category, merchant);

  /// 보이는 이름 — 사용처, 없으면 분류, 그것도 없으면 '지출'.
  String label(AppLocalizations l) => merchant ?? category ?? l.expenseLabel;

  /// '지하철 1,450원'.
  String describe(AppLocalizations l) => '${label(l)} ${l.amountWon(amount)}';

  Map<String, Object?> toJson() => {'c': category, 'm': merchant, 'a': amount};

  static RoutineItem? fromJson(Object? j) {
    if (j is! Map) return null;
    final a = j['a'];
    if (a is! num || a < 1) return null;
    final c = j['c'];
    final m = j['m'];
    return RoutineItem(
      category: c is String && c.isNotEmpty ? c : null,
      merchant: m is String && m.isNotEmpty ? m : null,
      amount: a.round(),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RoutineItem &&
      other.category == category &&
      other.merchant == merchant &&
      other.amount == amount;

  @override
  int get hashCode => Object.hash(category, merchant, amount);
}

/// 한 번에 적는 묶음 — 사용자가 둔 것이라 학습을 초기화해도 남는다.
@immutable
class Routine {
  const Routine({
    required this.id,
    required this.slot,
    required this.items,
    this.name,
  });

  final String id;

  /// 자동 이름의 때('아침 묶음') — 같이 적어 온 시각의 가운데 값.
  final DaySlot slot;

  /// 사용자가 바꾼 이름. null 이면 때로 지은 이름(언어를 바꾸면 따라 바뀐다).
  final String? name;

  /// 적는 순서대로.
  final List<RoutineItem> items;

  String displayName(AppLocalizations l) =>
      name ?? l.routineAutoName(slot.name);

  int get total => items.fold(0, (s, i) => s + i.amount);

  String get setKey => routineSetKey([for (final i in items) i.key]);

  Routine renamed(String? name) =>
      Routine(id: id, slot: slot, items: items, name: name);

  Map<String, Object?> toJson() => {
    'id': id,
    's': slot.name,
    'n': ?name,
    'i': [for (final i in items) i.toJson()],
  };

  static Routine? fromJson(Object? j) {
    if (j is! Map) return null;
    final id = j['id'];
    final slot = DaySlot.values.asNameMap()[j['s']];
    final raw = j['i'];
    if (id is! String || slot == null || raw is! List) return null;
    final items = [for (final i in raw) ?RoutineItem.fromJson(i)];
    if (items.length < RoutineRules.minItems) return null;
    final n = j['n'];
    return Routine(
      id: id,
      slot: slot,
      items: items,
      name: n is String && n.trim().isNotEmpty ? n.trim() : null,
    );
  }
}

/// 새 묶음의 id.
String newRoutineId([DateTime? now]) =>
    'r${(now ?? DateTime.now()).microsecondsSinceEpoch}';

/// 같이 적어 온 지출 묶음 하나 — '두기'를 누르면 [Routine] 이 된다.
@immutable
class RoutineCandidate {
  const RoutineCandidate({
    required this.items,
    required this.slot,
    required this.days,
    required this.lastAt,
  });

  /// 보통 적는 순서대로.
  final List<RoutineItem> items;
  final DaySlot slot;

  /// 같이 적은 서로 다른 날 수.
  final int days;

  /// 가장 최근에 같이 적은 시각.
  final DateTime lastAt;

  String get setKey => routineSetKey([for (final i in items) i.key]);
}

/// 제안 문구의 지출 목록 — '지하철 1,450원과 스타벅스 4,500원'(셋이면 'A, B과 C').
String routineItemsPhrase(AppLocalizations l, List<RoutineItem> items) {
  final d = [for (final i in items) i.describe(l)];
  return switch (d.length) {
    0 => '',
    1 => d.single,
    2 => l.routineItemsTwo(d[0], d[1]),
    3 => l.routineItemsThree(d[0], d[1], d[2]),
    _ => l.routineItemsThree(
      d.sublist(0, d.length - 2).join(', '),
      d[d.length - 2],
      d.last,
    ),
  };
}

/// 배운 것 화면의 지출 목록 — '지하철 1,450원 + 스타벅스 4,500원'.
String routineItemsSum(AppLocalizations l, List<RoutineItem> items) =>
    [for (final i in items) i.describe(l)].join(' + ');

String? _text(Object? v) {
  final s = (v as String?)?.trim();
  return s == null || s.isEmpty ? null : s;
}

int _median(List<int> xs) {
  final sorted = [...xs]..sort();
  return sorted[(sorted.length - 1) ~/ 2];
}

class _Row {
  _Row(this.key, this.at, this.date);

  final String key;
  final DateTime at;
  final String date;
}

/// 지출 하나(열쇠)의 기록 — 보통 금액과 가장 최근 표기.
class _Combo {
  final _amounts = <(DateTime, int)>[];
  String? category;
  String? merchant;
  DateTime? _latest;

  void add(String? c, String? m, int amount, DateTime at) {
    _amounts.add((at, amount));
    final latest = _latest;
    if (latest == null || at.isAfter(latest)) {
      _latest = at;
      category = c;
      merchant = m; // 사용처는 가장 최근 표기로
    }
  }

  /// 가장 자주 쓴 금액(기록한 순서로 센다 — 같으면 최근 것).
  int get amount {
    final sorted = [..._amounts]..sort((a, b) => a.$1.compareTo(b.$1));
    return typicalAmount([for (final (_, a) in sorted) a]);
  }

  RoutineItem toItem() =>
      RoutineItem(category: category, merchant: merchant, amount: amount);
}

/// 같이 적은 한 묶음(열쇠 둘·셋)이 보인 날들.
class _Seen {
  _Seen(this.members) : key = routineSetKey(members);

  final List<String> members;
  final String key;

  /// 쓴 날 → (그 묶음을 처음 적기 시작한 시각, 열쇠별로 적은 시각).
  final byDate = <String, (DateTime, Map<String, DateTime>)>{};

  void add(String date, DateTime anchor, Map<String, DateTime> times) {
    final had = byDate[date];
    if (had == null || anchor.isBefore(had.$1)) byDate[date] = (anchor, times);
  }

  int get days => byDate.length;

  DateTime get lastAt =>
      byDate.values.map((v) => v.$1).reduce((a, b) => a.isAfter(b) ? a : b);

  RoutineCandidate toCandidate(Map<String, _Combo> combos) {
    // 보통 먼저 적는 것부터('지하철 → 스타벅스').
    final order = {
      for (final k in members)
        k: _median([for (final (_, t) in byDate.values) minuteOf(t[k]!)]),
    };
    final keys = [...members]
      ..sort((a, b) {
        final c = order[a]!.compareTo(order[b]!);
        return c != 0 ? c : a.compareTo(b);
      });
    return RoutineCandidate(
      items: [for (final k in keys) combos[k]!.toItem()],
      slot: slotOf(
        _median([for (final (at, _) in byDate.values) minuteOf(at)]),
      ),
      days: days,
      lastAt: lastAt,
    );
  }
}

int _better(_Seen a, _Seen b) {
  final byDays = b.days.compareTo(a.days);
  if (byDays != 0) return byDays;
  final byRecent = b.lastAt.compareTo(a.lastAt);
  if (byRecent != 0) return byRecent;
  final bySize = b.members.length.compareTo(a.members.length);
  return bySize != 0 ? bySize : a.key.compareTo(b.key);
}

/// 같이 적는 지출 묶음 찾기 — [rows] 는 [ExpensesRepository.quickHistory] 모양(category·
/// note(사용처)·amount·date·created_at)의 지출.
///
/// 지출 하나 = 분류 + 사용처(띄어쓰기·대소문자 무시), 금액은 그 지출에 가장 자주 쓴 금액.
/// 같은 날(쓴 날과 기록한 날이 모두 같은 날) 기록 시각으로 2시간 안에 같이 적은 둘·셋이
/// [today] 까지 30일 안의 서로 다른 날 세 번 이상이면 후보다. 기록 시각이 없는 옛 행과
/// [since] 이전 기록은 보지 않는다(학습 초기화).
///
/// 같은 날들에 셋이 함께였으면 그 안의 둘은 따로 묻지 않는다. 거절한 묶음([dismissed]),
/// 이미 둔 묶음([saved])과 그 안에 드는 묶음은 뺀다. 같이 적은 날이 많은 순, 같으면 최근에
/// 같이 적은 순으로 최대 [limit]개.
List<RoutineCandidate> detectRoutines(
  Iterable<Map<String, Object?>> rows, {
  required DateTime today,
  DateTime? since,
  Set<String> dismissed = const {},
  Iterable<Routine> saved = const [],
  int limit = RoutineRules.maxCandidates,
}) {
  final from = DateTime(
    today.year,
    today.month,
    today.day - (RoutineRules.lookbackDays - 1),
  );
  final fromYmd = ymd(from);
  final combos = <String, _Combo>{};
  final days = <String, List<_Row>>{};
  for (final r in rows) {
    final amount = (r['amount'] as num?)?.round() ?? 0;
    final date = r['date'] as String?;
    final at = DateTime.tryParse(r['created_at'] as String? ?? '');
    if (amount < 1 || date == null || at == null) continue;
    if (at.isBefore(from) || date.compareTo(fromYmd) < 0) continue;
    if (since != null && at.isBefore(since)) continue;
    final category = _text(r['category']);
    final merchant = _text(r['note']);
    if (category == null && merchant == null) continue; // 이름 없는 지출은 묶지 않는다
    final key = routineItemKey(category, merchant);
    (combos[key] ??= _Combo()).add(category, merchant, amount, at);
    (days['$date|${ymd(at)}'] ??= []).add(_Row(key, at, date));
  }

  final seen = <String, _Seen>{};
  for (final day in days.values) {
    day.sort((a, b) => a.at.compareTo(b.at));
    for (var i = 0; i < day.length; i++) {
      final anchor = day[i];
      // 이 기록부터 2시간 안에 뒤이어 적은 다른 지출(처음 적은 시각).
      final others = <String, DateTime>{};
      for (var j = i + 1; j < day.length; j++) {
        if (day[j].at.difference(anchor.at) > RoutineRules.window) break;
        if (day[j].key != anchor.key) {
          others.putIfAbsent(day[j].key, () => day[j].at);
        }
      }
      final keys = others.keys.toList();
      void note(List<String> members) {
        final s = seen.putIfAbsent(
          routineSetKey(members),
          () => _Seen([...members]..sort()),
        );
        s.add(anchor.date, anchor.at, {
          anchor.key: anchor.at,
          for (final k in members)
            if (k != anchor.key) k: others[k]!,
        });
      }

      for (var a = 0; a < keys.length; a++) {
        note([anchor.key, keys[a]]);
        for (var b = a + 1; b < keys.length; b++) {
          note([anchor.key, keys[a], keys[b]]);
        }
      }
    }
  }

  final qualified = [
    for (final s in seen.values)
      if (s.days >= RoutineRules.minDays) s,
  ];
  bool subsumed(_Seen pair) =>
      pair.members.length == 2 &&
      qualified.any(
        (t) =>
            t.members.length == 3 &&
            t.days == pair.days &&
            pair.members.every(t.members.contains),
      );
  final savedSets = [
    for (final r in saved) {for (final i in r.items) i.key},
  ];
  final kept = [
    for (final s in qualified)
      if (!subsumed(s) &&
          !dismissed.contains(s.key) &&
          !savedSets.any((set) => s.members.every(set.contains)))
        s,
  ]..sort(_better);
  return [for (final s in kept.take(limit)) s.toCandidate(combos)];
}

/// 묶음의 지출을 모두 [today] 날짜로 적는다(묶음 순서대로) — 결과 스낵바와 한 번에
/// 되돌리기의 재료를 돌려준다. 하나라도 못 적으면 앞서 적은 것을 지우고 오류를 다시
/// 던진다(반만 적힌 묶음이 남지 않게).
Future<List<AppliedRecord>> recordRoutine(
  ExpensesRepository repo,
  Routine routine, {
  required DateTime today,
}) async {
  final records = <AppliedRecord>[];
  try {
    for (final item in routine.items) {
      records.add(
        await saveSuggestedExpense(
          repo,
          category: item.category,
          merchant: item.merchant,
          amount: item.amount,
          day: today,
        ),
      );
    }
  } catch (_) {
    for (final r in records.reversed) {
      try {
        await repo.deleteExpense(r.id!);
      } catch (e) {
        debugPrint('routine rollback failed: $e');
      }
    }
    rethrow;
  }
  return records;
}

/// 둔 묶음·거절한 묶음 — 기기에만 둔다(기기 기록 모두 지우기가 `learning.*` 와 함께
/// 지운다).
class RoutineStore {
  const RoutineStore();

  static const routinesKey = 'learning.${RoutinesLearning.sourceId}.saved';
  static const dismissedKey = 'learning.${RoutinesLearning.sourceId}.dismissed';

  Future<List<Routine>> routines() async {
    final raw = (await SharedPreferences.getInstance()).getString(routinesKey);
    if (raw == null) return const [];
    try {
      return [for (final j in jsonDecode(raw) as List) ?Routine.fromJson(j)];
    } catch (_) {
      return const [];
    }
  }

  /// [index] 자리에 둔다 — 기본은 맨 앞(방금 만든 묶음이 타일 줄 첫자리에 보이게).
  Future<void> insert(Routine routine, {int index = 0}) async {
    final list = [
      for (final r in await routines())
        if (r.id != routine.id) r,
    ];
    list.insert(index.clamp(0, list.length), routine);
    await _save(list);
  }

  /// 묶음을 푼다. 있던 자리를 돌려준다(되돌리기가 그 자리에 다시 둔다). 없으면 -1.
  Future<int> remove(String id) async {
    final list = [...await routines()];
    final i = list.indexWhere((r) => r.id == id);
    if (i < 0) return -1;
    list.removeAt(i);
    await _save(list);
    return i;
  }

  /// 이름을 바꾼다. 비우면 때로 지은 이름으로 돌아간다.
  Future<void> rename(String id, String? name) async {
    final trimmed = name?.trim();
    final next = trimmed == null || trimmed.isEmpty ? null : trimmed;
    await _save([
      for (final r in await routines()) r.id == id ? r.renamed(next) : r,
    ]);
  }

  Future<Set<String>> dismissed() async =>
      ((await SharedPreferences.getInstance()).getStringList(dismissedKey) ??
              const <String>[])
          .toSet();

  /// 이 묶음은 다시 묻지 않는다(초기화하면 다시 묻는다).
  Future<void> dismiss(String setKey) async {
    final p = await SharedPreferences.getInstance();
    final list = [...?p.getStringList(dismissedKey)]
      ..remove(setKey)
      ..add(setKey);
    await p.setStringList(
      dismissedKey,
      list.length > RoutineRules.maxDismissed
          ? list.sublist(list.length - RoutineRules.maxDismissed)
          : list,
    );
  }

  Future<void> clearDismissed() async =>
      (await SharedPreferences.getInstance()).remove(dismissedKey);

  Future<void> _save(List<Routine> list) async =>
      (await SharedPreferences.getInstance()).setString(
        routinesKey,
        jsonEncode([for (final r in list) r.toJson()]),
      );
}

/// 함께 적는 기록 — 같은 날 2시간 안에 같이 적는 지출이 30일 동안 사흘 이상 보이면
/// '자주 쓰는 기록' 줄에서 한 번에 적는 묶음으로 둘지 묻는다.
///
/// 끄면 묻지 않고 묶음 타일도 띄우지 않는다(묶음은 지우지 않아 다시 켜면 돌아온다).
/// 초기화하면 거절한 묶음을 잊고 그 시각 이후 기록만 본다. 둔 묶음은 사용자가 고른
/// 것이라 남긴다(즐겨찾기처럼 하나씩 '묶음 풀기'로 푼다).
class RoutinesLearning extends LearningSource {
  const RoutinesLearning(
    this._repo, {
    this.store = const RoutineStore(),
    this.clock,
  });

  final ExpensesRepository _repo;
  final RoutineStore store;

  /// 지금 시각(테스트 주입용, 기본 [DateTime.now]).
  final DateTime Function()? clock;

  static const sourceId = 'routines';

  DateTime _now() => (clock ?? DateTime.now)();

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.routineLearnTitle;

  @override
  String description(AppLocalizations l) => l.routineLearnDesc;

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async => [
    for (final r in await store.routines())
      LearnedFact(
        l.routineFact(r.displayName(l), routineItemsSum(l, r.items)),
        icon: Icons.layers_outlined,
      ),
    for (final c in await candidates())
      LearnedFact(
        l.routineFactSeen(c.slot.name, routineItemsSum(l, c.items)),
        icon: Icons.layers_outlined,
      ),
  ];

  /// 거절한 묶음을 잊고 지금부터 다시 본다. 둔 묶음은 그대로.
  @override
  Future<void> reset() async {
    await LearningPrefs.markReset(id, now: _now());
    await store.clearDismissed();
  }

  /// 타일 줄에 띄울 묶음(앞에 올 것부터). 꺼져 있으면 빈 목록.
  Future<List<Routine>> routines() async =>
      await isEnabled() ? store.routines() : const <Routine>[];

  /// 지금 물을 묶음 후보(앞의 것부터). 꺼져 있으면 빈 목록.
  Future<List<RoutineCandidate>> candidates({DateTime? today}) async {
    if (!await isEnabled()) return const [];
    final now = today ?? _now();
    final day = DateTime(now.year, now.month, now.day);
    final from = DateTime(
      day.year,
      day.month,
      day.day - (RoutineRules.lookbackDays - 1),
    );
    return detectRoutines(
      await _repo.quickHistory(income: false, since: ymd(from)),
      today: day,
      since: await LearningPrefs.since(id),
      dismissed: await store.dismissed(),
      saved: await store.routines(),
    );
  }

  /// 손으로 만드는 묶음의 때 — 이 지출들을 기록해 온 시각(자주 쓰는 기록과 같은 두 달)의
  /// 가운데 값. 기록이 없으면 지금.
  Future<DaySlot> slotFor(
    List<RoutineItem> items, {
    required DateTime now,
  }) async {
    final keys = {for (final i in items) i.key};
    final from = DateTime(
      now.year,
      now.month,
      now.day - FrequentMoneyLearning.days,
    );
    final minutes = <int>[
      for (final r in await _repo.quickHistory(income: false, since: ymd(from)))
        if (keys.contains(
          routineItemKey(_text(r['category']), _text(r['note'])),
        ))
          ?_minuteOf(r['created_at']),
    ];
    return slotOf(minutes.isEmpty ? minuteOf(now) : _median(minutes));
  }

  static int? _minuteOf(Object? createdAt) {
    final at = DateTime.tryParse(createdAt as String? ?? '');
    return at == null ? null : minuteOf(at);
  }
}

final routinesLearningProvider = Provider<RoutinesLearning>(
  (ref) => RoutinesLearning(ref.watch(expensesRepositoryProvider)),
);

/// 함께 적는 기록이 켜져 있는가 — 꺼져 있으면 자주 쓰는 기록의 '묶음 만들기'도 없다.
final routinesEnabledProvider = FutureProvider.autoDispose<bool>((ref) async {
  try {
    return await ref.watch(routinesLearningProvider).isEnabled();
  } catch (_) {
    return false;
  }
});

/// '자주 쓰는 기록' 줄 맨 앞의 묶음 타일. 꺼져 있으면 비어 있다. 두고 바꾸고 푼 뒤
/// 무효화한다.
final routinesProvider = FutureProvider.autoDispose<List<Routine>>((ref) async {
  try {
    return await ref.watch(routinesLearningProvider).routines();
  } catch (e) {
    debugPrint('routines unavailable: $e');
    return const [];
  }
});

/// 지금 묻는 묶음 후보 하나 — 이번 달 지출이 바뀌면(기록·삭제·되돌리기) 다시 찾는다.
final routineOfferProvider = FutureProvider.autoDispose<RoutineCandidate?>((
  ref,
) async {
  final today = ref.watch(currentDayProvider);
  ref.watch(expensesProvider(ym(today)));
  try {
    final list = await ref
        .watch(routinesLearningProvider)
        .candidates(today: today);
    return list.firstOrNull;
  } catch (e) {
    // 제안은 덤이다 — 기록을 못 읽어도 타일 줄은 그대로 쓴다.
    debugPrint('routine offer unavailable: $e');
    return null;
  }
});
