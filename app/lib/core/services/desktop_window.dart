import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../platform/platform_caps.dart';

/// 데스크톱 창 제어 — 시연 레이아웃이 켜졌을 때 창을 칸 4개 폭으로 맞춘다.
///
/// macOS·Windows 에 네이티브 채널(`daily/window`, AppDelegate.swift·daily_channels.cpp)이
/// 있다. 다른 OS 는
/// 조용히 no-op — 사용자가 창을 직접 늘리면 [DemoStage] 가 폭에 맞춰 칸을 배치한다.
/// 실패는 무해해야 하므로 예외를 삼킨다.
class DesktopWindow {
  DesktopWindow._();

  static const _channel = MethodChannel('daily/window');

  static Future<void> resize({
    required double width,
    required double height,
  }) async {
    if (!PlatformCaps.windowChannel) return;
    try {
      await _channel.invokeMethod<void>('resize', {
        'width': width,
        'height': height,
      });
    } catch (e) {
      debugPrint('window resize skipped: $e');
    }
  }
}
