// 플랫폼별 알림 배선 — 빠지면 빌드는 통과하고 알림만 조용히 사라진다.
//   · Android: 예약 알림 수신기가 선언돼 있지 않으면 예약 알림이 울리지 않는다
//   · iOS: 알림 대리자가 없으면 앱이 앞에 있을 때 울린 알림이 버려진다
//   · macOS: 플러그인이 스스로 대리자가 되므로 앱 코드가 덮어쓰면 안 된다
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String relative) {
  final file = File(relative);
  if (!file.existsSync()) {
    throw StateError('$relative 가 없습니다 (테스트는 app/ 에서 실행되어야 합니다)');
  }
  return file.readAsStringSync();
}

String get manifest => _read('android/app/src/main/AndroidManifest.xml');

void main() {
  group('Android 매니페스트', () {
    test('예약 알림 수신기와 재부팅·업데이트 재예약 수신기가 선언돼 있다', () {
      expect(
        manifest,
        contains(
          'com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver',
        ),
      );
      final boot = RegExp(
        r'ScheduledNotificationBootReceiver">(.*?)</receiver>',
        dotAll: true,
      ).firstMatch(manifest);
      expect(boot, isNotNull);
      for (final action in [
        'android.intent.action.BOOT_COMPLETED',
        'android.intent.action.MY_PACKAGE_REPLACED',
        'android.intent.action.QUICKBOOT_POWERON',
        'com.htc.intent.action.QUICKBOOT_POWERON',
      ]) {
        expect(boot!.group(1), contains(action));
      }
      expect(manifest, contains('android.permission.RECEIVE_BOOT_COMPLETED'));
    });

    test('알림 버튼 수신기가 선언돼 있다 — 없으면 [완료]·답장이 눌려도 아무 일이 없다', () {
      expect(
        manifest,
        contains(
          'com.dexterous.flutterlocalnotifications.ActionBroadcastReceiver',
        ),
      );
    });

    test('기기 DB·백업 파일이 Google 자동 백업으로 올라가지 않는다', () {
      expect(manifest, contains('android:allowBackup="false"'));
    });
  });

  test('iOS 는 AppDelegate 가 알림 대리자다(포그라운드 알림 표시)', () {
    final delegate = _read('ios/Runner/AppDelegate.swift');
    expect(
      delegate,
      contains('UNUserNotificationCenter.current().delegate = self'),
    );
  });

  test('iOS 는 알림 버튼용 백그라운드 엔진에도 플러그인을 등록한다', () {
    // 없으면 [완료]·답장 버튼의 Dart 처리(DB·설정)가 백그라운드에서 돌지 못한다.
    final delegate = _read('ios/Runner/AppDelegate.swift');
    expect(
      delegate,
      contains('FlutterLocalNotificationsPlugin.setPluginRegistrantCallback'),
    );
  });

  test('macOS 는 앱 코드가 알림 대리자를 덮어쓰지 않는다', () {
    for (final f in [
      'macos/Runner/AppDelegate.swift',
      'macos/Runner/MainFlutterWindow.swift',
    ]) {
      expect(_read(f), isNot(contains('.delegate =')), reason: f);
    }
  });
}
