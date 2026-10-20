import 'package:shared_preferences/shared_preferences.dart';

import 'clipboard_suggest.dart';
import 'favorites.dart';
import 'time_patterns.dart';

/// 제안 기능이 기기 설정에 남긴 기록(즐겨찾기·물어본 것·간편 입력 기록·숨긴 시간대
/// 제안·마지막으로 물은 복사한 문장의 지문)을 지운다 — 설정 > 기기 기록 모두 지우기.
/// 켜기·끄기 같은 설정은 남긴다.
Future<void> wipeSuggestionRecords(SharedPreferences prefs) async {
  for (final key in [
    TimePatternStore.prefsKey,
    ...FavoritesStore.allKeys,
    ClipboardSuggestPrefs.offeredKey,
  ]) {
    await prefs.remove(key);
  }
}
