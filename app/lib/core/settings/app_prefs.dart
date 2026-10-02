import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences 래퍼: 테마 선택·온보딩 완료 여부 등 경량 설정.
class AppPrefs {
  static const _kTheme = 'theme_choice';
  static const _kOnboarded = 'onboarded';
  static const _kLanguage = 'language_choice';
  static const _kDraftPreview = 'draft_preview';
  static const _kInsightsSync = 'insights_server_sync';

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

  /// 상호작용 기록의 **서버 동기화 동의** (기본 off).
  ///
  /// 기록 자체는 기기 안에 쌓이고, 이 값이 true 일 때만 서버로 보낸다. 기본을 off
  /// 로 두는 것은 타협이 아니라 이 앱의 전제다 — 개인 데이터는 기기 안에만 두고,
  /// 서버로 나가는 것은 사용자가 명시적으로 켰을 때뿐이다.
  ///
  /// (설정 > 동기화 토글이 이 값을 기록한다. 전송 경로는 아직 없어
  /// interaction_repository 는 항상 'local_only' 를 쓴다 — 'pending' 을 미리 쌓으면
  /// 업로더가 생기는 순간 동의 **이전** 데이터까지 한꺼번에 올라간다. 업로더를
  /// 붙일 때 "동의 시각 이후 기록만" 을 이 값과 함께 배선할 것. 그전까지 기기
  /// 밖으로 나가는 것은 없다.)
  Future<bool> insightsServerSync() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kInsightsSync) ?? false;
  }

  Future<void> setInsightsServerSync(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kInsightsSync, value);
  }

  Future<String> languageChoice() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kLanguage) ?? 'ko';
  }

  Future<void> setLanguageChoice(String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kLanguage, value);
  }

  /// 탭별 화면 뷰('calendar' → month·week·threeDay·list, 'expenses' → list·calendar·
  /// category·weekly). 저장 안 했으면 null(각 탭 기본값).
  Future<String?> viewChoice(String tab) async {
    final p = await SharedPreferences.getInstance();
    return p.getString('view_$tab');
  }

  Future<void> setViewChoice(String tab, String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString('view_$tab', value);
  }
}
