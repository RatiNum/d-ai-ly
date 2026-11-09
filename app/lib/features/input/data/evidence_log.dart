import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'input_evidence.dart';

/// 최근에 보낸 문장의 근거 — 결과 알림이 닫힌 뒤에도 최근 입력 칩에서 다시 연다.
///
/// 기기 메모리에만 둔다(앱을 다시 켜면 비어 있다). 근거는 그 순간 서버가 준 호출과
/// 보정 기록으로 만든 것이라, 입력 기록에서 다시 만들면 '그때 무엇을 바꿨는지'가
/// 사라진다. 보낸 글자 그대로를 열쇠로 쓴다(최근 입력 칩의 글자와 같다).
class EvidenceLog extends Notifier<Map<String, InputEvidence>> {
  /// 문장 수 상한 — 오래된 것부터 버린다.
  static const limit = 20;

  @override
  Map<String, InputEvidence> build() => const {};

  void add(String submitted, InputEvidence evidence) {
    final key = submitted.trim();
    if (key.isEmpty) return;
    final next = {...state}..remove(key);
    next[key] = evidence;
    while (next.length > limit) {
      next.remove(next.keys.first);
    }
    state = next;
  }

  InputEvidence? of(String submitted) => state[submitted.trim()];
}

final evidenceLogProvider =
    NotifierProvider<EvidenceLog, Map<String, InputEvidence>>(EvidenceLog.new);
