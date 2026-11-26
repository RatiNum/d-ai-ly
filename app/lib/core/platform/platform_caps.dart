import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb, visibleForTesting;

/// 플랫폼별 기능 가용성의 **단일 정의**.
///
/// `Platform.isAndroid || Platform.isIOS` 같은 판정이 서비스마다 흩어져 있으면
/// 플랫폼을 하나 추가할 때(2026-09 macOS 시연 모드) 빠뜨린 곳이 런타임에야
/// 드러난다 — 온디바이스 모델·OCR·앱 잠금·알림 네 군데가 각자 다른 판정을 갖고
/// 있었다. 여기 한 곳에 "무엇이 어디서 되는가"를 적고, 호출부는 `Platform` 을
/// 직접 보지 않는다(architecture_test 가 고정).
///
/// ■ 왜 macOS 인가
/// 4주차 데모를 맥북으로 시연한다. iOS 시뮬레이터는 ML Kit·Metal(온디바이스
/// 모델)이 빠지므로 **네이티브 macOS 빌드**가 실기기에 가장 가깝다. 플러그인별
/// 지원은 아래 표와 같고, macOS 에 없는 것은 같은 계약을 만족하는 대체 구현을
/// 둔다(OCR → Apple Vision, 백그라운드 작업 → 앱 내 타이머).
///
/// | 기능            | Android | iOS | macOS | Windows | 비고                          |
/// |-----------------|---------|-----|-------|---------|-------------------------------|
/// | 온디바이스 모델 | ✓       | ✓   | ✓     | ✗ 실측 전 | LiteRT-LM                   |
/// | 영수증·일정 OCR | ✓ MLKit | ✓   | ✓ Vision | ✓ WinRT | 데스크톱은 파일 선택      |
/// | 앱 잠금         | ✓       | ✓   | ✓     | ✓ Hello | 캡처 방지는 창 속성           |
/// | Apple 로그인    | ✗       | ✓   | ✓     | ✗       | 심사 요건은 iOS 만            |
/// | 백그라운드 작업 | ✓       | ✓   | 타이머 | 타이머 | 앱 실행 중 주기               |
/// | 로컬 알림       | ✓       | ✓   | ✓     | ✓ 토스트 |                              |
/// | 푸시(FCM)       | ✓       | ✓   | ✗     | ✗       | 로컬 알림으로 대체            |
/// | 홈 위젯         | ✓       | ✗   | ✗     | ✗       |                               |
/// | 결제 알림 기록  | ✓       | ✗   | ✗     | ✗       | NotificationListenerService   |
/// | 기기 캘린더     | ✓       | ✓   | ✗     | ✗       | device_calendar               |
/// | 아이콘 바로가기 | ✓       | ✓   | ✗     | ✗       | quick_actions                 |
/// | 공유 받기       | ✓       | ✗   | ✗     | ✗       | iOS 는 공유 확장 필요(미구현) |
/// | 화면 캡처·붙여넣기 | ✗    | ✗   | ✓     | ✗       | 대화 읽기(daily/chat_capture) |
///
/// 웹(사용자 테스트 빌드)은 사진 글자 인식만 브라우저 안 Tesseract.js 로 되고 나머지는 꺼진다.
///
/// Windows(8주차)는 macOS 와 같은 채널 이름으로 runner C++ 에 대체 구현을 둔다
/// (windows/runner/daily_channels.cpp). 온디바이스 모델은 x64 실기 실측 뒤 판정한다.
class PlatformCaps {
  PlatformCaps._();

  /// 현재 OS 이름(테스트에서 주입 가능하도록 [forOs] 와 분리).
  static String get _os =>
      debugOs ?? (kIsWeb ? 'web' : Platform.operatingSystem);

  /// 위젯 테스트가 다른 OS 의 화면(사진 버튼 등)을 볼 때만 정한다. 끝나면 null 로 되돌린다.
  @visibleForTesting
  static String? debugOs;

  static bool get onDeviceModel => forOs(_os).onDeviceModel;
  static bool get receiptOcr => forOs(_os).receiptOcr;
  static bool get ocrUsesCamera => forOs(_os).ocrUsesCamera;
  static bool get appLock => forOs(_os).appLock;
  static bool get appleSignIn => forOs(_os).appleSignIn;
  static bool get backgroundWorker => forOs(_os).backgroundWorker;
  static bool get inAppScheduler => forOs(_os).inAppScheduler;
  static bool get push => forOs(_os).push;
  static bool get homeWidget => forOs(_os).homeWidget;
  static bool get paymentCapture => forOs(_os).paymentCapture;
  static bool get deviceCalendar => forOs(_os).deviceCalendar;
  static bool get appShortcuts => forOs(_os).appShortcuts;
  static bool get shareTarget => forOs(_os).shareTarget;
  static bool get ffiSqlite => forOs(_os).ffiSqlite;
  static bool get excludeFromBackup => forOs(_os).excludeFromBackup;
  static bool get nativeOcrChannel => forOs(_os).nativeOcrChannel;
  static bool get windowChannel => forOs(_os).windowChannel;
  static bool get chatScreenCapture => forOs(_os).chatScreenCapture;
  static bool get isMacOS => _os == 'macos';

  /// 브라우저 빌드(사용자 테스트) — 위 표의 기능이 모두 꺼진다(forOs('web')).
  static bool get isWeb => _os == 'web';

  /// 순수 함수 — OS 문자열(`Platform.operatingSystem` 값)로 판정한다.
  /// 테스트가 macOS 판정을 Linux CI 에서 검증할 수 있게 하는 유일한 이유다.
  static PlatformCapSet forOs(String os) {
    final android = os == 'android';
    final ios = os == 'ios';
    final macos = os == 'macos';
    final windows = os == 'windows';
    final mobile = android || ios;
    final desktop = os == 'windows' || os == 'linux' || macos;
    return PlatformCapSet(
      onDeviceModel: mobile || macos,
      // 웹(사용자 테스트)은 브라우저 안 Tesseract.js(web/ocr) — 사진은 서버로 가지 않는다.
      receiptOcr: mobile || macos || windows || os == 'web',
      ocrUsesCamera: mobile,
      nativeOcrChannel: macos || windows,
      appLock: mobile || macos || windows,
      appleSignIn: ios || macos,
      backgroundWorker: mobile,
      inAppScheduler: desktop,
      push: mobile,
      homeWidget: android,
      paymentCapture: android,
      deviceCalendar: mobile,
      appShortcuts: mobile,
      shareTarget: android,
      ffiSqlite: desktop,
      excludeFromBackup: ios,
      windowChannel: macos || windows,
      chatScreenCapture: macos,
    );
  }
}

/// 한 OS 의 기능 가용성 집합(불변).
class PlatformCapSet {
  const PlatformCapSet({
    required this.onDeviceModel,
    required this.receiptOcr,
    required this.ocrUsesCamera,
    required this.nativeOcrChannel,
    required this.appLock,
    required this.appleSignIn,
    required this.backgroundWorker,
    required this.inAppScheduler,
    required this.push,
    required this.homeWidget,
    required this.paymentCapture,
    required this.deviceCalendar,
    required this.appShortcuts,
    required this.shareTarget,
    required this.ffiSqlite,
    required this.excludeFromBackup,
    required this.windowChannel,
    this.chatScreenCapture = false,
  });

  /// 대화 읽기에서 화면 영역 캡처와 클립보드 이미지 붙여넣기를 쓸 수 있는가(macOS 채널).
  final bool chatScreenCapture;

  /// FunctionGemma(.litertlm) 를 이 OS 에서 돌릴 수 있는가.
  final bool onDeviceModel;

  /// 영수증 이미지 → 텍스트 인식이 가능한가(엔진은 OS 별로 다르다).
  final bool receiptOcr;

  /// OCR 입력을 카메라로 받는가(false 면 파일 선택 대화상자).
  final bool ocrUsesCamera;

  /// OCR 을 ML Kit 대신 앱 채널(`daily/vision_ocr`)로 하는가 — macOS Vision,
  /// Windows.Media.Ocr. 계약(경로 → 텍스트 / 0~1 정규화 상자 목록)은 같다.
  final bool nativeOcrChannel;

  /// 생체인증 앱 잠금(local_auth).
  final bool appLock;

  /// Apple 로그인 버튼 노출.
  final bool appleSignIn;

  /// workmanager 로 OS 백그라운드 작업을 등록할 수 있는가.
  final bool backgroundWorker;

  /// OS 백그라운드가 없어 앱 실행 중 타이머로 주기 작업을 대신하는가.
  final bool inAppScheduler;

  /// FCM 푸시 등록.
  final bool push;

  /// 홈스크린 위젯 갱신.
  final bool homeWidget;

  /// 결제 알림 자동 기록(NotificationListenerService) — Android 뿐.
  final bool paymentCapture;

  /// 기기 캘린더(device_calendar) 읽기·쓰기. 데스크톱은 플러그인이 없어 설정 항목도
  /// 숨긴다.
  final bool deviceCalendar;

  /// 앱 아이콘을 길게 눌렀을 때의 바로가기(quick_actions).
  final bool appShortcuts;

  /// 다른 앱의 '공유'로 글·사진을 받는가(ACTION_SEND). iOS 는 공유 확장이 따로
  /// 있어야 해서 아직 없다.
  final bool shareTarget;

  /// sqflite 대신 FFI SQLite 를 써야 하는가(데스크톱).
  final bool ffiSqlite;

  /// 파일을 iCloud 백업에서 제외하는 속성이 있는가(iOS).
  final bool excludeFromBackup;

  /// 창 크기 채널(`daily/window`)이 있는가 — 시연 레이아웃이 창을 넓힐 때.
  final bool windowChannel;
}
