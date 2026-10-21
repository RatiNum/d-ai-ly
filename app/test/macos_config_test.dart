// macOS 설정 ↔ Dart/iOS 설정 교차 검증 (ios_config_test 의 macOS 판).
//
// macOS 도 iOS 처럼 설정이 코드와 갈라져도 빌드는 통과하고 실행에서야 터진다:
//   · 번들 ID 가 iOS 와 다르면 Firebase(iOS 설정 재사용)·Google 로그인이 거부된다
//   · Dart 가 부르는 메서드 채널 이름이 AppDelegate 와 다르면 MissingPlugin 으로
//     OCR·캡처 방지가 조용히 no-op 된다
//   · Podfile 의 LiteRT-LM 단계가 빠지면 온디바이스 모델 dlopen 이 실패해 규칙
//     파서로 조용히 떨어진다(실패가 아니라 정확도 저하라 늦게 발견된다)
// 실제 컴파일 검증은 CI 의 macOS `macos` 잡이 맡는다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String relative) {
  final file = File(relative);
  if (!file.existsSync()) {
    throw StateError('$relative 가 없습니다 (테스트는 app/ 에서 실행되어야 합니다)');
  }
  return file.readAsStringSync();
}

String? _plistString(String plist, String key) => RegExp(
  '<key>$key</key>\\s*<string>(.*?)</string>',
  dotAll: true,
).firstMatch(plist)?.group(1)?.trim();

bool _plistTrue(String plist, String key) =>
    RegExp('<key>$key</key>\\s*<true/>').hasMatch(plist);

String get macPlist => _read('macos/Runner/Info.plist');
String get iosPlist => _read('ios/Runner/Info.plist');
String get appInfo => _read('macos/Runner/Configs/AppInfo.xcconfig');
String get podfile => _read('macos/Podfile');
String get pbxproj => _read('macos/Runner.xcodeproj/project.pbxproj');
String get appDelegate => _read('macos/Runner/AppDelegate.swift');

void main() {
  test('번들 ID 가 iOS 와 같다 — Firebase iOS 설정·OAuth 클라이언트를 재사용한다', () {
    final iosId = RegExp(
      r'PRODUCT_BUNDLE_IDENTIFIER = ([\w.]+);',
    ).firstMatch(_read('ios/Runner.xcodeproj/project.pbxproj'))?.group(1);
    expect(iosId, isNotNull);
    expect(
      RegExp(
        r'^PRODUCT_BUNDLE_IDENTIFIER = ([\w.]+)$',
        multiLine: true,
      ).firstMatch(appInfo)?.group(1),
      iosId,
    );
    final options = _read('lib/firebase_options.dart');
    expect(
      options.contains('Platform.isIOS || Platform.isMacOS'),
      isTrue,
      reason: 'macOS 가 iOS Firebase 옵션으로 가지 않으면 초기화가 던진다',
    );
  });

  test('Google 로그인 배선이 iOS Info.plist 와 같다', () {
    expect(
      _plistString(macPlist, 'GIDClientID'),
      _plistString(iosPlist, 'GIDClientID'),
    );
    final scheme = RegExp(
      r'<string>(com\.googleusercontent\.apps\.[\w-]+)</string>',
    );
    expect(
      scheme.firstMatch(macPlist)?.group(1),
      scheme.firstMatch(iosPlist)?.group(1),
    );
  });

  test('Dart 가 부르는 메서드 채널이 AppDelegate 에 전부 있다', () {
    final dartChannels = <String>{};
    final pattern = RegExp(r"MethodChannel\('(daily/[\w_]+)'\)");
    for (final f in Directory(
      'lib',
    ).listSync(recursive: true).whereType<File>()) {
      if (!f.path.endsWith('.dart')) continue;
      for (final m in pattern.allMatches(f.readAsStringSync())) {
        dartChannels.add(m.group(1)!);
      }
    }
    expect(
      dartChannels,
      containsAll(['daily/secure', 'daily/vision_ocr']),
      reason: '전제 확인 — 채널 이름 표기가 바뀌었으면 정규식 갱신',
    );
    final swiftChannels = RegExp(
      r'name: "(daily/[\w_]+)"',
    ).allMatches(appDelegate).map((m) => m.group(1)!).toSet();
    // daily/storage 는 iOS 전용(iCloud 백업 제외) — macOS 는 PlatformCaps 가 막는다.
    expect(
      swiftChannels,
      containsAll(dartChannels.difference({'daily/storage'})),
    );
  });

  test('OCR 대체 경로 — Vision 한국어 요청과 정렬 로직이 있다', () {
    expect(appDelegate.contains('VNRecognizeTextRequest'), isTrue);
    expect(appDelegate.contains('"ko-KR"'), isTrue);
    final ocr = _read('lib/core/services/ocr_capture_service.dart');
    expect(
      ocr.contains("invokeMethod<String>(\n          'recognize'"),
      isTrue,
      reason: 'Dart 쪽 메서드 이름(recognize)',
    );
    expect(appDelegate.contains('call.method == "recognize"'), isTrue);
  });

  test('배포 타깃이 Podfile 과 Xcode 프로젝트에서 일치하고 13 이상이다', () {
    final podTarget = RegExp(
      r"platform :osx, '([\d.]+)'",
    ).firstMatch(podfile)?.group(1);
    expect(podTarget, isNotNull);
    final projectTargets = RegExp(
      r'MACOSX_DEPLOYMENT_TARGET = ([\d.]+);',
    ).allMatches(pbxproj).map((m) => m.group(1)!).toSet();
    expect(projectTargets, {podTarget});
    // Vision 한국어 인식(revision 3)이 macOS 13 부터다.
    expect(double.parse(podTarget!), greaterThanOrEqualTo(13.0));
  });

  test('Podfile 에 LiteRT-LM 가속기 프레임워크 번들 단계가 있다', () {
    expect(podfile.contains('[flutter_gemma] Setup LiteRT-LM macOS'), isTrue);
    for (final lib in [
      'GemmaModelConstraintProvider',
      'LiteRtMetalAccelerator',
      'LiteRtTopKMetalSampler',
    ]) {
      expect(podfile.contains(lib), isTrue, reason: lib);
    }
  });

  test('샌드박스 자격 — 네트워크·파일 선택·라이브러리 검증 해제(디버그·릴리스 공통)', () {
    for (final f in [
      'macos/Runner/DebugProfile.entitlements',
      'macos/Runner/Release.entitlements',
    ]) {
      final ent = _read(f);
      expect(
        _plistTrue(ent, 'com.apple.security.app-sandbox'),
        isTrue,
        reason: f,
      );
      expect(
        _plistTrue(ent, 'com.apple.security.network.client'),
        isTrue,
        reason: '$f: 백엔드·모델 다운로드·로그인',
      );
      expect(
        _plistTrue(ent, 'com.apple.security.files.user-selected.read-write'),
        isTrue,
        reason: '$f: 영수증 이미지 선택·백업 파일',
      );
      expect(
        _plistTrue(ent, 'com.apple.security.cs.disable-library-validation'),
        isTrue,
        reason: '$f: LiteRT-LM 사전 빌드 dylib 로드',
      );
      // com.apple.developer.* 는 유료 개발자 팀 서명이 있어야 하는 자격이다 — 들어가면
      // 개인 맥의 로컬 서명("Sign to Run Locally")으로 빌드가 거부된다(09-19 실측:
      // "has entitlements that require signing with a development certificate").
      expect(
        ent.contains('com.apple.developer.'),
        isFalse,
        reason: '$f: 팀 서명 전용 자격 — 시연용 로컬 빌드가 깨진다',
      );
    }
  });

  test('.metadata 에 macos 플랫폼이 등록돼 있다(flutter create 재실행 방지)', () {
    expect(_read('.metadata').contains('- platform: macos'), isTrue);
  });

  test('메뉴 막대가 앱 단축키 ⌘, ·⌘F 를 가로채지 않는다', () {
    final menu = _read('macos/Runner/Base.lproj/MainMenu.xib');
    // 수식키 지정이 없는 항목은 ⌘ 하나만 쓴다 — 그런 ⌘, ·⌘F 항목이 있으면 앱의 설정·
    // 검색 단축키보다 메뉴가 먼저 받을 수 있다.
    final plainCmd = RegExp(
      r'<menuItem [^>]*keyEquivalent="([,f])"[^>]*?(/>|>(?:(?!</menuItem>).)*?</menuItem>)',
      dotAll: true,
    );
    final clashes = [
      for (final m in plainCmd.allMatches(menu))
        if (!m.group(0)!.contains('keyEquivalentModifierMask')) m.group(0)!,
    ];
    expect(clashes, isEmpty);
  });
}
