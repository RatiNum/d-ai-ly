// Windows 설정 ↔ Dart 교차 검증(macos_config_test 의 Windows 판, 8주차).
//
// Windows 러너 C++ 은 Linux CI 에서 컴파일되지 않는다. 그래서 '빌드는 되는데 실행에서
// 조용히 no-op' 이 되는 어긋남을 여기서 문자열로 잡는다:
//   · Dart 가 부르는 채널 이름·메서드가 daily_channels.cpp 와 다르면 MissingPlugin
//     으로 OCR·캡처 방지가 조용히 꺼진다
//   · windowsapp.lib 를 빼면 C++/WinRT 링크가 실패한다(Windows 잡에서야 보인다)
//   · /utf-8 을 빼면 한국어 Windows(cp949)에서 한국어 주석이 C4819 → /WX 로 깨진다
//   · 알림 초기화에 windows 설정이 없으면 토스트 플러그인이 초기화를 거부한다
// 실제 컴파일 검증은 CI 의 `windows` 잡이 맡는다.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String relative) {
  final file = File(relative);
  if (!file.existsSync()) {
    throw StateError('$relative 가 없습니다 (테스트는 app/ 에서 실행되어야 합니다)');
  }
  return file.readAsStringSync();
}

void main() {
  final channels = _read('windows/runner/daily_channels.cpp');
  final header = _read('windows/runner/daily_channels.h');
  final window = _read('windows/runner/flutter_window.cpp');
  final cmake = _read('windows/runner/CMakeLists.txt');

  test('Dart 채널 이름·메서드가 러너와 같다', () {
    final ocr = _read('lib/core/services/ocr_capture_service.dart');
    final lock = _read('lib/core/services/app_lock_service.dart');
    final win = _read('lib/core/services/desktop_window.dart');
    for (final (dart, name) in [
      (ocr, 'daily/vision_ocr'),
      (lock, 'daily/secure'),
      (win, 'daily/window'),
    ]) {
      expect(dart, contains("MethodChannel('$name')"));
      expect(channels, contains('"$name"'), reason: name);
    }
    for (final method in [
      'recognize',
      'recognizeBoxes',
      'setSecure',
      'resize',
    ]) {
      expect(channels, contains('"$method"'), reason: method);
    }
    // recognizeBoxes 의 키는 OcrBox.fromMap 과 같아야 한다.
    final box = _read('lib/core/services/ocr_box.dart');
    for (final key in ['text', 'x', 'y', 'w', 'h']) {
      expect(box, contains("'$key'"), reason: key);
      expect(channels, contains('EncodableValue("$key")'), reason: key);
    }
  });

  test('러너가 채널을 만들고 OCR 완료 메시지를 넘긴다', () {
    expect(window, contains('std::make_unique<DailyChannels>'));
    expect(window, contains('DailyChannels::kOcrDoneMessage'));
    expect(window, contains('CompleteOcr(wparam)'));
    expect(header, contains('WM_APP'));
  });

  test('CMake — 새 소스·WinRT 링크·UTF-8', () {
    expect(cmake, contains('"daily_channels.cpp"'));
    expect(cmake, contains('windowsapp.lib'));
    expect(cmake, contains('/utf-8'));
  });

  test('Windows 플러그인 — 알림 토스트·Windows Hello 가 링크된다', () {
    final plugins = _read('windows/flutter/generated_plugins.cmake');
    expect(plugins, contains('local_auth_windows'));
    expect(plugins, contains('flutter_local_notifications_windows'));
    final notif = _read('lib/core/services/notification_service.dart');
    expect(notif, contains('WindowsInitializationSettings('));
    expect(notif, contains('windows: windows'));
  });
}
