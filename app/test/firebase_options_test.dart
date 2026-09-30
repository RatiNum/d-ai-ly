// firebase_options.dart ↔ Firebase 설정 파일 동기화 고정.
//
// iOS 는 GoogleService-Info.plist 를 **앱 번들**에서 읽는데, 번들에 넣으려면 Xcode
// 타깃에 추가해야 한다(macOS 필요). 그래서 옵션을 코드로 넘기는 경로를 쓴다.
// 그 대가로 **설정 파일과 Dart 파일이 갈라질 수 있고**, 갈라져도 빌드는 통과한다.
// 잘못된 프로젝트로 붙으면 토큰은 발급되는데 푸시만 조용히 안 온다 — 최악의 실패
// 방식이라 여기서 못을 박는다.
//
// 재생성: python tool/gen_firebase_options.py
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/firebase_options.dart';
import 'package:flutter_test/flutter_test.dart';

/// plist 의 `<key>NAME</key><string>VALUE</string>` 한 쌍을 읽는다.
String? _plistString(String plist, String key) => RegExp(
  '<key>$key</key>\\s*<string>(.*?)</string>',
  dotAll: true,
).firstMatch(plist)?.group(1);

void main() {
  final plist = File('ios/Runner/GoogleService-Info.plist').readAsStringSync();
  final json =
      jsonDecode(File('android/app/google-services.json').readAsStringSync())
          as Map<String, dynamic>;
  final info = json['project_info'] as Map<String, dynamic>;
  final client = (json['client'] as List).single as Map<String, dynamic>;

  test('iOS 옵션이 GoogleService-Info.plist 와 일치한다', () {
    expect(DefaultFirebaseOptions.ios.apiKey, _plistString(plist, 'API_KEY'));
    expect(
      DefaultFirebaseOptions.ios.appId,
      _plistString(plist, 'GOOGLE_APP_ID'),
    );
    expect(
      DefaultFirebaseOptions.ios.messagingSenderId,
      _plistString(plist, 'GCM_SENDER_ID'),
    );
    expect(
      DefaultFirebaseOptions.ios.projectId,
      _plistString(plist, 'PROJECT_ID'),
    );
    expect(
      DefaultFirebaseOptions.ios.iosBundleId,
      _plistString(plist, 'BUNDLE_ID'),
    );
  });

  test('Android 옵션이 google-services.json 과 일치한다', () {
    expect(
      DefaultFirebaseOptions.android.apiKey,
      ((client['api_key'] as List).first as Map)['current_key'],
    );
    expect(
      DefaultFirebaseOptions.android.appId,
      (client['client_info'] as Map)['mobilesdk_app_id'],
    );
    expect(
      DefaultFirebaseOptions.android.messagingSenderId,
      info['project_number'],
    );
    expect(DefaultFirebaseOptions.android.projectId, info['project_id']);
  });

  test('두 플랫폼이 같은 Firebase 프로젝트를 가리킨다', () {
    // 서로 다른 프로젝트를 보고 있으면 한쪽 푸시가 영영 도달하지 않는다.
    expect(
      DefaultFirebaseOptions.ios.projectId,
      DefaultFirebaseOptions.android.projectId,
    );
    expect(
      DefaultFirebaseOptions.ios.messagingSenderId,
      DefaultFirebaseOptions.android.messagingSenderId,
    );
  });

  test('iOS 번들 ID 가 Xcode 프로젝트와 일치한다', () {
    // Firebase 콘솔에 등록한 번들 ID 와 앱의 실제 번들 ID 가 다르면 토큰은
    // 발급되는데 발송이 도달하지 않는다(에러 없이 조용히 실패).
    final pbxproj = File(
      'ios/Runner.xcodeproj/project.pbxproj',
    ).readAsStringSync();
    expect(
      pbxproj.contains(
        'PRODUCT_BUNDLE_IDENTIFIER = ${DefaultFirebaseOptions.ios.iosBundleId};',
      ),
      isTrue,
    );
  });
}
