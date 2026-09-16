# -*- coding: utf-8 -*-
"""gen_firebase_options.py — Firebase 설정 파일 → lib/firebase_options.dart 생성.

■ 왜 이 파일이 필요한가

iOS 에서 `Firebase.initializeApp()` 은 **앱 번들 안의** GoogleService-Info.plist 를
읽는다. 그런데 plist 를 번들에 넣으려면 Xcode 에서 타깃에 추가해야 하고(파일을
디렉터리에 두는 것만으로는 들어가지 않는다), 그건 macOS 가 있어야 한다.

대신 `Firebase.initializeApp(options: ...)` 로 값을 코드에서 넘기면 번들에 plist 가
없어도 초기화된다 — FlutterFire 가 쓰는 공식 경로다. 이 스크립트는 이미 저장소에
있는 설정 파일 두 개에서 그 값을 뽑아 Dart 파일로 굳힌다.

  python tool/gen_firebase_options.py           # 생성/갱신
  python tool/gen_firebase_options.py --check   # 설정 파일과 어긋났는지만 검사

■ 여기 담기는 값은 비밀이 아니다

Firebase 의 apiKey/appId 는 **프로젝트 식별자**이지 인증 비밀이 아니다(공식 문서
입장). 실제 보호는 보안 규칙·App Check 가 한다. 어차피 같은 값이 google-services.json
과 GoogleService-Info.plist 로 이미 저장소에 있으므로 새로 노출되는 것은 없다.
"""
import json
import os
import plistlib
import sys

HERE = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PLIST = os.path.join(HERE, "ios", "Runner", "GoogleService-Info.plist")
JSON = os.path.join(HERE, "android", "app", "google-services.json")
OUT = os.path.join(HERE, "lib", "firebase_options.dart")

HEADER = """// 이 파일은 자동 생성됩니다 — 직접 고치지 마세요.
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
"""


def dart_options(name, *, api_key, app_id, sender_id, project_id, storage, bundle_id=None):
    lines = [
        f"\n  static const FirebaseOptions {name} = FirebaseOptions(",
        f"    apiKey: '{api_key}',",
        f"    appId: '{app_id}',",
        f"    messagingSenderId: '{sender_id}',",
        f"    projectId: '{project_id}',",
        f"    storageBucket: '{storage}',",
    ]
    if bundle_id:
        lines.append(f"    iosBundleId: '{bundle_id}',")
    lines.append("  );")
    return "\n".join(lines) + "\n"


def build():
    with open(PLIST, "rb") as f:
        ios = plistlib.load(f)
    with open(JSON, encoding="utf-8") as f:
        android = json.load(f)

    info = android["project_info"]
    clients = android["client"]
    if len(clients) != 1:
        raise SystemExit(f"google-services.json 클라이언트가 {len(clients)}개입니다 — 확인 필요")
    client = clients[0]

    # 두 파일이 같은 Firebase 프로젝트를 가리키는지 먼저 확인한다.
    if info["project_id"] != ios["PROJECT_ID"]:
        raise SystemExit(
            f"프로젝트 불일치: android={info['project_id']} ios={ios['PROJECT_ID']}"
        )
    if info["project_number"] != ios["GCM_SENDER_ID"]:
        raise SystemExit("발신자 ID 불일치 — 서로 다른 프로젝트의 설정입니다")

    body = HEADER
    body += dart_options(
        "android",
        api_key=client["api_key"][0]["current_key"],
        app_id=client["client_info"]["mobilesdk_app_id"],
        sender_id=info["project_number"],
        project_id=info["project_id"],
        storage=info["storage_bucket"],
    )
    body += dart_options(
        "ios",
        api_key=ios["API_KEY"],
        app_id=ios["GOOGLE_APP_ID"],
        sender_id=ios["GCM_SENDER_ID"],
        project_id=ios["PROJECT_ID"],
        storage=ios["STORAGE_BUCKET"],
        bundle_id=ios["BUNDLE_ID"],
    )
    body += "}\n"
    return body


def main():
    generated = build()
    check = "--check" in sys.argv
    current = None
    if os.path.exists(OUT):
        with open(OUT, encoding="utf-8") as f:
            current = f.read()
    if check:
        if current != generated:
            print("❌ firebase_options.dart 가 설정 파일과 어긋났습니다.")
            print("   python tool/gen_firebase_options.py 로 다시 생성하세요.")
            return 1
        print("OK: firebase_options.dart 최신")
        return 0
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(generated)
    print(f"생성: {os.path.relpath(OUT, HERE)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
