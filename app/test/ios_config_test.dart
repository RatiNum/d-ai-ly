// iOS 설정 ↔ Dart 코드 교차 검증.
//
// iOS 는 설정 파일이 코드와 갈라져도 **빌드가 통과하고 런타임에야 터진다**.
//   · 권한 문구가 없으면 해당 API 를 부르는 순간 앱이 즉시 종료된다
//   · BGTaskScheduler 식별자가 Info.plist 에 없으면 작업 등록에서 예외가 난다
//   · ML Kit 한국어 pod 이 없으면 크래시 대신 **조용히 라틴 인식기로 떨어진다**
// 마지막 항목이 특히 위험하다 — 실패가 아니라 오인식이라 늦게 발견된다.
// (Android 에선 R8 이 같은 결함을 잡아 줬지만 iOS 에는 그런 경고가 없다.)
//
// 이 테스트는 Linux CI 에서도 돈다. 실제 컴파일 검증은 CI 의 macOS `ios` 잡이 맡는다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String relative) {
  final file = File(relative);
  if (!file.existsSync()) {
    throw StateError('$relative 가 없습니다 (테스트는 app/ 에서 실행되어야 합니다)');
  }
  return file.readAsStringSync();
}

/// plist 의 `<key>NAME</key><array><string>..</string></array>` 를 읽는다.
/// 전체 XML 파서를 쓰지 않는 이유: 의존성 추가 없이 이 정도면 충분하고,
/// 형식이 틀어지면 어차피 매칭이 실패해 테스트가 알려 준다.
List<String> _plistArray(String plist, String key) {
  final match = RegExp(
    '<key>$key</key>\\s*<array>(.*?)</array>',
    dotAll: true,
  ).firstMatch(plist);
  if (match == null) return const [];
  return RegExp(
    '<string>(.*?)</string>',
  ).allMatches(match.group(1)!).map((m) => m.group(1)!.trim()).toList();
}

bool _plistHasKey(String plist, String key) =>
    plist.contains('<key>$key</key>');

/// plist 의 `<key>NAME</key><string>..</string>` 단일 값을 읽는다.
String? _plistString(String plist, String key) => RegExp(
  '<key>$key</key>\\s*<string>(.*?)</string>',
  dotAll: true,
).firstMatch(plist)?.group(1)?.trim();

// 최상위 게터로 둔다 — main 안에서 즉시 읽으면 파일이 없을 때 테스트 로드 자체가
// 깨져서 어느 단언이 실패했는지 보이지 않는다(지연 읽기).
String get plist => _read('ios/Runner/Info.plist');
String get googleService => _read('ios/Runner/GoogleService-Info.plist');
String get podfile => _read('ios/Podfile');
String get pbxproj => _read('ios/Runner.xcodeproj/project.pbxproj');

void main() {
  group('Info.plist 권한 문구 — 없으면 호출 즉시 앱이 죽는다', () {
    test('카메라·사진(영수증 OCR)', () {
      expect(_plistHasKey(plist, 'NSCameraUsageDescription'), isTrue);
      expect(_plistHasKey(plist, 'NSPhotoLibraryUsageDescription'), isTrue);
    });

    test('Face ID(앱 잠금) — local_auth 를 쓰는 한 필수다', () {
      final lock = _read('lib/core/services/app_lock_service.dart');
      expect(lock.contains('local_auth'), isTrue, reason: '전제 확인');
      expect(_plistHasKey(plist, 'NSFaceIDUsageDescription'), isTrue);
    });
  });

  test('BGTaskScheduler 식별자가 background_worker 상수와 일치한다', () {
    final worker = _read('lib/core/services/background_worker.dart');
    final declared = RegExp(
      r"const String \w+ = '([\w-]+)';",
    ).allMatches(worker).map((m) => m.group(1)!).toSet();
    expect(declared, isNotEmpty, reason: '작업 상수를 못 찾았습니다(정규식 확인)');
    final permitted = _plistArray(plist, 'BGTaskSchedulerPermittedIdentifiers');
    expect(
      permitted.toSet(),
      containsAll(declared),
      reason:
          'Dart 에서 등록하는 작업이 Info.plist 에 선언되지 않았습니다. '
          'iOS 는 선언되지 않은 식별자를 등록하면 예외를 던집니다.',
    );
  });

  test('푸시를 쓰면 remote-notification 백그라운드 모드가 있어야 한다', () {
    final push = _read('lib/core/services/push_service.dart');
    expect(push.contains('firebase_messaging'), isTrue, reason: '전제 확인');
    expect(
      _plistArray(plist, 'UIBackgroundModes'),
      contains('remote-notification'),
    );
  });

  test('한국어 OCR 을 쓰면 Podfile 에 한국어 ML Kit pod 이 있어야 한다', () {
    final ocr = _read('lib/core/services/ocr_capture_service.dart');
    expect(
      ocr.contains('TextRecognitionScript.korean'),
      isTrue,
      reason: '전제 확인',
    );
    expect(
      podfile.contains('GoogleMLKit/TextRecognitionKorean'),
      isTrue,
      reason: '이 pod 이 없으면 한국어 요청이 조용히 라틴 인식기로 떨어진다',
    );
  });

  test('배포 타깃이 Podfile 과 Xcode 프로젝트에서 일치한다', () {
    final podTarget = RegExp(
      r"platform :ios, '([\d.]+)'",
    ).firstMatch(podfile)?.group(1);
    expect(podTarget, isNotNull);
    final projectTargets = RegExp(
      r'IPHONEOS_DEPLOYMENT_TARGET = ([\d.]+);',
    ).allMatches(pbxproj).map((m) => m.group(1)!).toSet();
    expect(projectTargets, {
      podTarget,
    }, reason: '둘이 어긋나면 pod 해석은 되는데 Xcode 컴파일에서 깨진다');
    // 하한은 두 제약의 **최댓값**이다: ML Kit 6.0 → 15.5, flutter_gemma(SPM) → 16.0.
    // CocoaPods 쪽만 보고 15.5 로 잡았다가 Xcode 통합 단계에서 깨진 적이 있다.
    expect(double.parse(podTarget!), greaterThanOrEqualTo(16.0));
  });

  test('로케일 선언이 앱이 지원하는 언어와 맞는다', () {
    expect(_plistArray(plist, 'CFBundleLocalizations'), ['ko', 'en']);
  });

  test('번들 ID 가 Android applicationId 와 같은 네임스페이스다', () {
    final gradle = _read('android/app/build.gradle.kts');
    final appId = RegExp(
      r'applicationId\s*=\s*"([\w.]+)"',
    ).firstMatch(gradle)?.group(1);
    expect(appId, isNotNull);
    expect(
      pbxproj.contains('PRODUCT_BUNDLE_IDENTIFIER = $appId;'),
      isTrue,
      reason: 'iOS 번들 ID 가 $appId 와 달라지면 Firebase·스토어 설정이 갈라진다',
    );
  });

  group('Google 로그인 iOS 배선 — 빌드는 통과하고 로그인 순간에야 터지는 지점', () {
    // plist 를 Xcode 없이 앱 번들에 못 넣으므로(A안) google_sign_in_ios 는
    // Info.plist 의 GIDClientID 를 읽는다. 값은 GoogleService-Info.plist 가
    // 원본이다 — 콘솔에서 파일을 재다운로드하면 이 대조가 어긋남을 잡아 준다.
    test('GIDClientID 가 GoogleService-Info.plist 의 CLIENT_ID 와 같다', () {
      final clientId = _plistString(googleService, 'CLIENT_ID');
      expect(
        clientId,
        isNotNull,
        reason:
            'CLIENT_ID 없음 — Google provider 를 켜기 전에 받은 plist 다. '
            'Firebase 콘솔에서 재다운로드해야 한다',
      );
      expect(
        _plistString(plist, 'GIDClientID'),
        clientId,
        reason: 'GIDClientID 불일치 — iOS Google 로그인이 초기화에서 실패한다',
      );
    });

    test('URL 스킴에 REVERSED_CLIENT_ID 가 등록돼 있다', () {
      final reversed = _plistString(googleService, 'REVERSED_CLIENT_ID');
      expect(reversed, isNotNull);
      expect(
        _plistArray(plist, 'CFBundleURLSchemes'),
        contains(reversed),
        reason: 'URL 스킴 누락 — 로그인 후 앱으로 돌아오지 못한다(리다이렉트 실패)',
      );
    });
  });

  test('모든 공유 호출이 iPad 팝오버 기준을 넘긴다', () {
    // share_plus: "requires iPad users to provide the sharePositionOrigin.
    // Without it, share_plus will not work on iPads and may cause a crash."
    // 새 공유 지점을 추가하면서 이 인자를 빠뜨리는 회귀를 잡는다.
    final offenders = <String>[];
    var matches = 0;
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final src = file.readAsStringSync();
      for (final m in RegExp(r'Share\.shareXFiles\(').allMatches(src)) {
        matches++;
        // 호출 시작부터 다음 ');' 까지를 인자 블록으로 본다.
        final end = src.indexOf(');', m.start);
        final block = end == -1
            ? src.substring(m.start)
            : src.substring(m.start, end);
        if (!block.contains('sharePositionOrigin')) offenders.add(file.path);
      }
    }
    // 전제 단언: 매칭 0건이면 지키려던 회귀가 그대로 빠져나간다 — share_plus 가
    // 새 API(SharePlus.instance.share 등)로 이행하면 이 테스트는 통과만 하고
    // 아무것도 검사하지 않게 된다. 그 순간을 실패로 드러낸다.
    expect(
      matches,
      greaterThan(0),
      reason: 'share 호출을 하나도 못 찾음 — API 가 바뀌었는지 확인 후 정규식 갱신',
    );
    expect(
      offenders,
      isEmpty,
      reason: 'sharePositionOrigin 누락 — iPad 에서 크래시하거나 UI 가 멈춘다',
    );
  });

  test('모든 파일 선택 타입 그룹이 iOS UTI 를 갖는다', () {
    // file_selector_ios 는 uniformTypeIdentifiers 가 비면 ArgumentError 를 던진다.
    // extensions/mimeTypes 는 iOS 에서 무시되므로 그것만 두면 파일 선택 자체가
    // 실패한다(백업 가져오기가 iOS 에서 통째로 동작하지 않음).
    final offenders = <String>[];
    var matches = 0;
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      final src = file.readAsStringSync();
      for (final m in RegExp(r'XTypeGroup\(').allMatches(src)) {
        matches++;
        final end = src.indexOf(');', m.start);
        final block = end == -1
            ? src.substring(m.start)
            : src.substring(m.start, end);
        if (!block.contains('uniformTypeIdentifiers')) offenders.add(file.path);
      }
    }
    // 전제 단언 — 위 share 테스트와 같은 이유(0건 매칭 = 검사 증발).
    expect(
      matches,
      greaterThan(0),
      reason: 'XTypeGroup 호출을 못 찾음 — API 가 바뀌었는지 확인 후 정규식 갱신',
    );
    expect(
      offenders,
      isEmpty,
      reason: 'uniformTypeIdentifiers 누락 — iOS 파일 선택 실패',
    );
  });
}
