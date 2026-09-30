import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// 기기 안에만 쌓이는 진단 로그(크래시·예외).
///
/// 이 앱은 개인 데이터를 기기 밖으로 내보내지 않는 것이 설계 전제라 Crashlytics 같은
/// 외부 리포터를 붙이지 않는다. 그 대가로 **릴리스에서 무슨 일이 났는지 알 방법이
/// 전혀 없었다** — 실기기 테스트·지인 사용성 평가에서 "가끔 멈춰요" 를 받으면 손쓸
/// 수가 없다. 그래서 로컬 파일에만 남기고, 사용자가 원할 때만 공유 시트로 내보낸다.
/// (전송 여부는 전적으로 사용자 선택 — 자동 업로드 경로는 없다.)
///
/// 기록 대상은 예외·스택뿐이다. 사용자가 입력한 문장이나 DB 내용은 넣지 않는다.
class ErrorLog {
  ErrorLog._();

  static const _fileName = 'diagnostics.log';

  /// 파일 상한. 넘으면 앞쪽(오래된 것)을 잘라낸다 — 최근 것이 항상 남아야 한다.
  static const _maxBytes = 128 * 1024;

  /// 화면 표시는 메모리 버퍼로 즉시 응답하고, 파일은 재시작 후에도 남기기 위한 것.
  static const _maxEntries = 200;
  static final List<String> _recent = [];

  /// 파일 쓰기를 직렬화한다 — 동시 예외 여러 건이 서로의 쓰기를 덮지 않게.
  static Future<void> _writeChain = Future.value();

  static bool _installed = false;

  /// 전역 오류 훅 설치. main 에서 runApp 전에 1회.
  static void install() {
    if (_installed) return;
    _installed = true;
    final previous = FlutterError.onError;
    FlutterError.onError = (details) {
      previous?.call(details); // 콘솔 출력 등 기본 동작 유지
      record(details.exception, details.stack, context: 'flutter');
    };
    // 프레임워크가 잡지 못한 비동기 오류(플랫폼 디스패처 경유).
    PlatformDispatcher.instance.onError = (error, stack) {
      record(error, stack, context: 'platform');
      return false; // 기본 처리도 그대로 진행
    };
  }

  /// 한 건 기록. **어떤 경우에도 예외를 던지지 않는다**(로깅이 앱을 죽이면 본말전도).
  static void record(Object error, StackTrace? stack, {String? context}) {
    try {
      final head =
          '── ${DateTime.now().toIso8601String()}'
          '${context == null ? '' : ' [$context]'}';
      final trace = stack == null
          ? ''
          : '\n${stack.toString().split('\n').take(12).join('\n')}';
      final entry = '$head\n$error$trace\n';
      _recent.add(entry);
      if (_recent.length > _maxEntries) {
        _recent.removeRange(0, _recent.length - _maxEntries);
      }
      _writeChain = _writeChain.then((_) => _append(entry)).catchError((_) {});
    } catch (_) {
      // 기록 실패는 조용히 넘긴다.
    }
  }

  static Future<File> _file() async {
    final dir = await getApplicationSupportDirectory();
    return File('${dir.path}/$_fileName');
  }

  static Future<void> _append(String entry) async {
    final file = await _file();
    await file.writeAsString(entry, mode: FileMode.append, flush: true);
    if (await file.length() > _maxBytes) {
      // 앞쪽을 버리고 뒤쪽(최근)만 남긴다.
      final kept = (await file.readAsString());
      await file.writeAsString(kept.substring(kept.length - _maxBytes ~/ 2));
    }
  }

  /// 화면 표시용. 파일이 있으면 파일(재시작 이전 기록 포함), 없으면 메모리 버퍼.
  static Future<String> read() async {
    try {
      final file = await _file();
      if (await file.exists()) return await file.readAsString();
    } catch (_) {
      // 파일 접근 실패 시 메모리 버퍼로 폴백.
    }
    return _recent.join();
  }

  /// 공유 시트로 내보낼 파일 경로. 기록이 없으면 null.
  static Future<String?> filePath() async {
    try {
      final file = await _file();
      return await file.exists() ? file.path : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> clear() async {
    _recent.clear();
    try {
      final file = await _file();
      if (await file.exists()) await file.delete();
    } catch (_) {
      // 삭제 실패는 무시 — 다음 회차에 상한 로직이 정리한다.
    }
  }

  @visibleForTesting
  static List<String> get recentEntries => List.unmodifiable(_recent);

  /// 지금까지 큐에 들어간 파일 쓰기가 전부 끝나면 완료된다. 테스트가 앞선 record()
  /// 의 지연 쓰기를 흘려보낸 뒤 파일 상태를 검사할 때 쓴다(쓰기는 직렬 체인이다).
  @visibleForTesting
  static Future<void> get pendingWrites => _writeChain;

  @visibleForTesting
  static void resetForTest() {
    _recent.clear();
    _installed = false;
  }
}
