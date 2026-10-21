import 'package:shared_preferences/shared_preferences.dart';

/// 최근 검색어 — 이 기기에만, 최근 것부터 [max] 개. '기기 기록 모두 지우기'가 지운다.
class RecentSearchStore {
  const RecentSearchStore();

  static const prefsKey = 'search_recent';
  static const max = 5;

  Future<List<String>> load() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(prefsKey) ?? const [];
  }

  /// 맨 앞에 넣는다. 같은 말(앞뒤 공백·대소문자만 다른 것 포함)은 하나로 모은다.
  Future<List<String>> add(String query) async {
    final q = query.trim();
    final p = await SharedPreferences.getInstance();
    final list = p.getStringList(prefsKey) ?? const [];
    if (q.isEmpty) return list;
    final next = [
      q,
      ...list.where((s) => s.toLowerCase() != q.toLowerCase()),
    ].take(max).toList();
    await p.setStringList(prefsKey, next);
    return next;
  }

  Future<List<String>> remove(String query) async {
    final p = await SharedPreferences.getInstance();
    final next = [...?p.getStringList(prefsKey)]..remove(query);
    await p.setStringList(prefsKey, next);
    return next;
  }

  Future<void> clear() async {
    final p = await SharedPreferences.getInstance();
    await p.remove(prefsKey);
  }
}
