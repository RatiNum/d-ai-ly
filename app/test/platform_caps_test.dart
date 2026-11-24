// 플랫폼별 기능 가용성 표(core/platform/platform_caps.dart)를 고정한다.
//
// 판정은 순수 함수 forOs(os) 라 Linux CI 에서 macOS·iOS 판정을 그대로 검증할 수
// 있다. 표가 바뀌면(예: iOS 위젯 구현) 여기와 문서 표를 같이 고친다.
import 'package:daily_app/core/platform/platform_caps.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('macOS 시연 모드 — 온디바이스 모델·OCR·앱 잠금·Apple 로그인이 열린다', () {
    final mac = PlatformCaps.forOs('macos');
    expect(mac.onDeviceModel, isTrue);
    expect(mac.receiptOcr, isTrue);
    expect(
      mac.ocrUsesCamera,
      isFalse,
      reason: 'image_picker_macos 는 카메라 소스를 던진다',
    );
    expect(mac.appLock, isTrue);
    expect(mac.appleSignIn, isTrue);
    expect(mac.inAppScheduler, isTrue, reason: 'workmanager 미지원 → 앱 내 타이머');
    expect(mac.backgroundWorker, isFalse);
    expect(mac.push, isFalse, reason: 'APNs 자격 없이는 토큰 발급이 안 된다');
    expect(mac.homeWidget, isFalse);
    expect(mac.paymentCapture, isFalse);
    expect(mac.deviceCalendar, isFalse, reason: 'device_calendar 는 모바일 전용');
    expect(mac.appShortcuts, isFalse);
    expect(mac.shareTarget, isFalse);
    expect(mac.ffiSqlite, isTrue);
    expect(mac.excludeFromBackup, isFalse);
  });

  test('모바일 — 기존 동작 불변', () {
    for (final os in ['android', 'ios']) {
      final m = PlatformCaps.forOs(os);
      expect(m.onDeviceModel, isTrue, reason: os);
      expect(m.receiptOcr, isTrue, reason: os);
      expect(m.ocrUsesCamera, isTrue, reason: os);
      expect(m.appLock, isTrue, reason: os);
      expect(m.backgroundWorker, isTrue, reason: os);
      expect(m.inAppScheduler, isFalse, reason: os);
      expect(m.push, isTrue, reason: os);
      expect(m.deviceCalendar, isTrue, reason: os);
      expect(m.ffiSqlite, isFalse, reason: os);
    }
    expect(PlatformCaps.forOs('android').appleSignIn, isFalse);
    expect(PlatformCaps.forOs('ios').appleSignIn, isTrue);
    expect(PlatformCaps.forOs('android').homeWidget, isTrue);
    expect(PlatformCaps.forOs('ios').homeWidget, isFalse);
    expect(PlatformCaps.forOs('android').paymentCapture, isTrue);
    expect(PlatformCaps.forOs('ios').paymentCapture, isFalse);
    expect(PlatformCaps.forOs('ios').excludeFromBackup, isTrue);
    expect(PlatformCaps.forOs('android').excludeFromBackup, isFalse);
    expect(PlatformCaps.forOs('android').appShortcuts, isTrue);
    expect(PlatformCaps.forOs('ios').appShortcuts, isTrue);
    expect(PlatformCaps.forOs('android').shareTarget, isTrue);
    expect(PlatformCaps.forOs('ios').shareTarget, isFalse, reason: '공유 확장이 없다');
  });

  test('Windows(8주차) — OCR·잠금은 앱 채널, 모델은 실측 전이라 닫힘', () {
    final w = PlatformCaps.forOs('windows');
    expect(w.receiptOcr, isTrue);
    expect(
      w.nativeOcrChannel,
      isTrue,
      reason: 'Windows.Media.Ocr, macOS 와 같은 채널',
    );
    expect(w.ocrUsesCamera, isFalse);
    expect(w.appLock, isTrue, reason: 'Windows Hello(local_auth_windows)');
    expect(w.windowChannel, isTrue);
    expect(w.onDeviceModel, isFalse, reason: 'x64 실기 실측 뒤 판정');
    expect((w.ffiSqlite, w.inAppScheduler, w.push), (true, true, false));
    expect(PlatformCaps.forOs('macos').nativeOcrChannel, isTrue);
    expect(PlatformCaps.forOs('android').nativeOcrChannel, isFalse);
  });

  test('Linux/웹 — 모델·OCR·잠금은 닫히고 데스크톱은 FFI SQLite·타이머', () {
    final d = PlatformCaps.forOs('linux');
    expect(d.onDeviceModel, isFalse);
    expect(d.receiptOcr, isFalse);
    expect(d.appLock, isFalse);
    expect(d.windowChannel, isFalse);
    expect(d.ffiSqlite, isTrue);
    expect(d.inAppScheduler, isTrue);
    expect(d.deviceCalendar, isFalse);
    final web = PlatformCaps.forOs('web');
    expect(web.onDeviceModel, isFalse);
    // 웹은 브라우저 안 Tesseract.js 로 사진을 읽는다(카메라·기기 채널 없음).
    expect(web.receiptOcr, isTrue);
    expect(web.ocrUsesCamera, isFalse);
    expect(web.nativeOcrChannel, isFalse);
    expect(web.appLock, isFalse);
    expect(web.ffiSqlite, isFalse);
    expect(web.inAppScheduler, isFalse);
    expect(web.push, isFalse);
  });

  test('OS 백그라운드와 앱 내 스케줄러는 서로 배타적이다', () {
    for (final os in ['android', 'ios', 'macos', 'windows', 'linux', 'web']) {
      final c = PlatformCaps.forOs(os);
      expect(
        c.backgroundWorker && c.inAppScheduler,
        isFalse,
        reason: '$os: 같은 작업이 두 번 등록된다',
      );
    }
  });
}
