import 'package:flutter/foundation.dart';

/// 사용성 측정(전시 부스) — 과제 한 번을 어떤 입력 방식으로 끝냈는가.
///
/// 저장이 어느 길로 들어왔는지로 정한다(UsabilityProbe 를 부른 자리). 참가자에게 묻지
/// 않는다 — 진행자가 받아 적으면 틀린다.
enum UsabilityMethod {
  /// 입력바에 친 문장(되묻기 답·칩으로 보낸 문장 포함).
  sentence,

  /// 마이크로 말한 문장 — 저장은 문장과 같은 길이지만 이번 시도에서 마이크를 썼다.
  voice,

  /// 간편 입력 시트(지출·일정·알람).
  quick,

  /// 한 번 눌러 바로 저장하는 타일·칩(자주 쓰는 기록·묶음·즐겨찾기·시간대 제안).
  tile,

  /// 사진(영수증·시간표·포스터·대화 스크린샷)에서 읽어 저장.
  photo,

  /// 그 밖의 저장 — 자세히 입력 폼 등.
  other,

  /// 저장 없이 끝났다(끝내기·건너뛰기).
  none;

  static UsabilityMethod fromName(String? name) => values.firstWhere(
    (m) => m.name == name,
    orElse: () => UsabilityMethod.none,
  );
}

/// 시도가 어떻게 끝났는가.
enum AttemptEnd {
  /// 과제와 같은 종류의 기록이 저장돼 저절로 멈췄다.
  saved,

  /// 진행자가 끝내기를 눌렀다.
  stopped,

  /// 진행자가 건너뛰었다.
  skipped;

  static AttemptEnd fromName(String? name) => values.firstWhere(
    (e) => e.name == name,
    orElse: () => AttemptEnd.stopped,
  );
}

/// 미리 정한 과제 하나. [kind] 는 성공으로 볼 저장 종류(AppliedRecord.kind 와 같은 값).
@immutable
class UsabilityTask {
  const UsabilityTask({
    required this.id,
    required this.ko,
    required this.en,
    required this.kind,
  });

  /// CSV·저장값에 쓰는 고정 id('T1').
  final String id;

  /// 참가자에게 읽어 주는 문장.
  final String ko;
  final String en;

  /// 'expense' | 'calendar' | 'alarm' …
  final String kind;

  String label({required bool korean}) => korean ? ko : en;
}

/// 전시 측정 과제 — 문장·간편 입력·자주 쓰는 기록 타일로 모두 끝낼 수 있는 것만 둔다.
/// 바꾸려면 여기만 고친다(id 는 이미 쌓인 기록과 맞물리니 새 과제에 새 id 를 준다).
const usabilityTasks = <UsabilityTask>[
  UsabilityTask(
    id: 'T1',
    ko: '오늘 스타벅스 4,500원 지출 기록',
    en: 'Log a 4,500 won Starbucks expense today',
    kind: 'expense',
  ),
  UsabilityTask(
    id: 'T2',
    ko: '내일 오후 3시 치과 일정',
    en: 'Dentist tomorrow at 3 PM',
    kind: 'calendar',
  ),
  UsabilityTask(
    id: 'T3',
    ko: '매일 아침 7시 알람',
    en: 'Alarm every day at 7 AM',
    kind: 'alarm',
  ),
  UsabilityTask(
    id: 'T4',
    ko: '어제 점심 김밥 4,000원',
    en: 'Gimbap lunch yesterday, 4,000 won',
    kind: 'expense',
  ),
  UsabilityTask(
    id: 'T5',
    ko: '이번 주 금요일 저녁 회식',
    en: 'Team dinner this Friday evening',
    kind: 'calendar',
  ),
];

/// id 로 과제를 찾는다. 없는 id(코드에서 과제를 뺐다)면 null.
UsabilityTask? usabilityTaskById(String id) {
  for (final t in usabilityTasks) {
    if (t.id == id) return t;
  }
  return null;
}

/// 끝난 시도 한 건 — 결과 화면·CSV 의 한 줄.
@immutable
class UsabilityAttempt {
  const UsabilityAttempt({
    required this.participant,
    required this.taskId,
    required this.method,
    required this.taps,
    required this.startedAt,
    required this.endedAt,
    required this.end,
    this.corrected = false,
    this.wrongSaves = 0,
  });

  final String participant;
  final String taskId;
  final UsabilityMethod method;

  /// 시작부터 저장까지 앱 창 안에서 누른 횟수(측정 패널을 누른 것은 빼고).
  final int taps;
  final DateTime startedAt;
  final DateTime endedAt;
  final AttemptEnd end;

  /// 시도 중이나 저장 직후(다음 시작 전)에 되돌리기·정정을 했다.
  final bool corrected;

  /// 과제와 다른 종류로 저장된 횟수(일정을 넣어야 하는데 지출로 들어간 것 등).
  final int wrongSaves;

  /// 과제와 같은 종류가 저장됐다.
  bool get success => end == AttemptEnd.saved;

  Duration get elapsed => endedAt.difference(startedAt);

  double get seconds => elapsed.inMilliseconds / 1000;

  UsabilityAttempt copyWith({bool? corrected}) => UsabilityAttempt(
    participant: participant,
    taskId: taskId,
    method: method,
    taps: taps,
    startedAt: startedAt,
    endedAt: endedAt,
    end: end,
    corrected: corrected ?? this.corrected,
    wrongSaves: wrongSaves,
  );

  Map<String, Object?> toJson() => {
    'p': participant,
    't': taskId,
    'm': method.name,
    'taps': taps,
    's': startedAt.toIso8601String(),
    'e': endedAt.toIso8601String(),
    'end': end.name,
    'c': corrected,
    'w': wrongSaves,
  };

  /// 깨진 값이면 null(저장값 하나가 망가져도 나머지 기록은 읽는다).
  static UsabilityAttempt? fromJson(Object? json) {
    if (json is! Map) return null;
    final started = DateTime.tryParse('${json['s']}');
    final ended = DateTime.tryParse('${json['e']}');
    final p = json['p'];
    final t = json['t'];
    final taps = json['taps'];
    if (started == null || ended == null || p is! String || t is! String) {
      return null;
    }
    return UsabilityAttempt(
      participant: p,
      taskId: t,
      method: UsabilityMethod.fromName(json['m'] as String?),
      taps: taps is int ? taps : 0,
      startedAt: started,
      endedAt: ended,
      end: AttemptEnd.fromName(json['end'] as String?),
      corrected: json['c'] == true,
      wrongSaves: json['w'] is int ? json['w'] as int : 0,
    );
  }
}
