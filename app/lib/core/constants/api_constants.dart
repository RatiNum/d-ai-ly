import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;

/// 백엔드 엔드포인트 상수.
///
/// 안드로이드 에뮬레이터는 호스트 localhost 를 10.0.2.2 로 접근하고,
/// 데스크톱(Windows/Linux/macOS)은 127.0.0.1 로 접근한다.
/// 배포 시 [baseUrl] 을 Railway 도메인으로 교체한다.
class ApiConstants {
  ApiConstants._();

  static String get baseUrl {
    // static const String baseUrl = 'https://xxxx.railway.app'; // 배포 시
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return 'http://127.0.0.1:8000';
    }
    return 'http://10.0.2.2:8000';
  }

  /// 백엔드 BACKEND_API_KEY 와 동일한 값. null 이면 x-api-key 헤더를 보내지 않는다.
  static const String? apiKey = null;

  static const String parse = '/parse';
  static const String coachDecompose = '/coach/decompose';
  static const String coachReschedule = '/coach/reschedule';
  static const String nudgeCheck = '/nudge/check';
  static const String nudgeGenerate = '/nudge/generate';
  static const String ocrParse = '/ocr/parse';
}
