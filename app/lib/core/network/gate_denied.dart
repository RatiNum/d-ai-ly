import 'dart:convert' show jsonDecode;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// 서버 기능 게이트의 거부 사유 — backend/core/feature_gate.py 의 Deny.reason 과 1:1.
enum GateReason { featureLocked, limitDaily, limitMonthly }

/// 402 + `{"error_code":"GATE_DENIED", reason, remaining, resets_at}` 의 파싱 결과.
///
/// 이 앱에서 게이트 거부는 **에러가 아니라 안내**다 — 상한 초과는 "지금은 못 하지만
/// 내일은 된다"이고 기능 잠금은 "요금제를 올리면 된다"라, 일반 오류 문구로 뭉개면
/// 사용자는 왜 막혔는지도, 언제 풀리는지도 모른다. 판정은 이 한 곳에서만 한다
/// (architecture_test 가 단일 정의를 고정) — isBackendUnreachable 과 같은 이유로
/// 인터셉터에서 예외를 갈아끼우지 않고, 각 catch 지점이 이 함수를 1줄 부른다.
@immutable
class GateDenied {
  const GateDenied({required this.reason, this.remaining = 0, this.resetsAt});

  final GateReason reason;
  final int remaining;

  /// 초기화 시각(UTC). feature_locked 면 null — 기다려도 안 풀린다.
  final DateTime? resetsAt;

  /// 402 GATE_DENIED 일 때만 non-null. 그 외 예외는 건드리지 않는다.
  ///
  /// FastAPI 의 HTTPException(detail=...) 은 본문을 `{"detail": {...}}` 로 한 겹
  /// 감싸므로 중첩을 기본으로 하되, 평면 형태도 받는다.
  static GateDenied? tryParse(DioException e) {
    if (e.type != DioExceptionType.badResponse) return null;
    if (e.response?.statusCode != 402) return null;
    Object? body = e.response?.data;
    if (body is String) {
      try {
        body = jsonDecode(body);
      } catch (_) {
        return null;
      }
    }
    if (body is! Map) return null;
    final detail = body['detail'];
    final payload = detail is Map ? detail : body;
    if (payload['error_code'] != 'GATE_DENIED') return null;
    final reason = switch (payload['reason']) {
      'feature_locked' => GateReason.featureLocked,
      'limit_daily' => GateReason.limitDaily,
      'limit_monthly' => GateReason.limitMonthly,
      _ => null,
    };
    if (reason == null) return null;
    final resets = payload['resets_at'];
    return GateDenied(
      reason: reason,
      remaining: (payload['remaining'] as num?)?.toInt() ?? 0,
      resetsAt: resets is String ? DateTime.tryParse(resets) : null,
    );
  }
}
