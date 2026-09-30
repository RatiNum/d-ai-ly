import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart';

import '../network/dio_factory.dart';

/// 입력창 포커스 시 백엔드를 미리 깨우는 프리웜(best-effort).
///
/// 콜드 E2E(~2.6초)의 대부분은 Railway 컨테이너 웨이크업 + 최초 TLS 연결
/// 비용이므로, 사용자가 문장을 입력하는 몇 초 동안 `/health` 핑으로 미리
/// 치러 첫 제출을 웜급으로 만든다. LLM 토큰 비용 0, 실패해도 무해.
class PrewarmService {
  PrewarmService._();

  static DateTime? _last;
  static const _cooldown = Duration(minutes: 3);

  /// 디바운스된 프리웜 핑. 입력창 포커스 등에서 호출.
  static void ping() {
    final now = DateTime.now();
    if (_last != null && now.difference(_last!) < _cooldown) return;
    _last = now;
    unawaited(
      buildDio()
          .get<void>('/health')
          .then((_) => debugPrint('prewarm: /health ok'))
          .catchError((Object e) {
            debugPrint('prewarm skipped: $e');
          }),
    );
  }
}
