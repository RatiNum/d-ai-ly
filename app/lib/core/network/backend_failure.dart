import 'dart:io' show SocketException;

import 'package:dio/dio.dart';

/// 백엔드에 '닿지 못한' 실패인가 — 온디바이스로 강등할지 판정한다.
///
/// 강등 대상은 사용자가 손쓸 수 없는 서버·망 사정뿐이다: 연결/타임아웃(Railway
/// 콜드 웨이크업 포함), 5xx, 인증서(캡티브 포털), 429(한도 소진).
/// 401·403·400 은 키·계약이 틀린 설정 오류라 조용히 강등하면 원인이 묻히므로
/// 그대로 에러로 노출한다.
///
/// 위치가 core/network 인 이유: 이 분류는 네트워크 계층의 정책이지 특정 위젯의
/// 것이 아니다. BottomInputBar 의 static 으로 있던 동안은 다른 백엔드 호출부
/// (OCR·coach)가 재사용하려면 위젯을 임포트해야 했다.
bool isBackendUnreachable(DioException e) {
  switch (e.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.connectionError:
    case DioExceptionType.badCertificate:
      return true;
    case DioExceptionType.badResponse:
      final code = e.response?.statusCode ?? 0;
      return code >= 500 || code == 429;
    case DioExceptionType.cancel:
      return false;
    case DioExceptionType.unknown:
      // Dio 가 분류하지 못한 것 중 소켓 계열만 망 문제로 본다(그 외는 실버그).
      return e.error is SocketException;
  }
}
