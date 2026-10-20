import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/learning/learning_source.dart';
import '../../../l10n/app_localizations.dart';
import '../../expenses/data/quick_money_catalog.dart';
import '../../input/data/input_suggestions.dart';

enum FavoriteKind { text, quick }

/// 즐겨찾기 하나 — 입력바 문장('커피 4500') 또는 간편 입력 한 건(종류·분류·메모·금액).
///
/// 입력바 칩 줄 맨 앞에 별로 붙는다. 문장은 평소 입력 경로로 보내고, 간편 입력은 간편
/// 입력처럼 바로 저장한다(둘 다 되돌리기가 남는다).
@immutable
class Favorite {
  const Favorite.text(String this.text)
    : kind = FavoriteKind.text,
      money = null,
      categoryId = null,
      memo = null,
      amount = null;

  const Favorite.quick({
    required QuickMoneyKind this.money,
    required String this.categoryId,
    this.memo,
    required int this.amount,
  }) : kind = FavoriteKind.quick,
       text = null;

  final FavoriteKind kind;

  /// 문장 즐겨찾기 — 보내는 문장(제안 꼴: 앞의 날짜 말을 뗀 것).
  final String? text;

  /// 간편 입력 즐겨찾기.
  final QuickMoneyKind? money;
  final String? categoryId;
  final String? memo;
  final int? amount;

  /// 같은 즐겨찾기인지 가르는 열쇠. 문장은 띄어쓰기·대소문자를 가리지 않는다.
  String get key => switch (kind) {
    FavoriteKind.text => 't:${suggestionKey(text!)}',
    FavoriteKind.quick => 'q:${money!.name}|$categoryId|${memo ?? ''}|$amount',
  };

  /// 간편 입력 분류(다음 버전에서 사라진 분류면 null).
  QuickCategory? get category => kind == FavoriteKind.quick
      ? quickCategoryById(money!, categoryId!)
      : null;

  Map<String, Object?> toJson() => switch (kind) {
    FavoriteKind.text => {'t': text},
    FavoriteKind.quick => {
      'k': money!.name,
      'c': categoryId,
      'm': memo,
      'a': amount,
    },
  };

  static Favorite? fromJson(Object? j) {
    if (j is! Map) return null;
    final text = j['t'];
    if (text is String && text.isNotEmpty) return Favorite.text(text);
    final money = QuickMoneyKind.values.asNameMap()[j['k']];
    final c = j['c'];
    final a = j['a'];
    if (money == null || c is! String || a is! num) return null;
    final m = j['m'];
    return Favorite.quick(
      money: money,
      categoryId: c,
      memo: m is String && m.isNotEmpty ? m : null,
      amount: a.toInt(),
    );
  }

  @override
  bool operator ==(Object other) => other is Favorite && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// 즐겨찾기 규칙 값.
abstract final class FavoriteRules {
  /// 30일 안에 같은 것을 세 번 저장하면 묻는다.
  static const window = Duration(days: 30);
  static const repeats = 3;

  /// 즐겨찾기는 이만큼까지(넘으면 가장 오래된 것부터 뺀다).
  static const maxFavorites = 12;
}

/// 칩·문구에 보이는 이름 — 문장은 그대로, 간편 입력은 '스타벅스 4,500원'(메모가 없으면
/// 분류 이름).
String favoriteLabel(AppLocalizations l, Favorite f) {
  if (f.kind == FavoriteKind.text) return f.text!;
  final what = f.memo ?? f.category?.name ?? l.otherCategory;
  return '$what ${l.amountWon(f.amount!)}';
}

/// 앞말 뒤의 '을/를' — 받침이 있으면 '을'. 숫자는 읽는 소리('4500' → 오백 → '을').
/// 따옴표·문장부호는 건너뛰고 본다. 한글·숫자가 아니면 '를'.
String josaEulReul(String word) {
  final w = word.replaceAll(RegExp(r"[\s'‘’“”.,!?~]+$"), '');
  if (w.isEmpty) return '를';
  final last = w.runes.last;
  if (last >= 0xAC00 && last <= 0xD7A3) {
    return (last - 0xAC00) % 28 == 0 ? '를' : '을';
  }
  // 0(십·백·천·만 — 모두 받침)·1 일·3 삼·6 육·7 칠·8 팔은 받침, 2 이·4 사·5 오·9 구는 없음.
  const withBatchim = {0x30, 0x31, 0x33, 0x36, 0x37, 0x38};
  if (last >= 0x30 && last <= 0x39) {
    return withBatchim.contains(last) ? '을' : '를';
  }
  return '를';
}

/// 방금 보낸 문장 [text] 가 30일 안에 세 번째 저장이면 즐겨찾기 후보.
///
/// 기록([rows], 상호작용 기록)은 최근 입력 제안과 같은 기준으로 센다 — 입력바에서 저장까지
/// 간 호출 하나짜리 입력만, 앞의 날짜 말을 뗀 꼴로 모은다('어제 커피 4500' = '커피
/// 4500'). [since] 이전 기록은 세지 않는다(학습 초기화). 이미 즐겨찾기이거나 한 번
/// 물었던 것([skip] 의 열쇠)은 다시 묻지 않는다.
Favorite? textFavoriteCandidate(
  Iterable<Map<String, Object?>> rows,
  String text, {
  required DateTime now,
  DateTime? since,
  Set<String> skip = const {},
}) {
  final normalized = normalizeSuggestionText(text);
  if (normalized == null) return null;
  final f = Favorite.text(normalized);
  if (skip.contains(f.key)) return null;
  final want = suggestionKey(normalized);
  final from = now.subtract(FavoriteRules.window);
  var n = 0;
  for (final r in rows) {
    if (repeatableKindOf(r) == null) continue;
    final t = normalizeSuggestionText(r['input_text'] as String? ?? '');
    if (t == null || suggestionKey(t) != want) continue;
    final at = DateTime.tryParse(r['occurred_at'] as String? ?? '');
    if (at == null || at.isBefore(from)) continue;
    if (since != null && at.isBefore(since)) continue;
    n++;
  }
  return n >= FavoriteRules.repeats ? f : null;
}

/// 방금 저장한 간편 입력 [f] 가 30일 안에 세 번째(같은 종류·분류·메모·금액)면 후보.
Favorite? quickFavoriteCandidate(
  Iterable<(Favorite, DateTime)> log,
  Favorite f, {
  required DateTime now,
  DateTime? since,
  Set<String> skip = const {},
}) {
  if (skip.contains(f.key)) return null;
  final from = now.subtract(FavoriteRules.window);
  var n = 0;
  for (final (e, at) in log) {
    if (e.key != f.key || at.isBefore(from)) continue;
    if (since != null && at.isBefore(since)) continue;
    n++;
  }
  return n >= FavoriteRules.repeats ? f : null;
}

/// 즐겨찾기·물어본 것·간편 입력 기록 — 기기에만 둔다(기기 기록 모두 지우기가 지운다).
class FavoritesStore {
  const FavoritesStore();

  static const favoritesKey = 'suggest.favorites';
  static const offeredKey = 'suggest.favorites.offered';
  static const quickLogKey = 'suggest.favorites.quick_log';

  /// 물어본 열쇠·간편 입력 기록은 이만큼만 둔다.
  static const maxOffered = 300;
  static const maxQuickLog = 200;

  static const allKeys = [favoritesKey, offeredKey, quickLogKey];

  Future<List<Favorite>> favorites() async {
    final raw = (await SharedPreferences.getInstance()).getString(favoritesKey);
    if (raw == null) return const [];
    try {
      return [for (final j in jsonDecode(raw) as List) ?Favorite.fromJson(j)];
    } catch (_) {
      return const [];
    }
  }

  /// 끝에 더한다(이미 있으면 그대로). 물어본 것으로도 남긴다.
  Future<void> add(Favorite f) async {
    final list = [...await favorites()];
    if (!list.contains(f)) list.add(f);
    while (list.length > FavoriteRules.maxFavorites) {
      list.removeAt(0);
    }
    await _saveFavorites(list);
    await markOffered(f.key);
  }

  /// 즐겨찾기에서 뺀다. 다시 묻지는 않는다(물어본 것으로 남아 있다).
  Future<void> remove(String key) async {
    final list = [
      for (final f in await favorites())
        if (f.key != key) f,
    ];
    await _saveFavorites(list);
  }

  Future<Set<String>> offered() async =>
      ((await SharedPreferences.getInstance()).getStringList(offeredKey) ??
              const [])
          .toSet();

  Future<void> markOffered(String key) async {
    final p = await SharedPreferences.getInstance();
    final list = [...?p.getStringList(offeredKey)]
      ..remove(key)
      ..add(key);
    await p.setStringList(
      offeredKey,
      list.length > maxOffered ? list.sublist(list.length - maxOffered) : list,
    );
  }

  /// 다시 묻지 않을 열쇠 — 즐겨찾기와 이미 물어본 것.
  Future<Set<String>> skipKeys() async => {
    for (final f in await favorites()) f.key,
    ...await offered(),
  };

  /// 간편 입력 한 건을 남긴다(30일 지난 것은 버린다). 메모·금액이 들어가므로 기기에만.
  Future<void> logQuick(Favorite f, DateTime at) async {
    final from = at.subtract(FavoriteRules.window);
    final kept = [
      for (final (e, t) in await quickLog())
        if (!t.isBefore(from)) (e, t),
      (f, at),
    ];
    final tail = kept.length > maxQuickLog
        ? kept.sublist(kept.length - maxQuickLog)
        : kept;
    await (await SharedPreferences.getInstance()).setString(
      quickLogKey,
      jsonEncode([
        for (final (e, t) in tail) {...e.toJson(), 'at': t.toIso8601String()},
      ]),
    );
  }

  Future<List<(Favorite, DateTime)>> quickLog() async {
    final raw = (await SharedPreferences.getInstance()).getString(quickLogKey);
    if (raw == null) return const [];
    try {
      final out = <(Favorite, DateTime)>[];
      for (final j in jsonDecode(raw) as List) {
        final f = Favorite.fromJson(j);
        final at = DateTime.tryParse('${(j as Map)['at']}');
        if (f != null && at != null) out.add((f, at));
      }
      return out;
    } catch (_) {
      return const [];
    }
  }

  /// 배운 것(물어본 것·간편 입력 기록)만 지운다. 즐겨찾기는 사용자가 고른 것이라 남긴다.
  Future<void> clearLearned() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(offeredKey);
    await p.remove(quickLogKey);
  }

  Future<void> _saveFavorites(List<Favorite> list) async =>
      (await SharedPreferences.getInstance()).setString(
        favoritesKey,
        jsonEncode([for (final f in list) f.toJson()]),
      );
}

/// 즐겨찾기 제안 학습 — 같은 입력을 30일 안에 세 번 저장하면 즐겨찾기로 둘지 한 번 묻는다.
///
/// 초기화는 배운 것(물어본 것·간편 입력 기록, 그 시각 이전 입력)만 지운다. 즐겨찾기는
/// 사용자가 직접 고른 것이라 남기고, 하나씩 '즐겨찾기에서 빼기'로 뺀다. 끄면 묻지 않고
/// 칩 줄에도 즐겨찾기를 띄우지 않는다(즐겨찾기는 지우지 않아 다시 켜면 돌아온다).
class FavoritesLearning extends LearningSource {
  const FavoritesLearning({
    this.store = const FavoritesStore(),
    this.onChanged,
  });

  static const sourceId = 'favorites';

  final FavoritesStore store;

  /// 켜기·끄기·초기화 뒤 — 칩 줄을 다시 그리게 한다.
  final void Function()? onChanged;

  @override
  String get id => sourceId;

  @override
  String title(AppLocalizations l) => l.learnFavoritesTitle;

  @override
  String description(AppLocalizations l) => l.learnFavoritesDesc;

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async => [
    for (final f in await store.favorites())
      LearnedFact(
        l.favoriteFact(favoriteLabel(l, f), josaEulReul(favoriteLabel(l, f))),
        icon: Icons.star_rounded,
      ),
  ];

  @override
  Future<void> setEnabled(bool on) async {
    await super.setEnabled(on);
    onChanged?.call();
  }

  @override
  Future<void> reset() async {
    await super.reset();
    await store.clearLearned();
    onChanged?.call();
  }
}
