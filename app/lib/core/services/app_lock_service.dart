import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 앱 잠금(생체인증) 설정 저장 + 인증 래퍼.
class AppLockService {
  static const _kEnabled = 'app_lock_enabled';

  /// local_auth 는 모바일에서만 동작하므로 그 외 플랫폼에선 기능 자체를 숨긴다.
  static bool get supported => !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  Future<bool> isEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kEnabled) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, value);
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
      debugPrint('app lock auth unavailable: ${e.code}');
      return true;
    }
  }
}
