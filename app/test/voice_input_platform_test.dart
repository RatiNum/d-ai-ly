// 음성 입력의 플랫폼 설정 — 권한 선언이 빠지면 빌드는 통과하고 기기에서야 터진다.
//   · iOS·macOS 는 사용 문구가 없으면 권한을 묻는 순간 앱이 종료된다
//   · macOS 샌드박스는 audio-input 자격이 없으면 마이크를 열지 못한다
//   · Android 11+ 는 queries 선언이 없으면 음성 인식 서비스를 찾지 못한다
// 실제 권한 창과 인식은 기기에서만 확인할 수 있다(ios_config_test 와 같은 성격).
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

const _usageKeys = [
  'NSMicrophoneUsageDescription',
  'NSSpeechRecognitionUsageDescription',
];

void main() {
  test('pubspec 이 speech_to_text 를 쓴다', () {
    expect(_read('pubspec.yaml'), contains('speech_to_text:'));
  });

  test('Android — 녹음 권한과 음성 인식 서비스 가시성(queries)', () {
    final manifest = _read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android.permission.RECORD_AUDIO'));
    final queries = RegExp(
      r'<queries>(.*?)</queries>',
      dotAll: true,
    ).firstMatch(manifest)?.group(1);
    expect(queries, isNotNull);
    expect(queries, contains('android.speech.RecognitionService'));
  });

  test('iOS — 마이크·음성 인식 사용 문구(해요체)', () {
    final plist = _read('ios/Runner/Info.plist');
    for (final key in _usageKeys) {
      final text = _plistString(plist, key);
      expect(text, isNotNull, reason: key);
      expect(text, endsWith('요.'), reason: '$key 는 앱 말투(해요체)');
    }
  });

  test('macOS — iOS 와 같은 문구, 디버그·릴리스 모두 audio-input 자격', () {
    final mac = _read('macos/Runner/Info.plist');
    final ios = _read('ios/Runner/Info.plist');
    for (final key in _usageKeys) {
      expect(_plistString(mac, key), _plistString(ios, key), reason: key);
    }
    for (final f in [
      'macos/Runner/DebugProfile.entitlements',
      'macos/Runner/Release.entitlements',
    ]) {
      expect(
        _plistTrue(_read(f), 'com.apple.security.device.audio-input'),
        isTrue,
        reason: f,
      );
    }
  });
}
