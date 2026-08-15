import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences 래퍼: 테마 선택·온보딩 완료 여부 등 경량 설정.
class AppPrefs {
  static const _kTheme = 'theme_choice';
  static const _kOnboarded = 'onboarded';
  static const _kLanguage = 'language_choice';
  static const _kDraftPreview = 'draft_preview';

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

  /// 온디바이스 '선행 초안' 사용 여부(기본 off).
  ///
  /// 켜면 온라인 제출 때 백엔드 호출과 **동시에** 온디바이스 모델을 돌려, 먼저 도착한
  /// 쪽이 온디바이스면 확정 전 초안을 보여 준다(DB 에는 쓰지 않는다). 기본값을 off 로
  /// 두는 이유는 실기기 추론 지연을 아직 측정하지 못했기 때문이다 — 모델이 백엔드
  /// (실측 632ms)보다 느리면 초안은 화면에 뜨지도 않고 배터리만 쓴다.
  Future<bool> draftPreview() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kDraftPreview) ?? false;
  }

  Future<void> setDraftPreview(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kDraftPreview, value);
  }

  Future<String> languageChoice() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kLanguage) ?? 'ko';
  }

  Future<void> setLanguageChoice(String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kLanguage, value);
  }
}
