// 데스크톱 앱 내 스케줄러 — 타이머 수명만 검증한다(작업 본체는 DB 가 필요).
import 'package:daily_app/core/services/background_worker.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('start 는 멱등이고 stop 이 타이머를 전부 끈다', () {
    final s = DesktopScheduler.instance;
    expect(s.isActive, isFalse);
    s.start();
    expect(s.isActive, isTrue);
    s.start(); // 두 번 불러도 타이머가 겹치지 않는다
    expect(s.isActive, isTrue);
    s.stop();
    expect(s.isActive, isFalse);
  });

  test('첫 실행 지연은 앱 기동보다 길고 주기는 하루보다 짧다', () {
    // 기동 직후 DB 초기화와 겹치지 않게 지연을 두고, 하루 1회 규칙(넛지)은
    // 작업 자신이 지키므로 주기는 그보다 촘촘해도 된다.
    expect(
      DesktopScheduler.initialDelay,
      greaterThanOrEqualTo(const Duration(seconds: 5)),
    );
    expect(DesktopScheduler.interval, lessThan(const Duration(hours: 24)));
  });
}
