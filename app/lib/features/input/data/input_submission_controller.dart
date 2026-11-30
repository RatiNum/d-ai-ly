import 'dart:async' show unawaited;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../../core/network/backend_failure.dart';
import '../../../core/network/gate_denied.dart';
import '../../../core/services/api_service.dart';
import '../../../core/services/connectivity_service.dart';
import '../../../core/services/expense_category.dart';
import '../../../core/services/on_device_llm.dart';
import '../../../core/services/record_edit_rules.dart';
import '../../../core/services/rule_based_offline_llm.dart';
import '../../../core/services/relative_time.dart';
import '../../../core/services/verification_note.dart';
import '../../exhibit/data/exhibit_probe.dart';
import '../../insights/data/interaction_repository.dart';
import 'backend_harmonizer.dart';
import 'part_of_day_rules.dart';
import 'user_note_rules.dart';
import 'user_notes.dart';
import 'clarification.dart';
import 'input_evidence.dart' show EvidenceOrigin;
import 'input_normalizer.dart';
import 'short_forms.dart';

/// 제출 한 건이 어떻게 끝났는가. 위젯은 이 값을 l10n 문구로 바꿔 보여줄 뿐이다.
enum SubmitKind {
  /// 백엔드가 처리했다(success=true). [SubmitOutcome.message] 가 있으면 우선 표시.
  backendDone,

  /// 백엔드가 응답했지만 거절했다(success=false) — 입력은 이미 소비됐다.
  backendRejected,

  /// 링크 없음 → 온디바이스 체인이 처리했다.
  offlineDone,

  /// 백엔드 장애(unreachable) → 온디바이스 체인이 처리했다.
  offlineFallback,

  /// 링크 없음 + 체인도 빈손 — 입력은 남아 있다(사용자 문장을 잃지 않는다).
  offlineUnavailable,

  /// 백엔드 장애 + 체인도 빈손 — 입력은 남아 있다.
  offlineFallbackFailed,

  /// 서버 게이트 거부(402) → 온디바이스 체인이 처리했다. 상한의 목적은 우리 LLM
  /// 원가 절감이라 기기에서 처리하면 사용자도 안 막히고 목적도 달성된다.
  gateFallback,

  /// 서버 게이트 거부 + 체인 빈손 — 입력은 남아 있다. [SubmitOutcome.gate] 로 사유·
  /// 초기화 시각을 안내한다(에러가 아니라 안내).
  gateDenied,
}

@immutable
class SubmitOutcome {
  const SubmitOutcome(this.kind, {this.message, this.gate, this.clarification});

  final SubmitKind kind;

  /// 백엔드가 준 사용자용 메시지(있을 때만).
  final String? message;

  /// 게이트 거부 상세(gateFallback·gateDenied 일 때만).
  final GateDenied? gate;

  /// 서버가 되물었으면 그 내용(backendDone 일 때만). 같은 응답의 다른 호출은 이미
  /// 반영됐다 — 위젯은 질문과 답 칩을 띄우고 원문을 붙들어 둔다.
  final ClarificationRequest? clarification;
}

/// 자연어 입력 한 건의 제출 흐름 — 온라인 /parse ↔ 온디바이스 강등의 단일 소유자.
///
/// BottomInputBar(413행) 안에 이 흐름이 살던 동안은 규칙 파서가 위젯 내부에서
/// 직접 생성돼 "모델은 있는데 규칙 파서가 틀린" 시나리오를 격리할 수 없었고,
/// 초안 Future 재사용("같은 문장 두 번 추론 안 함") 불변식도 위젯을 펌프해야만
/// 검증됐다. 협력자 5종을 전부 생성자 주입으로 받아 위젯 없이 흐름을 돌린다.
///
/// UI 와의 접점은 콜백 3개뿐이다:
///   · [apply]          — 함수 호출 반영(FunctionDispatcher.applyAll)
///   · [onInputConsumed] — 입력이 소비된 시점(입력창 비우기). 백엔드가 응답했거나
///                         오프라인 체인이 호출을 얻어냈을 때만 불린다.
///   · [onDraft]        — 온디바이스 초안이 먼저 도착했을 때(표시 여부는 위젯 판단)
///
/// 한 인스턴스 = 제출 한 건. 초안 Future 는 인스턴스 상태라 제출 간에 새지 않는다.
class InputSubmissionController {
  InputSubmissionController({
    required this.api,
    required this.connectivity,
    required this.onDevice,
    required this.ruleBased,
    required this.interactions,
    this.openTaskExists,
  });

  final ApiService api;
  final ConnectivityService connectivity;
  final OnDeviceLlm onDevice;
  final RuleBasedOfflineLlm ruleBased;
  final InteractionRepository interactions;

  /// 그 힌트로 찾히는 열린 할 일이 있는가 — 기기 경로의 '헬스 완료'(규칙 파서는 기본
  /// 4함수만 읽는다). null 이면 기기 경로는 할 일을 완료하지 않는다.
  final Future<bool> Function(String hint)? openTaskExists;

  /// 이번 제출의 온디바이스 결과 — 초안 표시와 강등 시 재사용을 겸한다.
  Future<List<Map<String, dynamic>>>? _pendingOnDevice;

  /// 제출이 끝난 뒤 도착한 초안은 버린다(백엔드 결과가 이미 반영됐다).
  bool _settled = false;

  /// 사용자가 친 그대로의 문장 — 기록용. 파서·보정은 정규화한 문장을 받는다.
  String _typed = '';

  /// 이번 제출의 상호작용 기록(기다리지 않고 남긴다). 최근 입력 제안처럼 기록에서
  /// 계산하는 것은 이것이 끝난 뒤 다시 읽는다. 기록하지 않은 제출이면 null.
  Future<void>? get logged => _logged;
  Future<void>? _logged;

  /// 전시 기록용 — 모델이 처음 낸 호출(검증 전), 반영한 호출, 읽은 쪽.
  List<Map<String, dynamic>> _raw = const [];
  List<Map<String, dynamic>> _final = const [];
  String _path = 'none';

  Future<SubmitOutcome> submit({
    required String text,
    required String contextTab,
    required bool draftEnabled,
    required Future<void> Function(List<Map<String, dynamic>> calls) apply,
    required void Function() onInputConsumed,
    void Function(List<Map<String, dynamic>> calls)? onDraft,
    String? correcting,
  }) async {
    // 전시 기록이 꺼져 있으면 ExhibitProbe 가 듣는 쪽이 없어 아무것도 하지 않는다.
    final watch = Stopwatch()..start();
    _raw = const [];
    _final = const [];
    _path = 'none';
    var outcome = 'error';
    try {
      final r = await _submit(
        text: text,
        contextTab: contextTab,
        draftEnabled: draftEnabled,
        apply: apply,
        onInputConsumed: onInputConsumed,
        onDraft: onDraft,
        correcting: correcting,
      );
      outcome = r.kind.name;
      return r;
    } finally {
      ExhibitProbe.input(
        typed: text,
        text: parseInputOf(text),
        tab: contextTab,
        path: _path,
        raw: _raw,
        calls: _final,
        notes: [
          for (final n in _notes)
            {
              'kind': n.kind.name,
              'fn': n.fn,
              'before': n.before,
              'after': n.after,
            },
        ],
        outcome: outcome,
        ms: watch.elapsedMilliseconds,
      );
    }
  }

  Future<SubmitOutcome> _submit({
    required String text,
    required String contextTab,
    required bool draftEnabled,
    required Future<void> Function(List<Map<String, dynamic>> calls) apply,
    required void Function() onInputConsumed,
    void Function(List<Map<String, dynamic>> calls)? onDraft,
    String? correcting,
  }) async {
    _settled = false;
    _pendingOnDevice = null;
    // 기록(최근 입력·회고)에는 사용자가 친 그대로 남긴다 — 정규화는 해석용이다.
    _typed = text;
    // 지저분한 입력('낼3시치과ㄱㄱ', '오후 세 시에 회 의')을 파서가 읽는 꼴로 펴고, 짧게 친
    // 요일('토 7시 영화')도 편다 — 서버·기기 경로와 아래 보정이 모두 같은 문장을 받는다.
    text = parseInputOf(text);
    try {
      // 고치기(근거 보기의 '사실은 이래')는 서버만 한다 — 기기 경로는 이 말을 새 기록으로
      // 읽는다. 닿지 못하면 고치지 않는다(알려 준 말은 이미 기억했다).
      if (correcting != null && !await connectivity.isConnected()) {
        return const SubmitOutcome(SubmitKind.offlineUnavailable);
      }
      // 링크가 아예 없으면 백엔드를 두드릴 이유가 없다(연결 타임아웃 대기 회피).
      if (!await connectivity.isConnected()) {
        return await _offlineChain(
          text,
          contextTab,
          apply,
          onInputConsumed,
          whenDone: SubmitKind.offlineDone,
          whenEmpty: SubmitKind.offlineUnavailable,
        );
      }

      // 선행 초안: 백엔드와 **동시에** 온디바이스를 돌린다. 온디바이스가 먼저
      // 도착하면 확정 전 초안을 알리고(쓰기 없음), 백엔드 응답이 오면 그것으로
      // 대체된다. 늦게 도착하면 아무것도 하지 않으므로 기본 경로를 늦추지 않는다.
      // 부수 효과: 아래 강등 분기가 이 결과를 재사용해 추론을 두 번 돌리지 않는다.
      // 고치기·지우기 문장은 초안을 띄우지 않는다 — 기기 모델은 이 문장을 새 일정으로 읽는다.
      if (draftEnabled && correcting == null && !looksLikeRecordEdit(text)) {
        _startDraft(text, onDraft);
      }

      final Map<String, dynamic> result;
      try {
        result = correcting != null
            ? await api.parseCorrection(
                note: text,
                original: correcting,
                contextTab: contextTab,
              )
            : await api.parse(
                text: text,
                contextTab: contextTab,
                mode: 'coach',
              );
      } on DioException catch (e) {
        if (correcting != null) {
          return const SubmitOutcome(SubmitKind.offlineFallbackFailed);
        }
        // 게이트 거부(402)는 '닿지 못함'보다 먼저 본다 — 강등 판정은 402 를 모른다.
        final gate = GateDenied.tryParse(e);
        if (gate != null) {
          final chained = await _offlineChain(
            text,
            contextTab,
            apply,
            onInputConsumed,
            whenDone: SubmitKind.gateFallback,
            whenEmpty: SubmitKind.gateDenied,
          );
          return SubmitOutcome(chained.kind, gate: gate);
        }
        // 링크가 붙어 있어도 백엔드가 죽어 있거나·깨우는 중이거나·한도를 넘겼으면
        // 사용자 입장에선 오프라인과 다르지 않다. 여기서 강등하지 않으면 모델을
        // 탑재해 두고도 정작 백엔드 장애 때 아무것도 못 한다.
        if (!isBackendUnreachable(e)) rethrow;
        debugPrint('parse unreachable(${e.type}) → 온디바이스 강등: $e');
        return await _offlineChain(
          text,
          contextTab,
          apply,
          onInputConsumed,
          whenDone: SubmitKind.offlineFallback,
          whenEmpty: SubmitKind.offlineFallbackFailed,
        );
      }

      // 백엔드가 응답한(=입력을 소비한) 경우에만 입력창을 비운다.
      onInputConsumed();

      if (result['success'] != true) {
        return SubmitOutcome(
          SubmitKind.backendRejected,
          message: result['message'] as String?,
        );
      }
      final funcs = (result['functions_called'] as List?) ?? const [];
      final raw = funcs
          .map((f) => Map<String, dynamic>.from(f as Map))
          .toList();
      _path = 'server';
      _raw = _copyCalls(raw);
      // 날짜·시각은 온디바이스 경로와 같은 결정적 규칙을 지난다(경로별 결과 차이 방지).
      // 규칙마다 한 일은 근거 보기용으로 함께 받는다(호출 목록은 같다).
      final harmonized = harmonizeBackendCallsWithNotes(raw, text);
      // 알려 준 습관의 시각('치과는 늘 오전 10시')을 문장에 시각이 없을 때 채운다.
      final noted = applyNoteTimes(
        harmonized.calls,
        text,
        correcting == null ? await UserNotes.texts() : const [],
      );
      // 그래도 시각이 없고 때 말만 있으면('오늘 저녁까지') 그 때의 기본 시각을 넣는다.
      final timed = applyPartOfDayTimes(noted.calls, text);
      final calls = timed.calls;
      _final = calls;
      _noteEvidence(
        text,
        EvidenceOrigin.server,
        supersedeRemovedTimes([
          ...harmonized.notes,
          ...noted.notes,
          ...timed.notes,
        ], timed.notes),
      );
      await apply(calls);
      // 프리미엄 기능(회고·패턴 분석)의 재료. 기기 안에만 쌓이고, 실패해도
      // 방금 사용자가 한 작업에는 영향이 없다. 고치기 말은 새 입력이 아니라 남기지 않는다
      // (최근 입력 칩에 '치과는 오전 10시였어'가 뜨지 않게).
      if (correcting == null) {
        unawaited(_logged = _log(text, calls, contextTab, source: 'backend'));
      }
      return SubmitOutcome(
        SubmitKind.backendDone,
        message: result['message'] as String?,
        clarification: ClarificationRequest.fromResponse(result, calls),
      );
    } finally {
      _settled = true;
      _pendingOnDevice = null;
    }
  }

  /// 온디바이스 파싱을 백그라운드로 시작하고, 먼저 끝나면 초안으로 알린다.
  void _startDraft(
    String text,
    void Function(List<Map<String, dynamic>> calls)? onDraft,
  ) {
    final future = onDevice.parse(text, basicOnly: true);
    _pendingOnDevice = future;
    future
        .then((funcs) {
          // 이미 백엔드 응답이 와서 제출이 끝났으면 초안은 의미가 없다(버린다).
          if (_settled || funcs.isEmpty) return;
          onDraft?.call(applyRelativeTime(funcs, text));
        })
        .catchError((Object e) {
          debugPrint('draft 실패(무해): $e');
        });
  }

  /// 온디바이스 체인(FunctionGemma → 규칙 파서)으로 처리를 시도한다.
  ///
  /// 호출을 하나라도 얻어 반영했으면 입력을 소비하고 [whenDone]. 빈손이면
  /// **입력을 그대로 남기고** [whenEmpty] — 사용자가 쓴 문장을 잃지 않게 한다
  /// (실패했는데 문장까지 사라지면 다시 타이핑해야 한다).
  Future<SubmitOutcome> _offlineChain(
    String text,
    String contextTab,
    Future<void> Function(List<Map<String, dynamic>>) apply,
    void Function() onInputConsumed, {
    required SubmitKind whenDone,
    required SubmitKind whenEmpty,
  }) async {
    // 이 경로에 들어온 순간 온디바이스 결과가 '확정'이 된다 — 초안으로 한 번 더
    // 띄우면 반영 직전에 깜빡이기만 한다.
    _settled = true;
    // '<할 일> 완료'는 끝낸 일을 말한 문장이다 — 그 이름의 열린 할 일이 있으면 모델·규칙
    // 파서(기본 4함수만 안다)보다 먼저 완료로 읽는다.
    var funcs = await _completion(text);
    // 근거 보기 — 누가 읽었는가(완료 표현·규칙 파서는 언어 모델이 아니다).
    var origin = EvidenceOrigin.deviceRules;
    final notes = <VerificationNote>[];
    // 이미 저장한 기록 고치기·지우기('치과 4시로 옮겨줘', '방금 거 취소')는 기기 모델보다
    // 먼저 규칙으로 — 기기 모델은 고치기를 배우지 않아 새 일정을 하나 더 만든다.
    if (funcs.isEmpty) funcs = editCallsFromText(text);
    if (funcs.isEmpty) {
      // 선행 초안이 이미 돌고 있으면 그 결과를 쓴다 — 같은 문장을 두 번 추론하지 않는다.
      try {
        funcs =
            await (_pendingOnDevice ?? onDevice.parse(text, basicOnly: true));
      } catch (e) {
        // 1차(모델)가 던져도 2차(규칙 파서)는 돌아야 한다 — 최후 보루가 1차의 실패에
        // 가려지면 오프라인 폴백이 통째로 죽는다.
        debugPrint('on-device parse failed, falling back to rules: $e');
        funcs = const [];
      }
      if (funcs.isNotEmpty) {
        origin = EvidenceOrigin.deviceModel;
        if (onDevice case final VerificationReporter r) {
          notes.addAll(r.notesFor(text));
        }
      }
    }
    if (funcs.isEmpty) {
      funcs = await ruleBased.parse(text, basicOnly: true);
    }
    if (funcs.isEmpty) return SubmitOutcome(whenEmpty);
    _path = switch (origin) {
      EvidenceOrigin.deviceModel => 'device_model',
      _ => 'device_rules',
    };
    _raw = _copyCalls(funcs);
    // 상대 시각은 기기 시계로 — 기기 모델이 '3분 뒤'를 03:00 으로 읽었다(10-03 범위 C).
    final beforeRelative = funcs;
    funcs = applyRelativeTime(funcs, text);
    notes.addAll(relativeTimeNotes(beforeRelative, funcs));
    // 오프라인에서도 알려 준 습관의 시각을 채운다.
    final noted = applyNoteTimes(funcs, text, await UserNotes.texts());
    funcs = noted.calls;
    notes.addAll(noted.notes);
    // 때 말의 기본 시각('저녁' → 18:00)도 서버 경로와 같다.
    final timed = applyPartOfDayTimes(funcs, text);
    funcs = timed.calls;
    notes.addAll(timed.notes);
    // 문장을 그대로 옮긴 일정 제목('아까 카페 갔다왔어')은 서버 경로처럼 다듬는다.
    final tidied = tidyCalendarTitles(funcs, text);
    funcs = tidied.calls;
    notes.addAll(tidied.notes);
    _noteEvidence(text, origin, supersedeRemovedTimes(notes, timed.notes));
    // 기기 경로는 지출 분류를 비워 두는 일이 많다 — 문장 낱말로 채운다(10-06 확인 리허설).
    funcs = fillExpenseCategories(funcs, text);
    _final = funcs;
    onInputConsumed();
    await apply(funcs);
    unawaited(_logged = _log(text, funcs, contextTab, source: 'on_device'));
    return SubmitOutcome(whenDone);
  }

  /// 근거 보기의 재료 — 이번 제출에서 읽은 문장(요일 줄임말을 편 뒤), 읽은 쪽, 보정
  /// 규칙이 남긴 기록. 호출을 반영하지 않은 제출이면 [evidenceText] 가 null 이다.
  String? get evidenceText => _evidenceText;

  /// 사용자가 친 원문(정규화 전) — 근거 보기가 '이렇게 펴서 읽었다'를 밝힌다.
  String get evidenceTyped => _typed;
  EvidenceOrigin get evidenceOrigin => _evidenceOrigin;
  List<VerificationNote> get notes => List.unmodifiable(_notes);
  String? _evidenceText;
  EvidenceOrigin _evidenceOrigin = EvidenceOrigin.server;
  List<VerificationNote> _notes = const [];

  void _noteEvidence(
    String text,
    EvidenceOrigin origin,
    List<VerificationNote> notes,
  ) {
    _evidenceText = text;
    _evidenceOrigin = origin;
    _notes = notes;
  }

  /// 검증 전 호출을 깊이 복사해 둔다 — 보정이 같은 맵을 고쳐 써도 처음 값이 남는다.
  static List<Map<String, dynamic>> _copyCalls(List<Map<String, dynamic>> c) =>
      [
        for (final f in c)
          {
            'name': f['name'],
            'arguments': Map<String, dynamic>.from(
              (f['arguments'] as Map?) ?? const {},
            ),
          },
      ];

  /// '<할 일> 완료' — 그 이름의 열린 할 일이 있을 때만 complete_task 하나.
  Future<List<Map<String, dynamic>>> _completion(String text) async {
    final hint = completionHintOf(text);
    final exists = openTaskExists;
    if (hint == null || exists == null) return const [];
    try {
      if (!await exists(hint)) return const [];
    } catch (e) {
      debugPrint('open task lookup failed: $e');
      return const [];
    }
    return [
      {
        'name': 'complete_task',
        'arguments': {'task_hint': hint},
      },
    ];
  }

  /// 상호작용 1건을 로컬에 남긴다(기록 실패는 조용히 무시 — 부산물이다).
  Future<void> _log(
    String text,
    List<Map<String, dynamic>> calls,
    String contextTab, {
    required String source,
  }) async {
    await interactions.logInteraction(
      inputText: _typed.isEmpty ? text : _typed,
      functions: calls,
      contextTab: contextTab,
      source: source,
    );
  }
}

/// 기기 경로(모델·규칙 파서) 호출에 앱이 덧입히는 결정적 후처리 — 오프라인 체인과
/// 측정 도구(test/tool/noisy_eval_test.dart)가 같은 함수를 지난다.
List<Map<String, dynamic>> postProcessOnDeviceCalls(
  List<Map<String, dynamic>> funcs,
  String text, {
  DateTime? now,
}) {
  // 상대 시각은 기기 시계로 — 기기 모델이 '3분 뒤'를 03:00 으로 읽었다(10-03 범위 C).
  funcs = applyRelativeTime(funcs, text, now: now);
  // 기기 경로는 지출 분류를 비워 두는 일이 많다 — 문장 낱말로 채운다(10-06 확인 리허설).
  return fillExpenseCategories(funcs, text);
}
