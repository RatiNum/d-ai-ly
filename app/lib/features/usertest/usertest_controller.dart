import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/network/dio_factory.dart';
import '../../providers/calendar_provider.dart';
import '../exhibit/data/exhibit_probe.dart';
import '../exhibit/data/exhibit_training.dart' show maskPersonal;
import '../usability/data/usability_probe.dart';
import 'data/usertest_plan.dart';
import 'data/usertest_survey.dart';
import 'data/usertest_uploader.dart';
import 'data/usertest_world.dart';

export '../../core/constants/usertest_flag.dart'
    show kUserTestBuild, kUserTestTasks;

enum UtStage { intro, profile, task, rating, free, survey, done }

/// 지금 하고 있는 과제 한 번.
@immutable
class UtRunning {
  const UtRunning({
    required this.startedAt,
    this.taps = 0,
    this.methods = const [],
    this.sentences = 0,
    this.corrected = false,
  });

  final DateTime startedAt;
  final int taps;

  /// 저장이 들어온 길(문장·음성·간편 입력·타일·폼) — 들어온 순서대로.
  final List<String> methods;

  /// 이 과제 동안 입력창에 보낸 문장 수.
  final int sentences;
  final bool corrected;

  UtRunning copyWith({
    int? taps,
    List<String>? methods,
    int? sentences,
    bool? corrected,
  }) => UtRunning(
    startedAt: startedAt,
    taps: taps ?? this.taps,
    methods: methods ?? this.methods,
    sentences: sentences ?? this.sentences,
    corrected: corrected ?? this.corrected,
  );
}

/// 자유 입력 한 건 — 참가자가 '원하는 대로 저장됐나'에 답한다.
@immutable
class UtFreeItem {
  const UtFreeItem({required this.id, required this.typed, this.ok});
  final String id;
  final String typed;
  final bool? ok;
}

@immutable
class UtState {
  const UtState({
    this.loaded = false,
    this.stage = UtStage.intro,
    this.session = '',
    this.taskIndex = 0,
    this.prepared = false,
    this.running,
    this.checking = false,
    this.notFound = false,
    this.lastSuccess,
    this.free = const [],
  });

  final bool loaded;
  final UtStage stage;
  final String session;
  final int taskIndex;

  /// 과제 준비(고칠 일정 넣어 두기 등)가 끝났다 — 그 전에는 시작 버튼을 잠근다.
  final bool prepared;
  final UtRunning? running;
  final bool checking;

  /// '다 했어요'를 눌렀는데 저장된 기록을 찾지 못했다.
  final bool notFound;

  /// 방금 끝낸 과제가 성공이었나(쉬움 정도 화면의 문구).
  final bool? lastSuccess;
  final List<UtFreeItem> free;

  UtTask get task => utTasks[taskIndex.clamp(0, utTasks.length - 1)];
  bool get isRunning => running != null;

  /// 아직 답하지 않은 가장 최근 자유 입력.
  UtFreeItem? get unrated {
    for (final f in free.reversed) {
      if (f.ok == null) return f;
    }
    return null;
  }

  UtState copyWith({
    bool? loaded,
    UtStage? stage,
    String? session,
    int? taskIndex,
    bool? prepared,
    UtRunning? running,
    bool clearRunning = false,
    bool? checking,
    bool? notFound,
    bool? lastSuccess,
    List<UtFreeItem>? free,
  }) => UtState(
    loaded: loaded ?? this.loaded,
    stage: stage ?? this.stage,
    session: session ?? this.session,
    taskIndex: taskIndex ?? this.taskIndex,
    prepared: prepared ?? this.prepared,
    running: clearRunning ? null : (running ?? this.running),
    checking: checking ?? this.checking,
    notFound: notFound ?? this.notFound,
    lastSuccess: lastSuccess ?? this.lastSuccess,
    free: free ?? this.free,
  );
}

/// 웹 사용자 테스트의 진행 — 안내·동의 → 기본 정보 → 과제(시작·판정·쉬움 정도) →
/// 자유 입력 → 설문 → 끝. 모든 단계는 [UtUploader] 로 서버에 남는다.
///
/// 과제 성공은 저장 신호(UsabilityProbe)나 입력(ExhibitProbe)이 들어올 때마다, 그리고
/// '다 했어요'를 눌렀을 때 실제 저장된 기록으로 판정한다.
class UtController extends StateNotifier<UtState> {
  UtController({
    required UtWorld world,
    required UtUploader Function(String session) uploader,
    DateTime Function() clock = DateTime.now,
    Stream<UsabilitySignal>? usability,
    Stream<Map<String, Object?>>? exhibit,
    Duration settle = const Duration(milliseconds: 700),
    Duration pollEvery = const Duration(seconds: 3),
  }) : _world = world,
       _makeUploader = uploader,
       _clock = clock,
       _settle = settle,
       _pollEvery = pollEvery,
       super(const UtState()) {
    _subs = [
      (usability ?? UsabilityProbe.signals).listen(_onUsability),
      (exhibit ?? ExhibitProbe.events).listen(_onExhibit),
    ];
    _load();
  }

  final UtWorld _world;
  final UtUploader Function(String session) _makeUploader;
  final DateTime Function() _clock;
  final Duration _settle;
  final Duration _pollEvery;
  late final List<StreamSubscription<Object?>> _subs;
  UtUploader? _up;
  Timer? _autoTimer;
  Timer? _poll;
  DateTime? _testStartedAt;

  static const _progressKey = 'usertest_progress';

  final _ready = Completer<void>();
  Future<void> get ready => _ready.future;

  UtUploader? get uploader => _up;

  Future<void> _load() async {
    try {
      final p = await SharedPreferences.getInstance();
      final saved = p.getStringList(_progressKey);
      var session = saved != null && saved.isNotEmpty ? saved.first : '';
      var stage = UtStage.intro;
      var index = 0;
      if (saved != null && saved.length >= 3) {
        stage = UtStage.values.firstWhere(
          (s) => s.name == saved[1],
          orElse: () => UtStage.intro,
        );
        index = int.tryParse(saved[2]) ?? 0;
      }
      if (session.isEmpty) session = _newSession();
      // 쉬움 정도에 답하기 전에 창을 닫았으면 그 과제의 다음 과제부터 잇는다.
      if (stage == UtStage.rating) {
        stage = index + 1 < utTasks.length ? UtStage.task : UtStage.free;
        index = (index + 1).clamp(0, utTasks.length - 1);
      }
      _up = _makeUploader(session);
      await _up!.load();
      if (!mounted) return;
      state = state.copyWith(
        loaded: true,
        session: session,
        stage: stage,
        taskIndex: index,
      );
      if (stage == UtStage.task) await _prepare();
    } catch (e) {
      debugPrint('usertest load failed: $e');
      final session = _newSession();
      _up ??= _makeUploader(session);
      if (mounted) state = state.copyWith(loaded: true, session: session);
    } finally {
      if (!_ready.isCompleted) _ready.complete();
    }
  }

  static String _newSession() {
    const chars = 'abcdefghjkmnpqrstuvwxyz23456789';
    final r = Random.secure();
    return List.generate(10, (_) => chars[r.nextInt(chars.length)]).join();
  }

  /// 참가 코드(설문 끝 화면에 보여 준다) — 세션의 앞 6자.
  String get code => state.session.length >= 6
      ? state.session.substring(0, 6).toUpperCase()
      : state.session.toUpperCase();

  Future<void> _saveProgress() async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_progressKey, [
      state.session,
      state.stage.name,
      '${state.taskIndex}',
    ]);
  }

  Future<void> _send(String type, Map<String, Object?> data) async {
    try {
      await _up?.add(type, data);
    } catch (e) {
      debugPrint('usertest send failed: $e');
    }
  }

  // ── 안내·기본 정보 ──────────────────────────────────────────────

  Future<void> acceptConsent(Map<String, Object?> env) async {
    _testStartedAt = _clock();
    state = state.copyWith(stage: UtStage.profile);
    await _send('consent', {'env': env});
    await _saveProgress();
  }

  Future<void> submitProfile({
    required String age,
    required List<String> tools,
    required String frequency,
  }) async {
    await _send('profile', {
      'age': age,
      'tools': tools,
      'frequency': frequency,
    });
    state = state.copyWith(stage: UtStage.task, taskIndex: 0, prepared: false);
    await _saveProgress();
    await _prepare();
  }

  // ── 과제 ───────────────────────────────────────────────────────

  Map<String, Object?> _prepareDetail = const {};

  Future<void> _prepare() async {
    final task = state.task;
    _prepareDetail = const {};
    try {
      final prep = task.prepare;
      if (prep != null) _prepareDetail = await prep(_world, UtDates(_clock()));
    } catch (e) {
      debugPrint('usertest prepare failed: $e');
    }
    if (mounted) state = state.copyWith(prepared: true, notFound: false);
  }

  void startTask() {
    if (state.stage != UtStage.task || state.isRunning || !state.prepared) {
      return;
    }
    state = state.copyWith(
      running: UtRunning(startedAt: _clock()),
      notFound: false,
    );
    // 저장 신호가 없는 길(목표 계획 확정, 목록에서 직접 고치기 등)도 잡도록 몇 초마다 본다.
    _poll?.cancel();
    if (!state.task.needsAnswer && _pollEvery > Duration.zero) {
      _poll = Timer.periodic(_pollEvery, (_) => unawaited(_check(auto: true)));
    }
  }

  /// 앱 화면 안에서 누른 것 하나(과제 안내 영역은 빼고).
  void noteTap() {
    final r = state.running;
    if (r == null) return;
    state = state.copyWith(running: r.copyWith(taps: r.taps + 1));
  }

  void _onUsability(UsabilitySignal s) {
    final r = state.running;
    if (r == null) return;
    switch (s) {
      case SavedSignal(:final method):
        state = state.copyWith(
          running: r.copyWith(methods: [...r.methods, method.name]),
        );
        _scheduleAutoCheck();
      case VoiceSignal():
        state = state.copyWith(
          running: r.copyWith(methods: [...r.methods, 'voice_heard']),
        );
      case CorrectionSignal():
        state = state.copyWith(running: r.copyWith(corrected: true));
        _scheduleAutoCheck();
    }
  }

  void _onExhibit(Map<String, Object?> e) {
    if (!state.loaded) return;
    final type = e['type'];
    final where = switch (state.stage) {
      UtStage.task => state.task.id,
      UtStage.free => 'free',
      _ => state.stage.name,
    };
    if (type == 'input') {
      unawaited(_send('input', {...maskEvent(e), 'where': where}));
      final r = state.running;
      if (r != null) {
        state = state.copyWith(running: r.copyWith(sentences: r.sentences + 1));
        _scheduleAutoCheck();
      } else if (state.stage == UtStage.free) {
        state = state.copyWith(
          free: [
            ...state.free,
            UtFreeItem(
              id: '${e['id']}',
              typed: maskPersonal('${e['typed'] ?? ''}'),
            ),
          ],
        );
      }
    } else if (type == 'fix') {
      unawaited(_send('fix', {...maskEvent(e), 'where': where}));
    }
  }

  void _scheduleAutoCheck() {
    if (state.task.needsAnswer || state.stage != UtStage.task) return;
    _autoTimer?.cancel();
    _autoTimer = Timer(_settle, () => unawaited(_check(auto: true)));
  }

  /// 참가자가 '다 했어요'를 눌렀다.
  Future<void> claimDone() => _check(auto: false);

  Future<void> _check({required bool auto, String? answer}) async {
    final r = state.running;
    if (r == null || state.checking) return;
    state = state.copyWith(checking: true);
    UtCheck result;
    try {
      result = await state.task.check(
        _world,
        UtDates(r.startedAt),
        r.startedAt,
        answer,
      );
    } catch (e) {
      debugPrint('usertest check failed: $e');
      result = UtCheck(false, {'error': '$e'});
    }
    if (!mounted) return;
    state = state.copyWith(checking: false);
    // 판정하는 사이 과제가 끝났거나 바뀌었으면 결과를 버린다(탭 수만 바뀐 것은 같은 과제).
    if (state.running?.startedAt != r.startedAt) return;
    if (answer != null) {
      await _finish(result.ok ? 'answered' : 'answered_wrong', result, answer);
    } else if (result.ok) {
      await _finish(auto ? 'auto' : 'confirmed', result);
    } else if (!auto) {
      state = state.copyWith(notFound: true);
    }
  }

  Future<void> submitAnswer(String answer) =>
      _check(auto: false, answer: maskPersonal(answer.trim()));

  /// 찾지 못했지만 넘어간다 / 처음부터 건너뛴다.
  Future<void> giveUp() async {
    if (state.running == null) {
      state = state.copyWith(running: UtRunning(startedAt: _clock()));
    }
    await _finish(
      state.notFound ? 'unverified' : 'skipped',
      const UtCheck(false),
    );
  }

  Future<void> _finish(String end, UtCheck result, [String? answer]) async {
    final r = state.running;
    if (r == null) return;
    _autoTimer?.cancel();
    _poll?.cancel();
    final now = _clock();
    final task = state.task;
    state = state.copyWith(
      clearRunning: true,
      stage: UtStage.rating,
      lastSuccess: result.ok,
      notFound: false,
      checking: false,
    );
    await _send('task', {
      'id': task.id,
      'end': end,
      'success': result.ok,
      'seconds': now.difference(r.startedAt).inMilliseconds / 1000,
      'taps': r.taps,
      'methods': r.methods,
      'sentences': r.sentences,
      'corrected': r.corrected,
      'detail': result.detail,
      'prepare': _prepareDetail,
      'answer': ?answer,
    });
    await _saveProgress();
  }

  /// 쉬움 정도(1~7)에 답하고 다음으로.
  Future<void> submitEase(int score, String comment) async {
    if (state.stage != UtStage.rating) return;
    await _send('ease', {
      'id': state.task.id,
      'score': score,
      if (comment.trim().isNotEmpty) 'comment': maskPersonal(comment.trim()),
    });
    final next = state.taskIndex + 1;
    if (next < utTasks.length) {
      state = state.copyWith(
        stage: UtStage.task,
        taskIndex: next,
        prepared: false,
      );
      await _saveProgress();
      await _prepare();
    } else {
      state = state.copyWith(stage: UtStage.free);
      await _saveProgress();
    }
  }

  // ── 자유 입력 ──────────────────────────────────────────────────

  Future<void> rateFree(String id, bool ok, {String comment = ''}) async {
    state = state.copyWith(
      free: [
        for (final f in state.free)
          f.id == id ? UtFreeItem(id: f.id, typed: f.typed, ok: ok) : f,
      ],
    );
    await _send('free_rating', {
      'ref': id,
      'ok': ok,
      if (comment.trim().isNotEmpty) 'comment': maskPersonal(comment.trim()),
    });
  }

  Future<void> finishFree() async {
    state = state.copyWith(stage: UtStage.survey);
    await _send('free_done', {'count': state.free.length});
    await _saveProgress();
  }

  // ── 설문 ───────────────────────────────────────────────────────

  Future<void> submitSurvey({
    required List<int?> sus,
    required Map<String, int?> custom,
    required String? bestMethod,
    required int? nps,
    required String good,
    required String bad,
    required String wish,
  }) async {
    await _send('survey', {
      'sus': sus,
      'sus_score': susScore(sus),
      'custom': custom,
      'best_method': bestMethod,
      'nps': nps,
      'good': maskPersonal(good.trim()),
      'bad': maskPersonal(bad.trim()),
      'wish': maskPersonal(wish.trim()),
    });
    final started = _testStartedAt;
    await _send('done', {
      if (started != null)
        'minutes': _clock().difference(started).inSeconds / 60,
    });
    state = state.copyWith(stage: UtStage.done);
    await _saveProgress();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    _poll?.cancel();
    for (final s in _subs) {
      s.cancel();
    }
    _up?.dispose();
    super.dispose();
  }
}

/// 입력·정정 기록에서 개인정보처럼 보이는 글자를 가린다(문자열이면 어디든).
Map<String, Object?> maskEvent(Map<String, Object?> e) {
  Object? walk(Object? v) => switch (v) {
    String s => maskPersonal(s),
    Map m => {for (final en in m.entries) '${en.key}': walk(en.value)},
    List l => [for (final x in l) walk(x)],
    _ => v,
  };
  return {for (final en in e.entries) en.key: walk(en.value)};
}

final utControllerProvider = StateNotifierProvider<UtController, UtState>((
  ref,
) {
  return UtController(
    world: DbUtWorld(
      onCalendarChanged: () {
        ref.invalidate(calendarEventsProvider);
        ref.invalidate(todayEventsProvider);
      },
    ),
    uploader: (session) => UtUploader(session: session, dio: sharedDio),
  );
});
