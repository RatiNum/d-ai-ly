// 온라인 실패 → 온디바이스 강등 판정.
//
// 이 분류가 좁으면 백엔드 장애 때 온디바이스 모델이 있는데도 에러만 뜨고,
// 넓으면 키·계약 오류(401/400)까지 조용히 삼켜 원인이 묻힌다. 경계를 고정한다.
import 'dart:io' show SocketException;

import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final req = RequestOptions(path: '/parse');

  DioException of(DioExceptionType type, {int? status, Object? error}) =>
      DioException(
        requestOptions: req,
        type: type,
        error: error,
        response: status == null
            ? null
            : Response(requestOptions: req, statusCode: status),
      );

  group('isBackendUnreachable — 온디바이스로 강등할 실패인가', () {
    test('연결·타임아웃 계열은 강등한다 (Railway 콜드 웨이크업 포함)', () {
      for (final t in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
        DioExceptionType.connectionError,
        DioExceptionType.badCertificate, // 캡티브 포털
      ]) {
        expect(BottomInputBar.isBackendUnreachable(of(t)), isTrue, reason: '$t');
      }
    });

    test('5xx·429 는 서버 사정이라 강등한다', () {
      for (final code in [500, 502, 503, 504, 429]) {
        expect(
          BottomInputBar.isBackendUnreachable(
            of(DioExceptionType.badResponse, status: code),
          ),
          isTrue,
          reason: '$code',
        );
      }
    });

    test('401·403·400·404 는 설정·계약 오류라 강등하지 않는다', () {
      // 조용히 온디바이스로 넘어가면 잘못된 API 키를 영영 눈치채지 못한다.
      for (final code in [400, 401, 403, 404]) {
        expect(
          BottomInputBar.isBackendUnreachable(
            of(DioExceptionType.badResponse, status: code),
          ),
          isFalse,
          reason: '$code',
        );
      }
    });

    test('unknown 은 소켓 계열만 강등한다', () {
      expect(
        BottomInputBar.isBackendUnreachable(
          of(DioExceptionType.unknown, error: const SocketException('down')),
        ),
        isTrue,
      );
      // 파싱 실패 등 코드 버그가 오프라인으로 위장되면 안 된다.
      expect(
        BottomInputBar.isBackendUnreachable(
          of(DioExceptionType.unknown, error: TypeError()),
        ),
        isFalse,
      );
    });

    test('취소는 사용자 의도라 강등하지 않는다', () {
      expect(
        BottomInputBar.isBackendUnreachable(of(DioExceptionType.cancel)),
        isFalse,
      );
    });
  });
}
