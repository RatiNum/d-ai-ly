import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences 래퍼: 테마 선택·온보딩 완료 여부 등 경량 설정.
class AppPrefs {
  static const _kTheme = 'theme_choice';
  static const _kOnboarded = 'onboarded';

  Future<String> themeChoice() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kTheme) ?? 'auto';
  }

  Future<void> setThemeChoice(String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kTheme, value);
  }

  Future<bool> isOnboarded() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kOnboarded) ?? false;
  }

  Future<void> setOnboarded([bool value = true]) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kOnboarded, value);
  }
}
