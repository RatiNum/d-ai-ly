/// 백엔드 엔드포인트 상수.
///
/// 안드로이드 에뮬레이터에서 호스트의 localhost 는 10.0.2.2 로 접근한다.
/// 실기기·배포 시 [baseUrl] 을 Railway 도메인으로 교체한다.
class ApiConstants {
  ApiConstants._();

  static const String baseUrl = 'http://10.0.2.2:8000';
  // static const String baseUrl = 'https://xxxx.railway.app';

  /// 백엔드 BACKEND_API_KEY 와 동일한 값. null 이면 x-api-key 헤더를 보내지 않는다.
  static const String? apiKey = null;

  static const String parse = '/parse';
  static const String coachDecompose = '/coach/decompose';
  static const String coachReschedule = '/coach/reschedule';
  static const String nudgeCheck = '/nudge/check';
  static const String nudgeGenerate = '/nudge/generate';
  static const String ocrParse = '/ocr/parse';
}
