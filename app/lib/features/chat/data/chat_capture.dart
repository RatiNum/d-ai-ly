import 'package:flutter/services.dart' show MethodChannel, PlatformException;

/// macOS 의 `daily/chat_capture` 채널(macos/Runner/AppDelegate.swift) — 대화 읽기용 이미지.
///
///   · [clipboardImage] — 클립보드의 이미지(⌘⇧⌃4 캡처, 이미지 복사)를 앱 임시 폴더의 PNG 로
///   · [captureRegion]  — 화면에서 영역을 잡아 찍기(시스템 screencapture -i)
/// 둘 다 만든 파일의 경로를 돌려주고, 없으면 null 이다. 파일은 글자를 읽은 뒤 부른 쪽이 지운다.
class ChatCapture {
  const ChatCapture();

  static const _channel = MethodChannel('daily/chat_capture');

  Future<String?> clipboardImage() =>
      _channel.invokeMethod<String>('clipboardImage');

  /// 화면 기록 권한이 없어 찍지 못하면 [PlatformException](NO_PERMISSION).
  Future<String?> captureRegion() =>
      _channel.invokeMethod<String>('captureRegion');

  static bool isPermissionError(Object e) =>
      e is PlatformException && e.code == 'NO_PERMISSION';
}
