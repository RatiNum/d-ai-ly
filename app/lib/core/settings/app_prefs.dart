import 'package:shared_preferences/shared_preferences.dart';

/// SharedPreferences 래퍼: 테마 선택·온보딩 완료 여부 등 경량 설정.
class AppPrefs {
  static const _kTheme = 'theme_choice';
  static const _kPalette = 'theme_palette';
  static const _kOnboarded = 'onboarded';
  static const _kLanguage = 'language_choice';
  static const _kDraftPreview = 'draft_preview';
  static const _kInputSuggestions = 'input_suggestions';
  static const _kInsightsSync = 'insights_server_sync';
  static const _kInsightsSince = 'insights_server_sync_since';

  /// 앱 시작 전 한 번 받아 둔 인스턴스에서 바로 읽는다 — 첫 프레임 색을 맞추려고.
  static String? themeChoiceOf(SharedPreferences p) => p.getString(_kTheme);
  static String? themePaletteOf(SharedPreferences p) => p.getString(_kPalette);

  Future<String> themeChoice() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kTheme) ?? 'auto';
  }

  Future<void> setThemeChoice(String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kTheme, value);
  }

  /// 색 팔레트(ThemePalette.name). 저장한 적 없으면 기본 팔레트 'classic'.
  Future<String> themePalette() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kPalette) ?? 'classic';
  }

  Future<void> setThemePalette(String value) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kPalette, value);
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

  /// 입력바의 최근 입력 제안(기본 on). 기기 기록만으로 계산하고 밖으로 나가지 않는다.
  Future<bool> inputSuggestions() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kInputSuggestions) ?? true;
  }

  Future<void> setInputSuggestions(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kInputSuggestions, value);
  }

  /// 상호작용 기록의 **서버 동기화 동의** (기본 off).
  ///
  /// 기록 자체는 기기 안에 쌓이고, 이 값이 true 일 때만 서버로 보낸다. 기본을 off
  /// 로 두는 것은 타협이 아니라 이 앱의 전제다 — 개인 데이터는 기기 안에만 두고,
  /// 서버로 나가는 것은 사용자가 명시적으로 켰을 때뿐이다.
  ///
  /// (설정 > 동기화 토글이 이 값을 기록한다. 업로더(insights_uploader.dart)는
  /// 동의 시각 이후 기록의 추출 메타데이터만 보내고 원문은 보내지 않는다.
  /// 끄면 서버 사본 삭제를 요청한다.)
  Future<bool> insightsServerSync() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kInsightsSync) ?? false;
  }

  Future<void> setInsightsServerSync(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kInsightsSync, value);
    // 동의 시각 — 업로더는 이 시각 이후의 기록만 보낸다(켜는 순간 과거 기록이
    // 한꺼번에 올라가지 않게). 끄면 지운다. 다시 켜면 그 시각부터 새로 센다.
    if (value) {
      await p.setString(
        _kInsightsSince,
        DateTime.now().toUtc().toIso8601String(),
      );
    } else {
      await p.remove(_kInsightsSince);
    }
  }

  /// 동의한 시각(UTC ISO). 동의하지 않았으면 null.
  Future<String?> insightsSyncSince() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kInsightsSince);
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

  /// 간편 입력에 보이는 분류 열쇠(순서대로). [kind] 는 'expense' | 'income'.
  /// 저장한 적 없으면 null(기본 목록).
  Future<List<String>?> quickCategories(String kind) async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList('quick_${kind}_categories');
  }

  Future<void> setQuickCategories(String kind, List<String> ids) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList('quick_${kind}_categories', ids);
  }

  /// 기본 목록으로 — 저장값을 지워 다음 버전의 기본 목록도 따라가게 한다.
  Future<void> clearQuickCategories(String kind) async {
    final p = await SharedPreferences.getInstance();
    await p.remove('quick_${kind}_categories');
  }
}
