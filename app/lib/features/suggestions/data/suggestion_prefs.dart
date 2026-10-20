import 'package:shared_preferences/shared_preferences.dart';

import 'favorites.dart';
import 'time_patterns.dart';

/// 제안 기능이 기기 설정에 남긴 기록(즐겨찾기·물어본 것·간편 입력 기록·숨긴 시간대
/// 제안)을 지운다 — 설정 > 기기 기록 모두 지우기. 켜기·끄기 같은 설정은 남긴다.
Future<void> wipeSuggestionRecords(SharedPreferences prefs) async {
  for (final key in [TimePatternStore.prefsKey, ...FavoritesStore.allKeys]) {
    await prefs.remove(key);
  }
}
