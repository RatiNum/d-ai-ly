import 'package:shared_preferences/shared_preferences.dart';

/// 학습이 기기 설정에 남긴 기록(`learning.<id>.*` 중 켜기·끄기를 뺀 것) — 초기화 시각,
/// 거절·등록한 반복, 평소 길이로 채운 일정 등. 설정 > 기기 기록 모두 지우기가 지운다.
///
/// 기록을 다 지운 뒤에도 남아 있으면 새로 쌓은 기록(시연용 데이터 포함)이 옛 초기화 시각
/// 앞이라 학습에 쓰이지 않고, 거절했던 반복은 다시 묻지 않는다. 켜기·끄기는 설정이라 남긴다.
Future<void> wipeLearningRecords(SharedPreferences prefs) async {
  for (final key in prefs.getKeys().toList()) {
    if (key.startsWith('learning.') && !key.endsWith('.enabled')) {
      await prefs.remove(key);
    }
  }
}
