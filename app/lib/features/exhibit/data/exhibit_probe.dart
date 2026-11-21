import 'dart:async';

/// 전시 기록 — 입력 한 건과 그 뒤의 정정을 듣는 얇은 연결.
///
/// 사용성 측정(UsabilityProbe)과 같은 구조다. 제출·정정 지점은 한 줄로 알리기만 하고,
/// 전시 기록이 꺼져 있으면 듣는 쪽이 없어 그냥 버려진다(저장 흐름에 영향이 없다).
///
/// 사용성 측정은 '몇 번 눌렀나'를 세고, 전시 기록은 '무엇을 쳤고 무엇이 저장됐고 무엇을
/// 고쳤나'를 남긴다 — 전시가 끝난 뒤 평가 세트와 기기 모델 재학습 데이터의 재료다.
abstract final class ExhibitProbe {
  static final _events = StreamController<Map<String, Object?>>.broadcast(
    sync: true,
  );

  static Stream<Map<String, Object?>> get events => _events.stream;

  static bool get listening => _events.hasListener;

  static int _seq = 0;

  /// 가장 최근 입력의 id — 정정은 이 입력에 붙는다(결과 알림의 정정 버튼은 방금 입력의 것).
  static String? _lastInput;

  /// 테스트용 — 순번과 마지막 입력을 비운다.
  static void resetForTest() {
    _seq = 0;
    _lastInput = null;
  }

  /// 입력 한 건이 끝났다.
  ///
  /// [typed] 사용자가 친 그대로, [text] 정규화해 해석에 쓴 문장, [path] 읽은 쪽
  /// ('server' | 'device_model' | 'device_rules' | 'none'), [raw] 모델이 처음 낸 호출
  /// (검증 전), [calls] 검증을 지나 반영한 호출, [notes] 검증이 한 일, [outcome] 결과 종류.
  static void input({
    required String typed,
    required String text,
    required String tab,
    required String path,
    required List<Map<String, dynamic>> raw,
    required List<Map<String, dynamic>> calls,
    required List<Map<String, Object?>> notes,
    required String outcome,
    required int ms,
    DateTime? at,
  }) {
    if (!_events.hasListener) return;
    final now = at ?? DateTime.now();
    final id = '${now.millisecondsSinceEpoch}-${_seq++}';
    _lastInput = id;
    _events.add({
      'type': 'input',
      'id': id,
      'at': now.toIso8601String(),
      'today': _day(now),
      'typed': typed,
      'text': text,
      'tab': tab,
      'path': path,
      'raw': raw,
      'calls': calls,
      'notes': notes,
      'outcome': outcome,
      'ms': ms,
    });
  }

  /// 방금 입력의 결과를 고쳤다. [kind] 는 'ampm' | 'undo' | 'move' | 'clear_end' |
  /// 'category', [detail] 은 바꾸기 전후 값.
  static void corrected(String kind, Map<String, Object?> detail) {
    if (!_events.hasListener) return;
    final now = DateTime.now();
    _events.add({
      'type': 'fix',
      'ref': _lastInput,
      'at': now.toIso8601String(),
      'kind': kind,
      ...detail,
    });
  }

  static String _day(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-'
      '${d.month.toString().padLeft(2, '0')}-'
      '${d.day.toString().padLeft(2, '0')}';
}
