import 'dart:async';

import 'package:flutter/foundation.dart';

import 'usability_models.dart';

// 저장 지점은 이 파일 하나만 들여온다.
export 'usability_models.dart' show UsabilityMethod;

/// 저장·정정 지점이 사용성 측정에 알리는 신호.
@immutable
sealed class UsabilitySignal {
  const UsabilitySignal();
}

/// 기록이 저장됐다 — [method] 길로 [kinds] 종류(AppliedRecord.kind)가 들어갔다.
class SavedSignal extends UsabilitySignal {
  const SavedSignal(this.method, this.kinds);
  final UsabilityMethod method;
  final List<String> kinds;
}

/// 마이크로 문장을 들었다 — 이어서 문장 길로 저장되면 음성으로 센다.
class VoiceSignal extends UsabilitySignal {
  const VoiceSignal();
}

/// 방금 저장한 것을 되돌리거나 고쳤다.
class CorrectionSignal extends UsabilitySignal {
  const CorrectionSignal();
}

/// 저장 지점과 측정 모드 사이의 얇은 연결 — 저장 지점은 한 줄로 알리기만 한다.
///
/// 측정이 꺼져 있으면 듣는 쪽이 없어 신호는 그냥 버려진다(저장 흐름에 아무 영향이 없다).
/// 리포지토리가 아니라 저장 길(입력바·간편 입력·타일·폼)에서 알리는 이유: 같은
/// insertExpense 라도 어느 길로 왔는지가 측정하려는 값이다.
abstract final class UsabilityProbe {
  static final _signals = StreamController<UsabilitySignal>.broadcast(
    sync: true,
  );

  static Stream<UsabilitySignal> get signals => _signals.stream;

  /// [method] 로 [kinds] 를 저장했다. 빈 목록이면 아무것도 저장하지 않은 것이라 알리지 않는다.
  static void saved(UsabilityMethod method, Iterable<String> kinds) {
    final list = List<String>.unmodifiable(kinds);
    if (list.isEmpty || !_signals.hasListener) return;
    _signals.add(SavedSignal(method, list));
  }

  static void voiceUsed() {
    if (_signals.hasListener) _signals.add(const VoiceSignal());
  }

  static void corrected() {
    if (_signals.hasListener) _signals.add(const CorrectionSignal());
  }
}
