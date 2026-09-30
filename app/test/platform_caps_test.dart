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
      expect(m.ffiSqlite, isFalse, reason: os);
    }
    expect(PlatformCaps.forOs('android').appleSignIn, isFalse);
    expect(PlatformCaps.forOs('ios').appleSignIn, isTrue);
    expect(PlatformCaps.forOs('android').homeWidget, isTrue);
    expect(PlatformCaps.forOs('ios').homeWidget, isFalse);
    expect(PlatformCaps.forOs('ios').excludeFromBackup, isTrue);
    expect(PlatformCaps.forOs('android').excludeFromBackup, isFalse);
  });

  test('Windows/Linux/웹 — 모델·OCR·잠금은 닫히고 데스크톱은 FFI SQLite·타이머', () {
    for (final os in ['windows', 'linux']) {
      final d = PlatformCaps.forOs(os);
      expect(d.onDeviceModel, isFalse, reason: os);
      expect(d.receiptOcr, isFalse, reason: os);
      expect(d.appLock, isFalse, reason: os);
      expect(d.ffiSqlite, isTrue, reason: os);
      expect(d.inAppScheduler, isTrue, reason: os);
    }
    final web = PlatformCaps.forOs('web');
    expect(web.onDeviceModel, isFalse);
    expect(web.receiptOcr, isFalse);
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
