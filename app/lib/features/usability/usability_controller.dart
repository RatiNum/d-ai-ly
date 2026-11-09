import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/usability_models.dart';
import 'data/usability_probe.dart';
import 'data/usability_store.dart';

/// 지금 재고 있는 시도 — 끝나면 [UsabilityAttempt] 가 된다.
@immutable
class RunningAttempt {
  const RunningAttempt({
    required this.participant,
    required this.taskId,
    required this.startedAt,
    this.taps = 0,
    this.voice = false,
    this.corrected = false,
    this.wrongSaves = 0,
    this.lastMethod,
  });

  final String participant;
  final String taskId;
  final DateTime startedAt;
  final int taps;

  /// 이번 시도에서 마이크로 문장을 들었다.
  final bool voice;
  final bool corrected;
  final int wrongSaves;

  /// 과제와 다른 종류로 저장된 마지막 길 — 끝내기로 멈추면 이 길을 남긴다.
  final UsabilityMethod? lastMethod;

  RunningAttempt copyWith({
    int? taps,
    bool? voice,
    bool? corrected,
    int? wrongSaves,
    UsabilityMethod? lastMethod,
  }) => RunningAttempt(
    participant: participant,
    taskId: taskId,
    startedAt: startedAt,
    taps: taps ?? this.taps,
    voice: voice ?? this.voice,
    corrected: corrected ?? this.corrected,
    wrongSaves: wrongSaves ?? this.wrongSaves,
    lastMethod: lastMethod ?? this.lastMethod,
  );
}

@immutable
class UsabilityState {
  const UsabilityState({
    this.loaded = false,
    this.enabled = false,
    this.participants = const [],
    this.participant,
    this.taskId = 'T1',
    this.running,
    this.attempts = const [],
  });

  /// 저장값을 읽었다(읽기 전에는 설정 스위치를 잠근다).
  final bool loaded;

  /// 설정의 '사용성 측정' — 켜져 있을 때만 떠 있는 패널이 보인다.
  final bool enabled;
  final List<String> participants;
  final String? participant;
  final String taskId;
  final RunningAttempt? running;

  /// 끝난 시도(오래된 것부터).
  final List<UsabilityAttempt> attempts;

  bool get isRunning => running != null;

  UsabilityTask get task => usabilityTaskById(taskId) ?? usabilityTasks.first;

  UsabilityAttempt? get last => attempts.isEmpty ? null : attempts.last;

  UsabilityState copyWith({
    bool? loaded,
    bool? enabled,
    List<String>? participants,
    String? participant,
    bool clearParticipant = false,
    String? taskId,
    RunningAttempt? running,
    bool clearRunning = false,
    List<UsabilityAttempt>? attempts,
  }) => UsabilityState(
    loaded: loaded ?? this.loaded,
    enabled: enabled ?? this.enabled,
    participants: participants ?? this.participants,
    participant: clearParticipant ? null : (participant ?? this.participant),
    taskId: taskId ?? this.taskId,
    running: clearRunning ? null : (running ?? this.running),
    attempts: attempts ?? this.attempts,
  );
}

/// 사용성 측정의 진행 — 참가자·과제 고르기, 시작·끝내기·건너뛰기, 탭 세기, 저장 감지.
///
/// 저장 감지는 [UsabilityProbe] 신호로 한다. 과제와 같은 종류가 저장되면 그 길(문장·
/// 간편 입력·타일…)을 입력 방식으로 남기고 저절로 멈춘다. 다른 종류가 저장되면 잘못
/// 저장한 횟수만 세고 계속 잰다(참가자가 되돌리고 다시 하는 것까지가 그 과제의 비용이다).
class UsabilityController extends StateNotifier<UsabilityState> {
  UsabilityController({
    UsabilityStore store = const UsabilityStore(),
    DateTime Function() clock = DateTime.now,
    Stream<UsabilitySignal>? signals,
  }) : _store = store,
       _clock = clock,
       super(const UsabilityState()) {
    _sub = (signals ?? UsabilityProbe.signals).listen(_onSignal);
    _load();
  }

  final UsabilityStore _store;
  final DateTime Function() _clock;
  late final StreamSubscription<UsabilitySignal> _sub;

  /// 저장으로 끝난 직후의 시도 — 다음 시작 전까지 되돌리기·정정이 이 시도에 붙는다.
  int? _correctable;

  /// 저장값을 다 읽었는가(테스트가 기다린다).
  Future<void> get ready => _ready.future;
  final _ready = Completer<void>();

  Future<void> _load() async {
    try {
      final enabled = await _store.enabled();
      final participants = await _store.participants();
      final attempts = await _store.attempts();
      if (!mounted) return;
      state = state.copyWith(
        loaded: true,
        // 읽는 사이 스위치를 눌렀으면 그 값을 따른다.
        enabled: state.loaded ? state.enabled : enabled,
        participants: participants,
        participant: participants.isEmpty ? null : participants.last,
        attempts: attempts,
      );
    } catch (e) {
      debugPrint('usability load failed: $e');
      if (mounted) state = state.copyWith(loaded: true);
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  @override
  void dispose() {
    _sub.cancel();
    super.dispose();
  }

  Future<void> setEnabled(bool value) async {
    // 끄면 재던 시도는 버린다(끝나지 않은 시도는 기록이 아니다).
    state = state.copyWith(enabled: value, loaded: true, clearRunning: !value);
    await _store.setEnabled(value);
  }

  /// 다음 번호의 참가자(P1, P2 …)를 만들어 고른다.
  Future<void> addParticipant() async {
    var max = 0;
    for (final id in state.participants) {
      final n = int.tryParse(
        RegExp(r'^P(\d+)$').firstMatch(id)?.group(1) ?? '',
      );
      if (n != null && n > max) max = n;
    }
    await selectParticipant('P${max + 1}');
  }

  /// 참가자를 고른다. 목록에 없는 id(직접 입력)면 더한다. 재는 중에는 바꾸지 않는다.
  Future<void> selectParticipant(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty || state.isRunning) return;
    final known = state.participants.contains(trimmed);
    final participants = known
        ? state.participants
        : [...state.participants, trimmed];
    state = state.copyWith(participants: participants, participant: trimmed);
    if (!known) await _store.setParticipants(participants);
  }

  void selectTask(String taskId) {
    if (state.isRunning || usabilityTaskById(taskId) == null) return;
    state = state.copyWith(taskId: taskId);
  }

  /// 고른 참가자·과제로 재기 시작한다.
  void start() {
    final participant = state.participant;
    if (!state.enabled || participant == null || state.isRunning) return;
    _correctable = null;
    state = state.copyWith(
      running: RunningAttempt(
        participant: participant,
        taskId: state.taskId,
        startedAt: _clock(),
      ),
    );
  }

  /// 앱 창 안에서 누른 것 하나(측정 패널은 빼고 — 패널이 아닌 곳의 Listener 가 부른다).
  void noteTap() {
    final r = state.running;
    if (r == null) return;
    state = state.copyWith(running: r.copyWith(taps: r.taps + 1));
  }

  /// 진행자가 끝낸다 — 성공으로 세지 않는다.
  Future<void> stop() async {
    final r = state.running;
    if (r == null) return;
    await _finish(r, AttemptEnd.stopped, r.lastMethod ?? UsabilityMethod.none);
  }

  /// 진행자가 건너뛴다.
  Future<void> skip() async {
    final r = state.running;
    if (r == null) return;
    await _finish(r, AttemptEnd.skipped, UsabilityMethod.none);
  }

  /// 참가자·시도 기록을 모두 지운다.
  Future<void> clear() async {
    _correctable = null;
    state = state.copyWith(
      participants: const [],
      clearParticipant: true,
      clearRunning: true,
      attempts: const [],
      taskId: usabilityTasks.first.id,
    );
    await _store.clear();
  }

  void _onSignal(UsabilitySignal signal) {
    final r = state.running;
    switch (signal) {
      case SavedSignal(:final method, :final kinds):
        if (r == null) return;
        final expected = usabilityTaskById(r.taskId)?.kind;
        // 문장 길로 저장됐는데 이번 시도에서 마이크를 썼으면 음성이다.
        final used = method == UsabilityMethod.sentence && r.voice
            ? UsabilityMethod.voice
            : method;
        if (expected != null && kinds.contains(expected)) {
          unawaited(_finish(r, AttemptEnd.saved, used));
        } else {
          state = state.copyWith(
            running: r.copyWith(wrongSaves: r.wrongSaves + 1, lastMethod: used),
          );
        }
      case VoiceSignal():
        if (r != null) state = state.copyWith(running: r.copyWith(voice: true));
      case CorrectionSignal():
        if (r != null) {
          state = state.copyWith(running: r.copyWith(corrected: true));
          return;
        }
        final i = _correctable;
        if (i == null || i >= state.attempts.length) return;
        final attempts = [...state.attempts];
        attempts[i] = attempts[i].copyWith(corrected: true);
        state = state.copyWith(attempts: attempts);
        unawaited(_store.setAttempts(attempts));
    }
  }

  Future<void> _finish(
    RunningAttempt r,
    AttemptEnd end,
    UsabilityMethod method,
  ) async {
    final attempt = UsabilityAttempt(
      participant: r.participant,
      taskId: r.taskId,
      method: method,
      taps: r.taps,
      startedAt: r.startedAt,
      endedAt: _clock(),
      end: end,
      corrected: r.corrected,
      wrongSaves: r.wrongSaves,
    );
    final attempts = [...state.attempts, attempt];
    _correctable = end == AttemptEnd.saved ? attempts.length - 1 : null;
    // 다음 과제로 넘겨 둔다(마지막 과제면 그대로) — 진행자가 고르는 손을 던다.
    final i = usabilityTasks.indexWhere((t) => t.id == r.taskId);
    final next = i >= 0 && i + 1 < usabilityTasks.length
        ? usabilityTasks[i + 1].id
        : r.taskId;
    state = state.copyWith(
      attempts: attempts,
      clearRunning: true,
      taskId: next,
    );
    await _store.setAttempts(attempts);
  }
}

/// 측정 시계 — 시작·끝 시각과 패널의 경과 초. 테스트가 바꿔 끼운다.
final usabilityClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);

final usabilityControllerProvider =
    StateNotifierProvider<UsabilityController, UsabilityState>(
      (ref) => UsabilityController(clock: ref.watch(usabilityClockProvider)),
    );
