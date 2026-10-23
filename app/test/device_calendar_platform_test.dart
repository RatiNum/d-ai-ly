// 기기 캘린더의 플랫폼 설정 — 권한 선언이 빠지면 빌드는 통과하고 기기에서야 터진다.
//   · Android 는 READ/WRITE_CALENDAR 선언이 없으면 런타임 권한 요청이 바로 거부된다
//   · iOS 는 사용 문구가 없으면 권한을 묻는 순간 앱이 종료된다(17+ 는 FullAccess 문구)
// 실제 권한 창과 읽기·쓰기는 기기에서만 확인할 수 있다(voice_input_platform_test 와 같다).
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

const _usageKeys = [
  'NSCalendarsUsageDescription',
  'NSCalendarsFullAccessUsageDescription',
  'NSCalendarsWriteOnlyAccessUsageDescription',
];

void main() {
  test('pubspec 이 device_calendar 4.x 와 url_launcher(기기 캘린더 열기)를 쓴다', () {
    final pubspec = _read('pubspec.yaml');
    // 3.x 의 Android 모듈은 namespace 가 없고 jcenter 를 써 AGP 8 에서 빌드되지 않는다.
    expect(pubspec, contains('device_calendar: ^4.'));
    expect(pubspec, contains('url_launcher:'));
    // 4.x 의 timezone ^0.9 요구를 알림 쪽 ^0.10 으로 맞춘다.
    expect(
      RegExp(r'dependency_overrides:\s*\n\s+timezone:').hasMatch(pubspec),
      isTrue,
    );
  });

  test('Android — 캘린더 읽기·쓰기 권한', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android.permission.READ_CALENDAR'));
    expect(manifest, contains('android.permission.WRITE_CALENDAR'));
  });

  test('iOS — 캘린더 사용 문구(해요체), 17+ 전체 접근 문구 포함', () {
    final plist = _read('ios/Runner/Info.plist');
    for (final key in _usageKeys) {
      final text = _plistString(plist, key);
      expect(text, isNotNull, reason: key);
      expect(text, endsWith('요.'), reason: '$key 는 앱 말투(해요체)');
    }
  });
}
