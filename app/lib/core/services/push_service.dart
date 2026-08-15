import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';

import '../../firebase_options.dart';
import '../constants/api_constants.dart';
import '../network/dio_factory.dart';
import 'notification_service.dart';

/// FCM 초기화(best-effort): 토큰 발급 → 백엔드 `/push/register` 등록,
/// 포그라운드 수신 → 로컬 알림 표시(트레이 자동 표시는 백그라운드 전용이라 직접 노출).
/// Firebase 미구성·미지원 플랫폼에서는 조용히 건너뛴다.
class PushService {
  PushService._();

  static bool _inited = false;

  static Future<void> init() async {
    if (_inited) return;
    _inited = true;
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) return;
    try {
      // 옵션을 코드로 넘긴다 — iOS 는 GoogleService-Info.plist 를 **앱 번들**에서
      // 읽는데, 번들에 넣으려면 Xcode 에서 타깃에 추가해야 한다(macOS 필요).
      // 옵션을 직접 주면 번들에 plist 가 없어도 초기화된다(FlutterFire 공식 경로).
      // Android 는 google-services 플러그인이 어차피 같은 값을 쓰므로 동작 불변.
      await Firebase.initializeApp(
        options: DefaultFirebaseOptions.currentPlatform,
      );
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(); // 이미 허용된 경우 no-op
      final token = await messaging.getToken();
      if (token != null) {
        debugPrint('FCM token: $token');
        try {
          await buildDio().post(
            ApiConstants.pushRegister,
            data: {'token': token},
          );
          debugPrint('FCM token registered to backend');
        } catch (e) {
          debugPrint('FCM register skipped: $e');
        }
      }
      FirebaseMessaging.onMessage.listen((m) {
        final n = m.notification;
        if (n == null) return;
        NotificationService.showNudge(
          id: m.hashCode & 0x7fffffff,
          message: [
            n.title,
            n.body,
          ].whereType<String>().where((s) => s.isNotEmpty).join(' · '),
        );
      });
    } catch (e) {
      debugPrint('FCM init skipped: $e');
    }
  }
}
