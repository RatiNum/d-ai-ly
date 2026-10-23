import 'dart:io' show Directory, File;

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

import '../../../core/platform/platform_caps.dart';

/// 결제 알림 리스너와의 통로 — 알림 접근 허용 여부, 시스템 설정 열기, 큐 비우기.
/// 네이티브(Android)는 [MethodChannelPaymentGateway], 테스트는 가짜 구현.
abstract class PaymentGateway {
  /// 이 플랫폼에 리스너가 있는가(Android 뿐). 없으면 설정 항목도 보이지 않는다.
  bool get supported;

  /// 시스템 설정에서 이 앱의 알림 접근을 허용했는가.
  Future<bool> isListenerEnabled();

  /// 알림 접근 설정 화면을 연다.
  Future<void> openSettings();

  /// 큐의 줄(한 줄 JSON)을 모두 꺼내고 큐를 비운다.
  Future<List<String>> drain();
}

/// 'daily/payments' 채널(MainActivity.kt). 큐는 네이티브가 `filesDir/payment_queue.jsonl`
/// 에 쌓는다.
///
/// 백그라운드 작업(workmanager)은 MainActivity 없이 별도 엔진으로 돌아 채널 핸들러가
/// 없다 — 그때는 같은 파일을 Dart 가 직접 읽고 비운다(path_provider 의 support 디렉터리가
/// Android 의 filesDir). 파일 이름을 바꾸면 네이티브와 함께 바꾼다.
class MethodChannelPaymentGateway implements PaymentGateway {
  MethodChannelPaymentGateway({
    MethodChannel? channel,
    Future<Directory> Function()? queueDirectory,
    bool? supported,
  }) : _channel = channel ?? const MethodChannel('daily/payments'),
       _queueDirectory = queueDirectory ?? getApplicationSupportDirectory,
       _supported = supported ?? PlatformCaps.paymentCapture;

  @visibleForTesting
  static const queueFileName = 'payment_queue.jsonl';

  final MethodChannel _channel;
  final Future<Directory> Function() _queueDirectory;
  final bool _supported;

  @override
  bool get supported => _supported;

  @override
  Future<bool> isListenerEnabled() async {
    if (!supported) return false;
    try {
      return await _channel.invokeMethod<bool>('isEnabled') ?? false;
    } catch (e) {
      debugPrint('payment listener state unavailable: $e');
      return false;
    }
  }

  @override
  Future<void> openSettings() async {
    if (!supported) return;
    try {
      await _channel.invokeMethod<void>('openSettings');
    } catch (e) {
      debugPrint('payment listener settings unavailable: $e');
    }
  }

  @override
  Future<List<String>> drain() async {
    if (!supported) return const [];
    try {
      final lines = await _channel.invokeListMethod<String>('drain');
      return lines ?? const [];
    } on MissingPluginException {
      return _drainFile();
    } catch (e) {
      debugPrint('payment queue drain failed: $e');
      return const [];
    }
  }

  /// 채널이 없는 isolate 의 길. 먼저 이름을 바꿔(원자적) 리스너가 그 사이에 쓰는 줄이
  /// 새 파일로 가게 한 뒤, 바꾼 파일을 읽고 지운다.
  Future<List<String>> _drainFile() async {
    try {
      final dir = await _queueDirectory();
      final queue = File('${dir.path}/$queueFileName');
      if (!await queue.exists()) return const [];
      final taken = await queue.rename('${dir.path}/$queueFileName.drain');
      final lines = await taken.readAsLines();
      await taken.delete();
      return [
        for (final line in lines)
          if (line.trim().isNotEmpty) line,
      ];
    } catch (e) {
      debugPrint('payment queue file unavailable: $e');
      return const [];
    }
  }
}
