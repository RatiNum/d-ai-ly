import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform/platform_caps.dart';

/// iOS 전용 파일 저장 속성 조정.
///
/// **왜 필요한가** — 온디바이스 모델은 284MB 이고 `getApplicationSupportDirectory()`
/// 아래에 받는다. iOS 에서 Application Support 는 **기본적으로 iCloud·iTunes 백업
/// 대상**이라, 그대로 두면
///   ① 사용자 iCloud 용량 284MB 를 말없이 잡아먹고
///   ② Apple 의 iOS Data Storage Guidelines("다시 내려받을 수 있는 데이터는 백업하지
///      말 것") 위반이라 심사에서 거절 사유가 된다.
/// 모델은 GitHub 릴리스에서 언제든 다시 받을 수 있으므로 백업에서 제외하는 것이 맞다.
///
/// Android 에는 해당 개념이 없어 no-op 이다(그쪽은 android:allowBackup 과
/// 별개로 이 크기 파일이 문제되지 않는다).
class IosStorage {
  IosStorage._();

  static const _channel = MethodChannel('daily/storage');

  /// 해당 경로를 iCloud·iTunes 백업 대상에서 제외한다.
  ///
  /// 실패해도 예외를 던지지 않는다 — 백업 속성은 부가 사항이고, 이것 때문에 모델
  /// 다운로드 성공이 실패로 뒤집히면 곤란하다. 대신 진단 로그에는 남는다.
  static Future<void> excludeFromBackup(String path) async {
    if (!PlatformCaps.excludeFromBackup) return;
    try {
      await _channel.invokeMethod<void>('excludeFromBackup', path);
    } catch (e) {
      debugPrint('excludeFromBackup 실패(무해): $e');
    }
  }
}
