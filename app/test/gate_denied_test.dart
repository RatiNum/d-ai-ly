// 서버 게이트 거부(402 GATE_DENIED) 파싱 — 에러가 아니라 안내로 다루기 위한 첫 관문.
//
// FastAPI 는 HTTPException(detail=...) 을 {"detail": {...}} 로 한 겹 감싼다. 백엔드
// README 예시도 중첩형이라 중첩을 기본으로 하고 평면도 받는다. 402 라도 GATE_DENIED
// 가 아니면(다른 결제 오류) 건드리지 않는다 — 넓게 잡으면 게이트 문구가 엉뚱한
// 실패를 덮는다.
import 'package:daily_app/core/network/gate_denied.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

DioException _resp(int status, Object? data, {DioExceptionType? type}) {
  final req = RequestOptions(path: '/parse');
  return DioException(
    requestOptions: req,
    type: type ?? DioExceptionType.badResponse,
    response: Response(requestOptions: req, statusCode: status, data: data),
  );
}

void main() {
  const payload = {
    'error_code': 'GATE_DENIED',
    'reason': 'limit_daily',
    'remaining': 0,
    'resets_at': '2026-08-16T00:00:00+00:00',
  };

  test('중첩 본문({"detail": {...}}) — FastAPI 기본 형태', () {
    final g = GateDenied.tryParse(_resp(402, {'detail': payload}))!;
    expect(g.reason, GateReason.limitDaily);
    expect(g.remaining, 0);
    expect(g.resetsAt, DateTime.utc(2026, 8, 16));
  });

  test('평면 본문도 받는다', () {
    expect(
      GateDenied.tryParse(_resp(402, payload))?.reason,
      GateReason.limitDaily,
    );
  });

  test('문자열 본문(JSON 미디코드)도 파싱한다', () {
    final g = GateDenied.tryParse(
      _resp(
        402,
        '{"detail":{"error_code":"GATE_DENIED","reason":"feature_locked","remaining":0,"resets_at":null}}',
      ),
    )!;
    expect(g.reason, GateReason.featureLocked);
    expect(g.resetsAt, isNull, reason: '기능 잠금은 기다려도 안 풀린다');
  });

  test('402 라도 GATE_DENIED 가 아니면 null — 다른 결제 오류를 게이트로 위장하지 않는다', () {
    expect(
      GateDenied.tryParse(_resp(402, {'detail': 'Payment Required'})),
      isNull,
    );
    expect(
      GateDenied.tryParse(
        _resp(402, {
          'detail': {'error_code': 'OTHER'},
        }),
      ),
      isNull,
    );
  });

  test('402 가 아니거나 응답이 아니면 null', () {
    expect(GateDenied.tryParse(_resp(500, {'detail': payload})), isNull);
    expect(GateDenied.tryParse(_resp(401, {'detail': payload})), isNull);
    expect(
      GateDenied.tryParse(
        _resp(402, payload, type: DioExceptionType.connectionTimeout),
      ),
      isNull,
    );
  });

  test('알 수 없는 reason 은 null — 서버가 새 사유를 추가해도 앱은 조용히 일반 오류로', () {
    expect(
      GateDenied.tryParse(
        _resp(402, {
          'detail': {...payload, 'reason': 'limit_weekly'},
        }),
      ),
      isNull,
    );
  });
}
