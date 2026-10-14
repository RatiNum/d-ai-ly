import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../platform/platform_caps.dart';

/// 앱 잠금(생체인증) 설정 저장 + 인증 래퍼.
class AppLockService {
  static const _kEnabled = 'app_lock_enabled';

  /// local_auth 가 동작하는 플랫폼(Android·iOS·macOS Touch ID)에서만 기능을 보인다.
  static bool get supported => PlatformCaps.appLock;

  /// [supported] 의 인스턴스 판정 — 잠금 게이트 테스트가 바꿔 끼운다.
  bool get isSupported => supported;

  Future<bool> isEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kEnabled) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, value);
    // 설정 화면을 건드리지 않고 토글 ↔ 캡처 방지를 여기서 동기화 —
    // 잠금 상태 변경의 단일 진입점이 서비스이기 때문.
    await setSecureFlag(value);
  }

  static const _secureChannel = MethodChannel('daily/secure');

  /// 화면 보호 동기화 — 잠금이 켜진 동안만 활성화한다.
  ///
  /// **플랫폼별 보호 수준이 다르다(같다고 말하면 거짓이다).**
  /// - Android: `FLAG_SECURE` — 스크린샷·화면 녹화·최근 앱 미리보기를 모두 차단.
  /// - iOS: 해당 API 가 없다. 앱 전환기 미리보기와 화면 녹화·미러링만 블러로
  ///   가리고, **스크린샷 자체는 막지 못한다**(AppDelegate 주석 참조).
  /// - macOS: `NSWindow.sharingType = .none` — 화면 공유·녹화·스크린샷 API 에서
  ///   창 내용이 비워진다(macos/Runner/AppDelegate.swift). 물리적 촬영은 어디서도
  ///   못 막는다.
  /// - Windows: `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)` — 화면 캡처·녹화·
  ///   공유에서 창이 빠진다(Windows 10 2004 이상, windows/runner/daily_channels.cpp).
  ///
  /// 캡처 방지는 부가 방어라 채널 실패도 잠금 동작에 영향 없이 무해해야 한다.
  Future<void> setSecureFlag(bool value) async {
    if (!supported) return;
    try {
      await _secureChannel.invokeMethod<void>('setSecure', value);
    } catch (e) {
      // MissingPluginException·PlatformException 등 — 잠금 자체와 무관하므로 삼킨다.
      debugPrint('setSecureFlag error: $e');
    }
  }

  /// 생체인증 또는 기기 PIN/패턴으로 본인 확인.
  /// 잠금 수단이 아예 없는 기기(미지원·미등록)에선 게이트가 무의미하므로,
  /// 그런 예외는 실패가 아닌 '통과'로 처리해 사용자가 앱에 갇히지 않게 한다.
  Future<bool> authenticate(String reason) async {
    if (!supported) return true;
    final auth = LocalAuthentication();
    try {
      final hasBiometrics = await auth.canCheckBiometrics;
      final deviceSupported = await auth.isDeviceSupported();
      if (!hasBiometrics && !deviceSupported) return true;
      return await auth.authenticate(
        localizedReason: reason,
        options: const AuthenticationOptions(
          biometricOnly: false, // 기기 PIN/패턴 폴백 허용
          stickyAuth: true, // 인증 중 앱 전환 후 복귀해도 프롬프트 유지
        ),
      );
    } on PlatformException catch (e) {
      debugPrint('app lock auth error: ${e.code}');
      // '잠금 수단이 아예 없는 기기'만 통과. 그 외(LockedOut·auth_in_progress 등)를
      // 통과 처리하면 인증 0회로 잠금 해제/비활성화가 가능해진다(보안 결함).
      const passCodes = {'NotAvailable', 'NotEnrolled', 'PasscodeNotSet'};
      return passCodes.contains(e.code);
    }
  }
}
