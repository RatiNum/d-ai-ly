// 이 파일은 자동 생성됩니다 — 직접 고치지 마세요.
//   생성: python tool/gen_firebase_options.py
//   검사: python tool/gen_firebase_options.py --check
//
// 출처: android/app/google-services.json · ios/Runner/GoogleService-Info.plist
//
// iOS 에서 plist 를 앱 번들에 넣으려면 Xcode 에서 타깃에 추가해야 하는데, 그건
// macOS 가 있어야 한다. 값을 코드로 넘기면 번들에 plist 가 없어도 초기화된다
// (FlutterFire 공식 경로). test/firebase_options_test.dart 가 원본과의 일치를 고정한다.
//
// 담긴 값은 비밀이 아니다 — Firebase apiKey/appId 는 프로젝트 식별자이고 실제
// 보호는 보안 규칙·App Check 가 한다.
// ignore_for_file: lines_longer_than_80_chars

import 'dart:io' show Platform;

import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart' show kIsWeb;

class DefaultFirebaseOptions {
  DefaultFirebaseOptions._();

  /// 현재 플랫폼용 옵션. 설정하지 않은 플랫폼은 던진다 — 조용히 잘못된 프로젝트로
  /// 붙는 것보다 즉시 실패하는 편이 낫다(호출부가 android/iOS/macOS 로 이미 제한한다).
  ///
  /// macOS 는 iOS 앱 설정을 그대로 쓴다 — FlutterFire 의 공식 경로다(macOS 앱은
  /// Firebase 콘솔의 iOS 앱으로 등록하며, 번들 ID 가 같아야 한다: com.ratinum.daily.
  /// macos/Runner/Configs/AppInfo.xcconfig 가 그 값을 고정한다).
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      throw UnsupportedError('웹용 Firebase 설정이 없습니다.');
    }
    if (Platform.isAndroid) return android;
    if (Platform.isIOS || Platform.isMacOS) return ios;
    throw UnsupportedError(
      '${Platform.operatingSystem} 용 Firebase 설정이 없습니다.',
    );
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyBTC0XVkO80gO3s9UUtDMbRlkEyFopTzVw',
    appId: '1:443125920460:android:d55b70538d552625240869',
    messagingSenderId: '443125920460',
    projectId: 'gen-lang-client-0301722218',
    storageBucket: 'gen-lang-client-0301722218.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyBVTAEvRco05q0EV4P3NNkYK_pQQQssk7E',
    appId: '1:443125920460:ios:511379bde45caa50240869',
    messagingSenderId: '443125920460',
    projectId: 'gen-lang-client-0301722218',
    storageBucket: 'gen-lang-client-0301722218.firebasestorage.app',
    iosBundleId: 'com.ratinum.daily',
  );
}
