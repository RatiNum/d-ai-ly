/// 백엔드 엔드포인트 상수.
///
/// 기본값은 배포된 Railway 백엔드(공개 URL이라 실기기·에뮬레이터·데스크톱 모두 동작).
/// 로컬 백엔드로 개발할 때는 빌드 시 override:
///   flutter run --dart-define=API_BASE=http://127.0.0.1:8000      (데스크톱)
///   flutter run --dart-define=API_BASE=http://10.0.2.2:8000       (안드로이드 에뮬)
class ApiConstants {
  ApiConstants._();

  static const String _prodBase =
      'https://d-ai-ly-production-826a.up.railway.app';
  static const String _override = String.fromEnvironment('API_BASE');

  /// 웹 사용자 테스트 빌드를 백엔드가 직접 내려줄 때(같은 주소) — 페이지 주소를 쓴다.
  static const bool _sameOrigin = bool.fromEnvironment('API_SAME_ORIGIN');

  static String get baseUrl => _override.isNotEmpty
      ? _override
      : _sameOrigin
      ? Uri.base.origin
      : _prodBase;

  /// 백엔드 BACKEND_API_KEY 와 동일한 값. 미설정(null)이면 x-api-key 미전송.
  /// 설정 시: --dart-define=API_KEY=... 권장(소스 커밋 방지).
  static const String _keyOverride = String.fromEnvironment('API_KEY');
  static String? get apiKey => _keyOverride.isEmpty ? null : _keyOverride;

  static const String parse = '/parse';
  static const String coachDecompose = '/coach/decompose';
  static const String coachReschedule = '/coach/reschedule';
  static const String nudgeCheck = '/nudge/check';
  static const String nudgeGenerate = '/nudge/generate';
  static const String ocrParse = '/ocr/parse';
  static const String ocrParseSchedule = '/ocr/parse_schedule';
  static const String chatParse = '/chat/parse';
  static const String insightsReport = '/insights/report';
  static const String insightsSync = '/insights/sync';
  static const String pushRegister = '/push/register';
}
