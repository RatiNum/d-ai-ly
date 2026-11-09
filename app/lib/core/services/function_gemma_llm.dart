import 'dart:async';
import 'dart:convert' show jsonEncode;
import 'dart:io' show Directory, File;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_gemma/flutter_gemma.dart' hide CancelToken;
import 'package:path_provider/path_provider.dart';

import '../platform/platform_caps.dart';
import '../utils/date_keys.dart';
import 'fg_eval_cases.dart';
import 'korean_datetime.dart';
import 'ios_storage.dart';
import 'on_device_llm.dart';
import 'past_spend.dart';
import 'rule_based_offline_llm.dart';
import 'verification_note.dart';

/// FunctionGemma 270M(LiteRT-LM, q8 ~289MB) 온디바이스 구현 — BASIC 4함수.
///
/// 모델 파일이 앱 지원 디렉터리(`models/functiongemma.litertlm`)에 있을 때만
/// 활성화되고, 없거나 초기화에 실패하면 빈 결과를 돌려 규칙 파서 폴백을 탄다.
/// 내려받기는 설정 화면의 버튼([downloadModel])에서만 한다 — 제출 경로는 받지 않는다.
/// 엔진 등록은 main.dart 의 `FlutterGemma.initialize(inferenceEngines:)` 에서.
class FunctionGemmaLlm implements OnDeviceLlm, VerificationReporter {
  FunctionGemmaLlm._({
    String? modelPath,
    Dio? dio,
    Future<InferenceModel> Function(String path)? load,
    bool? supported,
    int? expectedBytes,
    Duration stallTimeout = const Duration(seconds: 30),
  }) : _pathOverride = modelPath,
       _dio = dio,
       _load = load ?? _loadFromFile,
       _supported = supported,
       _expectedBytes = expectedBytes,
       _stallTimeout = stallTimeout;

  static final FunctionGemmaLlm instance = FunctionGemmaLlm._(
    expectedBytes: _modelUrl == _releaseUrl ? _modelSizeBytes : null,
  );

  /// 테스트용 — 모델 경로·내려받기 클라이언트·로더를 바꿔 끼우고 플랫폼 판정은 건너뛴다.
  @visibleForTesting
  FunctionGemmaLlm.forTesting({
    required String modelPath,
    Dio? dio,
    Future<InferenceModel> Function(String path)? load,
    int? expectedBytes,
    Duration stallTimeout = const Duration(seconds: 30),
  }) : this._(
         modelPath: modelPath,
         dio: dio,
         load: load,
         supported: true,
         expectedBytes: expectedBytes,
         stallTimeout: stallTimeout,
       );

  final String? _pathOverride;
  final Dio? _dio;
  final Future<InferenceModel> Function(String path) _load;
  final bool? _supported;

  /// 완전한 모델 파일의 크기. null 이면(개발용 URL) 비어 있지 않으면 된다.
  final int? _expectedBytes;

  /// 이만큼 아무것도 받지 못하면 내려받기를 끊는다(연결 대기 포함).
  final Duration _stallTimeout;

  bool get _onDevice => _supported ?? PlatformCaps.onDeviceModel;

  /// main 에서 주입되는 FlutterGemma.initialize() Future — 사용 전 완료 대기.
  static Future<void>? gemmaReady;

  /// 평가/테스트용 '오늘' 고정(도전 세트 기대값과 앵커 일치). null 이면 실제 시각.
  @visibleForTesting
  static DateTime? debugNow;
  static DateTime get _now => debugNow ?? DateTime.now();

  static const _fileName = 'functiongemma.litertlm';

  InferenceModel? _model;
  bool _initFailed = false;

  /// 진행 중인 모델 올리기·내려받기 — 동시에 불러도 하나를 함께 기다린다.
  Future<InferenceModel?>? _loading;
  Future<void>? _downloading;
  final _progressListeners = <void Function(double progress)>[];

  /// [reset] 마다 바뀐다 — 그 전에 시작한 올리기의 결과는 버린다.
  int _generation = 0;

  /// BASIC 4함수 도구 정의 — backend/functions.py 와 동일 스키마(영문 요약).
  /// eKV 1024 컨텍스트 제약으로 설명은 최소화한다.
  static final List<Tool> _tools = [
    const Tool(
      name: 'add_calendar',
      description: 'Add a calendar event on a specific date.',
      parameters: {
        'type': 'object',
        'properties': {
          'title': {'type': 'string', 'description': 'Event title.'},
          'date': {'type': 'string', 'description': 'Date YYYY-MM-DD.'},
          'time': {'type': 'string', 'description': 'Time HH:MM 24h.'},
          'alarm_yn': {
            'type': 'integer',
            'description': '1 to set alarm, else 0.',
          },
        },
        'required': ['title', 'date'],
      },
    ),
    const Tool(
      name: 'set_alarm',
      description: 'Set a (repeating) alarm at a time of day.',
      parameters: {
        'type': 'object',
        'properties': {
          'label': {'type': 'string', 'description': 'Alarm label.'},
          'time': {'type': 'string', 'description': 'Time HH:MM 24h.'},
          'repeat': {
            'type': 'string',
            'description': 'daily, weekdays, weekly...',
          },
        },
        'required': ['label', 'time'],
      },
    ),
    const Tool(
      name: 'add_expense',
      description: 'Record a spending/expense.',
      parameters: {
        'type': 'object',
        'properties': {
          'amount': {
            'type': 'number',
            'description': 'Amount in KRW, digits only.',
          },
          'category': {
            'type': 'string',
            'description': 'e.g. food, transport.',
          },
          'merchant': {'type': 'string', 'description': 'Store name.'},
          'date': {
            'type': 'string',
            'description': 'Date YYYY-MM-DD if mentioned.',
          },
        },
        'required': ['amount'],
      },
    ),
    const Tool(
      name: 'add_income',
      description: 'Record an income.',
      parameters: {
        'type': 'object',
        'properties': {
          'amount': {
            'type': 'number',
            'description': 'Amount in KRW, digits only.',
          },
          'category': {
            'type': 'string',
            'description': 'e.g. salary, allowance.',
          },
          'is_recurring': {
            'type': 'integer',
            'description': '1 if monthly recurring.',
          },
        },
        'required': ['amount'],
      },
    ),
  ];

  static const Set<String> _allowed = {
    'add_calendar',
    'set_alarm',
    'add_expense',
    'add_income',
  };

  Future<String> modelPath() async {
    if (_pathOverride != null) return _pathOverride;
    final dir = await getApplicationSupportDirectory();
    return '${dir.path}/models/$_fileName';
  }

  /// 모델이 설치돼 있는가(= 온디바이스 경로 사용 가능 여부).
  Future<bool> isAvailable() async {
    if (!_onDevice) return false;
    try {
      // await 없이 반환하면 비동기 실패가 이 catch 를 통과해 버린다.
      return await _installed(await modelPath());
    } catch (_) {
      return false;
    }
  }

  /// 끝까지 받은 모델 파일인가. 크기가 다르면(예전 버전이 최종 경로에 남긴 잘린
  /// 파일) 설치로 치지 않는다 — 설정 화면이 다시 [내려받기]를 보여 준다.
  Future<bool> _installed(String path) async {
    final f = File(path);
    if (!await f.exists()) return false;
    final bytes = await f.length();
    return _expectedBytes == null ? bytes > 0 : bytes == _expectedBytes;
  }

  /// 모델 배포 URL — 기본은 GitHub Release(정식), dart-define 으로 오버라이드
  /// 가능(개발: adb reverse 로컬 서버 등).
  static const String _releaseUrl =
      'https://github.com/RatiNum/d-ai-ly-models/releases/download/'
      'functiongemma-ko-v3/functiongemma-ko_q8_ekv1024.litertlm';
  static const String _modelUrl = String.fromEnvironment(
    'FG_MODEL_URL',
    defaultValue: _releaseUrl,
  );

  /// 배포본(_releaseUrl)의 크기.
  static const int _modelSizeBytes = 284277120;

  /// 모델 파일을 내려받는다 — 설정 화면의 버튼만 부른다. 디렉터리·내려받기·백업
  /// 제외 3단계의 단일 구현이다(복제돼 있던 동안 iOS 백업 제외가 한쪽만 고쳐졌다).
  ///
  /// [onProgress] 는 0~1(총 크기 미상이면 배포본 크기 기준 추정). 이미 받는 중이면
  /// 새로 받지 않고 그 내려받기를 함께 기다린다.
  /// 임시 파일(`.part`)에 받아 크기를 확인한 뒤에야 최종 경로로 옮긴다 — 끊기거나
  /// 잘린 파일이 '설치됨'으로 보이지 않게. 실패하면 임시 파일을 지운다.
  /// [_stallTimeout] 동안 아무것도 받지 못하면 끊는다.
  /// 이 함수는 [reset] 을 부르지 않는다 — 설정 화면이 받은 뒤 부른다.
  Future<void> downloadModel({void Function(double progress)? onProgress}) {
    if (onProgress != null) _progressListeners.add(onProgress);
    return _downloading ??= _download().whenComplete(() {
      _downloading = null;
      _progressListeners.clear();
    });
  }

  Future<void> _download() async {
    final path = await modelPath();
    final part = File('$path.part');
    await Directory(File(path).parent.path).create(recursive: true);
    final cancel = CancelToken();
    Timer? stall;
    void watch() {
      stall?.cancel();
      stall = Timer(_stallTimeout, () => cancel.cancel('download stalled'));
    }

    try {
      var announced = -1;
      watch();
      // 외부 CDN(GitHub Release)이라 백엔드 헤더가 필요 없고 대용량이라 타임아웃
      // 정책도 다르다 — sharedDio 대신 생 Dio(architecture_test 허용 목록).
      await (_dio ?? Dio()).download(
        _modelUrl,
        part.path,
        cancelToken: cancel,
        onReceiveProgress: (got, total) {
          watch();
          announced = total;
          final t = total > 0 ? total : (_expectedBytes ?? _modelSizeBytes);
          for (final listener in List.of(_progressListeners)) {
            listener(got / t);
          }
        },
      );
      stall?.cancel();
      final bytes = await part.length();
      if (bytes == 0 ||
          (announced > 0 && bytes != announced) ||
          (_expectedBytes != null && bytes != _expectedBytes)) {
        throw StateError('model download incomplete: $bytes bytes');
      }
      // Windows 의 rename 은 있는 파일을 덮어쓰지 않는다(예전의 잘린 파일).
      final target = File(path);
      if (await target.exists()) await target.delete();
      await part.rename(path);
    } catch (_) {
      stall?.cancel();
      try {
        if (await part.exists()) await part.delete();
      } catch (_) {} // Dio 가 먼저 지웠을 수 있다
      rethrow;
    }
    // iOS: 284MB 를 iCloud 백업에서 뺀다(재다운로드 가능한 데이터).
    await IosStorage.excludeFromBackup(path);
  }

  /// 모델 파일 삭제·교체 후 재초기화 허용.
  Future<void> reset() async {
    _generation++;
    _loading = null;
    try {
      await _model?.close();
    } catch (_) {}
    _model = null;
    _initFailed = false;
  }

  /// 설치된 모델을 한 번만 올린다. 설치돼 있지 않으면 **내려받지 않고** null —
  /// 호출부(입력 제출의 오프라인 체인)가 곧바로 규칙 파서로 넘어간다.
  Future<InferenceModel?> _ensureModel() {
    if (_model != null) return Future.value(_model);
    if (_initFailed) return Future.value(null);
    final pending = _loading;
    if (pending != null) return pending;
    late final Future<InferenceModel?> loading;
    loading = _loadInstalled().whenComplete(() {
      if (identical(_loading, loading)) _loading = null;
    });
    return _loading = loading;
  }

  Future<InferenceModel?> _loadInstalled() async {
    final generation = _generation;
    try {
      final path = await modelPath();
      if (!await _installed(path)) return null; // 미설치 — 규칙 파서 폴백
      debugPrint('FunctionGemma: loading $path');
      final model = await _load(path);
      if (generation != _generation) return null; // 그사이 삭제·교체됐다
      debugPrint('FunctionGemma: model ready');
      return _model = model;
    } catch (e) {
      debugPrint('FunctionGemma init failed: $e');
      if (generation == _generation) _initFailed = true;
      return null;
    }
  }

  static Future<InferenceModel> _loadFromFile(String path) async {
    await (gemmaReady ?? Future<void>.value());
    await FlutterGemma.installModel(
      modelType: ModelType.functionGemma,
      fileType: ModelFileType.litertlm,
    ).fromFile(path).install();
    return FlutterGemma.getActiveModel(maxTokens: 1024);
  }

  /// 개발용 스모크 테스트(--dart-define=FG_SMOKE=true): 한국어 대표 입력을
  /// 온디바이스로 파싱해 logcat 으로 결과를 확인한다(IME 없이 E2E 검증).
  static Future<void> maybeRunSmokeTest() async {
    const enabled = bool.fromEnvironment('FG_SMOKE');
    if (!enabled) return;
    const cases = [
      '스타벅스에서 4500원 썼어',
      '내일 오후 3시에 팀 회의 있어',
      '매일 아침 7시에 기상 알람 맞춰줘',
      '매월 25일에 월급 300만원 들어와',
      // 멀티 호출 + 무호출(도전 세트 대표)
      '내일 오후 2시에 병원 예약 잡고 어제 약값 12000원도 기록해줘',
      '오늘 날씨 진짜 좋다',
    ];
    for (final c in cases) {
      final r = await instance.parse(c);
      debugPrint('FG_SMOKE ▶ $c → $r');
    }
    debugPrint('FG_SMOKE done');
  }

  /// 도전 52케이스 온디바이스 일괄 평가(--dart-define=FG_EVAL=true).
  /// 실배포 q8 양자화본의 열화 측정용 — 결과는 logcat JSON 라인으로 출력하고
  /// PC 의 finetune/score_device_eval.py 가 채점한다(기대값 앵커 2026-08-10 고정).
  static Future<void> maybeRunChallengeEval() async {
    const enabled = bool.fromEnvironment('FG_EVAL');
    if (!enabled) return;
    // 평가도 내려받지 않는다 — 설정 화면에서 받아 둔 모델로만 잰다.
    if (!await instance.isAvailable()) {
      // ignore: avoid_print
      print('FG_EVAL skipped: model not installed');
      return;
    }
    debugNow = DateTime(2026, 8, 10);
    // 모델 로드를 첫 케이스 지연에서 빼려고 한 번 먼저 돌린다(출력 안 함).
    try {
      await instance.parse('워밍업');
    } catch (_) {}
    for (var i = 0; i < fgEvalCases.length; i++) {
      final input = fgEvalCases[i];
      List<Map<String, dynamic>> calls;
      List<Map<String, dynamic>> chain = const [];
      Map<String, dynamic> trace;
      // ms = 앱이 실제로 겪는 parse 한 번의 지연(절 분할 재질의 포함). trace 는 재지
      // 않는다 — 같은 추론을 한 번 더 도는 계측용이라 지연에 넣으면 두 배가 된다.
      final sw = Stopwatch();
      try {
        sw.start();
        // calls = 앱이 실제로 돌려주는 최종값(채점 기준).
        // trace = 중간 산출 — 재시도 정책을 오프라인에서 갈아 끼워 비교하기
        // 위해 함께 남긴다(replay_device_policy.py). 추론이 두 배로 들지만
        // 정책 실험 한 번당 기기 재실행을 통째로 아낀다.
        calls = await instance.parse(input);
        sw.stop();
        // chain = 앱 오프라인 체인의 값 — 모델이 빈손이면 규칙 파서가 받는다
        // (input_submission_controller 의 _offlineChain). calls 는 모델 단독 점수다.
        chain = calls.isNotEmpty
            ? calls
            : await RuleBasedOfflineLlm(now: _now).parse(input);
        trace = await instance._parseTrace(input);
      } catch (e) {
        calls = const [];
        trace = const {'whole': [], 'clauses': [], 'segments': []};
        debugPrint('FG_EVAL case $i error: $e');
      }
      // debugPrint 는 긴 줄을 감아 JSON 이 깨지므로 print 사용.
      // ignore: avoid_print
      print(
        'FG_EVAL#$i ${jsonEncode({'input': input, 'calls': calls, 'chain': chain, 'ms': sw.elapsedMilliseconds, ...trace})}',
      );
    }
    // ignore: avoid_print
    print('FG_EVAL done ${fgEvalCases.length}');
    debugNow = null;
  }

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    if (!_onDevice) return const [];
    final model = await _ensureModel();
    if (model == null) return const [];

    // 1차: 전체 문장 파싱. 보정 단계가 한 일은 근거 보기용으로 따로 모은다.
    final notes = <VerificationNote>[];
    final whole = await _parseOnce(model, text, notes);
    final segments = intentSegments(text);
    // 호출이 조각보다 적을 때만 조각마다 다시 묻는다 — 모델이 뒤 조각을 놓친 경우.
    List<List<Map<String, dynamic>>>? segCalls;
    if (segments.length > 1 && whole.length < segments.length) {
      segCalls = [
        for (final seg in segments) await _parseOnce(model, seg, notes),
      ];
    }
    final out = assemble(text, whole, segCalls, now: _now, notes: notes);
    _notedText = text;
    _notes = {...notes}.toList();
    return out;
  }

  String? _notedText;
  List<VerificationNote> _notes = const [];

  @override
  List<VerificationNote> notesFor(String text) =>
      text == _notedText ? List.unmodifiable(_notes) : const [];

  /// 모델 출력(통째 질의 [whole], 조각별 질의 [segCalls])을 최종 호출로 묶는다. 추론이
  /// 없는 순수 함수라, 기기 로그(FG_EVAL 의 whole·segments)에 그대로 다시 적용해 정책을
  /// 비교할 수 있다(test/tool/replay_fg_eval_test.dart).
  ///
  /// [reaskAll] 은 비교용 후보 정책이다(앱은 쓰지 않음). 통째 호출 수가 조각 수와 같아도
  /// 조각별 출력이 있고, 조각마다 모델이 무언가를 냈고, 함수 이름 구성이 통째 결과와
  /// 다르면 조각별 결과를 쓴다 — '병원 예약 잡고 약값 기록'에 지출 두 개가 나온 10-05 #0.
  @visibleForTesting
  static List<Map<String, dynamic>> assemble(
    String text,
    List<Map<String, dynamic>> whole,
    List<List<Map<String, dynamic>>>? segCalls, {
    required DateTime now,
    bool reaskAll = false,
    List<VerificationNote>? notes,
  }) {
    final segments = intentSegments(text);

    // 단일 의도인데 호출이 여럿이면 모델이 같은 일정을 두 번 낸 것이다(비교 실험
    // 1·20·43 — 날짜 없는 중복 건). 가장 채워진 호출 하나만 남기고 단일 보정을 다시 건다.
    // 제목·라벨 보정은 한 의도 문장에도 건다 — '금요일 저녁 7시 반 회식'의 제목이
    // '식비'로 나온 10-03 비교 실험(기준일이 바뀌자 270M 출력이 달라졌다).
    if (segments.length == 1) {
      return fixTitlesToSegment(
        dedupeSingleIntent(whole, text),
        text,
        notes: notes,
      );
    }

    if (reaskAll &&
        segCalls != null &&
        whole.length == segments.length &&
        segCalls.every((c) => c.isNotEmpty)) {
      final combined = _combineSegments(segments, segCalls, text, now);
      List<String> names(List<Map<String, dynamic>> cs) =>
          [for (final c in cs) c['name'] as String]..sort();
      if (names(combined).join() != names(whole).join()) return combined;
    }

    // 조각 수와 호출 수가 같으면 순서로 짝지어 조각 문맥으로 보정한다(모델은 문장
    // 순서대로 호출을 낸다). 제목이 조각에 없는 말이면 조각의 명사구로 바꾼다.
    if (whole.length == segments.length) {
      return alignToSegments(whole, segments, now: now);
    }
    if (whole.length > segments.length || segCalls == null) return whole;

    // 호출이 조각보다 적다 — 모델이 뒤 조각을 놓쳤다. 조각별 출력을 쓰고, 모델이
    // 빈손인 조각은 규칙 파서로 받는다. 날짜 없는 조각은 앞 조각의 날짜를 물려받는다.
    final cleaned = _combineSegments(segments, segCalls, text, now);
    return cleaned.length >= whole.length ? cleaned : whole;
  }

  static List<Map<String, dynamic>> _combineSegments(
    List<String> segments,
    List<List<Map<String, dynamic>>> segCalls,
    String text,
    DateTime now,
  ) {
    final combined = <Map<String, dynamic>>[];
    String? prevDate;
    for (var i = 0; i < segments.length; i++) {
      final seg = segments[i];
      final segDate =
          extractKoreanDate(seg, now: now) ??
          relativeToPrevDate(seg, prevDate) ??
          prevDate;
      var calls = dedupeSingleIntent(segCalls[i], seg);
      if (calls.isEmpty) {
        calls = RuleBasedOfflineLlm(
          now: now,
        ).parseSegment(seg, inheritedDate: segDate);
      }
      combined.addAll(
        inheritDate(fixTitlesToSegment(calls, seg), seg, segDate, now: now),
      );
      prevDate = segDate ?? prevDate;
    }
    return dropGhostAmountCalls(combined, text);
  }

  /// 단일 의도 문장의 중복 호출 정리. 같은 함수가 둘 이상이면 인자가 가장 많은 것을
  /// 남기고, 단일 호출 가드로 날짜·시각 보정을 다시 적용한다.
  @visibleForTesting
  static List<Map<String, dynamic>> dedupeSingleIntent(
    List<Map<String, dynamic>> calls,
    String text,
  ) {
    if (calls.length < 2) return calls;
    final names = calls.map((c) => c['name']).toSet();
    if (names.length != 1) return calls;
    Map<String, dynamic> best = calls.first;
    for (final c in calls.skip(1)) {
      final a = (c['arguments'] as Map).values.where((v) => v != null).length;
      final b = (best['arguments'] as Map).values
          .where((v) => v != null)
          .length;
      if (a > b) best = c;
    }
    return [
      instance._fixAndMark(
        best['name'] as String,
        Map<String, dynamic>.from(best['arguments'] as Map),
        text,
        totalCalls: 1,
      ),
    ];
  }

  /// 호출과 조각을 순서로 짝지어 조각 문맥으로 보정한다. 제목이 조각 어디에도 없는
  /// 말이면('회의' → '회고') 조각의 명사구로 바꾼다. 날짜 없는 조각은 앞 조각을 따른다.
  @visibleForTesting
  static List<Map<String, dynamic>> alignToSegments(
    List<Map<String, dynamic>> calls,
    List<String> segments, {
    required DateTime now,
  }) {
    final out = <Map<String, dynamic>>[];
    String? prevDate;
    for (var i = 0; i < calls.length; i++) {
      final seg = segments[i];
      final segDate =
          extractKoreanDate(seg, now: now) ??
          relativeToPrevDate(seg, prevDate) ??
          prevDate;
      final fixed = instance._fixAndMark(
        calls[i]['name'] as String,
        Map<String, dynamic>.from(calls[i]['arguments'] as Map),
        seg,
        totalCalls: 1,
      );
      out.addAll(
        inheritDate(fixTitlesToSegment([fixed], seg), seg, segDate, now: now),
      );
      prevDate = segDate ?? prevDate;
    }
    return out;
  }

  /// 일정 제목이 조각 어디에도 없는 말이면('회식' 조각에 '식비') 조각의 명사구로 바꾼다.
  /// 270M 은 제목을 지어내거나 비슷한 말로 바꾸는 일이 잦다. 알람 라벨도 같다 —
  /// '6시 반 알람도'에 'Alarm green'. 조각의 알람 어휘('알람'·'알림')로 바꾸고, 그것도
  /// 없으면 라벨을 지워 앱의 기본 라벨을 쓰게 한다.
  @visibleForTesting
  static List<Map<String, dynamic>> fixTitlesToSegment(
    List<Map<String, dynamic>> calls,
    String segment, {
    List<VerificationNote>? notes,
  }) {
    final norm = segment.replaceAll(RegExp(r'\s+'), '');
    final out = _fixTitles(calls, segment, norm);
    // 근거 보기 — 바뀐 제목·라벨을 남긴다(같은 길이·순서).
    for (var i = 0; notes != null && i < calls.length; i++) {
      if (identical(calls[i], out[i])) continue;
      final before = callSubject(calls[i]);
      final after = callSubject(out[i]);
      if (before == after) continue;
      notes.add(
        VerificationNote(
          NoteKind.titleFixed,
          fn: out[i]['name'] as String?,
          subject: after,
          before: before,
          after: after,
        ),
      );
    }
    return out;
  }

  static List<Map<String, dynamic>> _fixTitles(
    List<Map<String, dynamic>> calls,
    String segment,
    String norm,
  ) {
    return [
      for (final c in calls)
        if (c['name'] == 'add_calendar' &&
            (c['arguments'] as Map)['title'] is String &&
            !norm.contains(
              ((c['arguments'] as Map)['title'] as String).replaceAll(
                RegExp(r'\s+'),
                '',
              ),
            ))
          {
            'name': c['name'],
            'arguments': {
              ...Map<String, dynamic>.from(c['arguments'] as Map),
              'title':
                  koreanTitleFallback(segment) ??
                  (c['arguments'] as Map)['title'],
            },
          }
        else if (c['name'] == 'set_alarm' &&
            (c['arguments'] as Map)['label'] is String &&
            !norm.contains(
              ((c['arguments'] as Map)['label'] as String).replaceAll(
                RegExp(r'\s+'),
                '',
              ),
            ))
          {
            'name': c['name'],
            'arguments': {
              for (final e in (c['arguments'] as Map).entries)
                if (e.key != 'label') e.key as String: e.value,
              if (RegExp(r'알람|알림').firstMatch(segment) case final m?)
                'label': m.group(0),
            },
          }
        else
          c,
    ];
  }

  /// 조각에 날짜 표현이 없고 물려받을 날짜가 있으면 일정·지출·알람 호출에 넣는다.
  /// 알람은 반복이 아닐 때만 — '동창회 넣고 6시 반 알람도'의 알람은 동창회 날에,
  /// '하루 전 저녁 8시에 알림'은 앞 일정의 전날에(segment 날짜가 이미 그렇게 계산돼 온다).
  @visibleForTesting
  static List<Map<String, dynamic>> inheritDate(
    List<Map<String, dynamic>> calls,
    String segment,
    String? date, {
    DateTime? now,
  }) {
    if (date == null || countKoreanDateExprs(segment) > 0) return calls;
    return [
      for (final c in calls)
        if (c['name'] == 'add_calendar' ||
            c['name'] == 'add_expense' ||
            (c['name'] == 'set_alarm' &&
                (c['arguments'] as Map)['repeat'] == null))
          {
            'name': c['name'],
            'arguments': {
              ...Map<String, dynamic>.from(c['arguments'] as Map),
              // 이미 쓴 돈은 앞 조각의 미래 날짜를 물려받지 않는다(past_spend.dart).
              'date': c['name'] == 'add_expense'
                  ? clampPastSpendDate(date, segment, now ?? _now)
                  : date,
            },
          }
        else
          c,
    ];
  }

  /// 일정 호출의 시각이 문장 어디에도 없는 시면 지운다 — 모델이 '저녁'만 듣고 19:00 을
  /// 채운 것. 백엔드 응답의 harmonizer 와 같은 규칙.
  @visibleForTesting
  static List<Map<String, dynamic>> dropInventedTimes(
    List<Map<String, dynamic>> calls,
    String text, {
    List<VerificationNote>? notes,
  }) {
    final out = [
      for (final c in calls)
        if (c['name'] == 'add_calendar' &&
            (c['arguments'] as Map)['time'] is String &&
            !textMentionsHour(text, (c['arguments'] as Map)['time'] as String))
          {
            'name': c['name'],
            'arguments': {
              for (final e in (c['arguments'] as Map).entries)
                if (e.key != 'time' && e.key != 'ampm_inferred') e.key: e.value,
            },
          }
        else
          c,
    ];
    // 근거 보기 — 지운 시각을 남긴다(같은 길이·순서, 손대지 않은 호출은 같은 객체).
    for (var i = 0; notes != null && i < calls.length; i++) {
      if (identical(calls[i], out[i])) continue;
      notes.add(
        VerificationNote(
          NoteKind.inventedTimeRemoved,
          fn: 'add_calendar',
          subject: callSubject(calls[i]),
          before: (calls[i]['arguments'] as Map)['time'] as String,
        ),
      );
    }
    return out;
  }

  /// 본문에 근거가 없는 금액 호출을 제거.
  ///
  /// 방해 문장에서 모델이 미끼 숫자를 금액으로 오독해 호출을 하나 더 만드는
  /// 실패가 반복된다('5시에 나온' → amount 5000). 본문의 금액 표현과 대조해
  /// 근거 없는 금액 호출만 지운다.
  ///
  /// 가드 두 겹: 본문에 금액 표현이 하나도 없으면 판단 근거가 없으므로 손대지
  /// 않고, 금액 호출이 전부 지워지는 경우에도 적용하지 않는다(최소 1콜 보존).
  /// 한계: [koreanAmountValues] 는 숫자 표기만 잡으므로 한글 수사 금액
  /// ('삼만원')은 근거 집합에 안 잡힌다 — 숫자 금액과 한글 수사 금액이 섞인
  /// 다중 호출에서는 정답 호출을 지울 수 있다.
  @visibleForTesting
  static List<Map<String, dynamic>> dropGhostAmountCalls(
    List<Map<String, dynamic>> calls,
    String text, {
    List<VerificationNote>? notes,
  }) {
    const moneyFns = {'add_expense', 'add_income'};
    final money = [
      for (var i = 0; i < calls.length; i++)
        if (moneyFns.contains(calls[i]['name'])) i,
    ];
    if (money.length < 2) return calls;
    final values = koreanAmountValues(text);
    if (values.isEmpty) return calls;
    final keep = money.where((i) {
      final a = (calls[i]['arguments'] as Map)['amount'];
      return a is num && values.contains(a.toInt());
    }).toSet();
    if (keep.isEmpty || keep.length == money.length) return calls;
    final drop = money.toSet().difference(keep);
    for (final i in drop) {
      notes?.add(
        VerificationNote(
          NoteKind.ghostAmountDropped,
          fn: calls[i]['name'] as String?,
          subject: callSubject(calls[i]),
          before: '${(calls[i]['arguments'] as Map)['amount']}',
        ),
      );
    }
    return [
      for (var i = 0; i < calls.length; i++)
        if (!drop.contains(i)) calls[i],
    ];
  }

  static final _alarmCue = RegExp(r'알람|알림|깨워|기상|울려|타이머|리마인');
  static final _incomeCue = RegExp(r'월급|급여|수입|입금|들어왔|용돈|받았|보너스|상여|환급');
  static final _spendCue = RegExp(r'썼|결제|샀|냈|지출|값|비용|나갔|긁었');
  static final _scheduleVerb = RegExp(r'잡아|넣어|등록|추가|캘린더|일정|예약|스케줄');

  /// 어휘 근거가 없는 종류의 호출을 바로잡는다.
  ///
  /// 비교 실험에서 온디바이스 오답의 최대 원인이 종류 오분류였다 — '내일 오후 3시
  /// 치과'를 알람으로, '3일 뒤 오후 2시 병원'을 지출로. 270M 은 고르기를 자주 틀리므로
  /// 코드가 문장의 어휘로 한 번 더 본다(목표 유형을 제목으로 검증하는 것과 같은 원칙).
  ///   · 돈 어휘·금액이 없는 지출·수입 → 날짜나 시각이 있으면 일정으로, 없으면 버림
  ///   · 알람 어휘가 없는 알람 → 일정으로(라벨을 제목으로)
  ///   · 날짜·시각·일정 동사가 하나도 없는 일정, 또는 잡담·질문 문장의 일정 → 버림
  ///     ('회의 자료 좀 대신 만들어줘', '오늘 점심 뭐 먹지')
  @visibleForTesting
  static List<Map<String, dynamic>> retargetMisclassified(
    List<Map<String, dynamic>> calls,
    String text, {
    List<VerificationNote>? notes,
  }) {
    // 돈 어휘만 있고 금액이 없으면('이번 달 말일 오후 5시 월세 송금') 지출·수입이 될 수
    // 없다 — 금액은 필수인데 문장에 없으니 모델이 지어낸 것이다(10-03 비교 실험 15번:
    // 5만 원). 그런 호출은 날짜·시각이 있으면 일정으로 돌린다.
    final hasMoney = textHasAmount(text);
    final hasAlarm = _alarmCue.hasMatch(text);
    final hasWhen =
        countKoreanDateExprs(text) > 0 || countKoreanTimeExprs(text) > 0;
    final chatter = looksLikeChatter(text);
    final out = <Map<String, dynamic>>[];
    for (final c in calls) {
      final name = c['name'] as String;
      final args = Map<String, dynamic>.from(c['arguments'] as Map);
      // 근거 보기 — 종류를 바꾸거나 버린 호출을 남긴다.
      void note(NoteKind kind) => notes?.add(
        VerificationNote(
          kind,
          fn: name,
          subject: callSubject(c),
          before: args['amount']?.toString(),
        ),
      );
      Map<String, dynamic> asCalendar(String? title) => {
        'name': 'add_calendar',
        'arguments': {
          'title': title ?? koreanTitleFallback(text) ?? text.trim(),
          if (args['time'] is String) 'time': args['time'],
          if (args['date'] is String) 'date': args['date'],
        },
      };
      switch (name) {
        case 'add_expense':
        case 'add_income':
          if (hasMoney) {
            // 수입 어휘만 있고 지출 어휘가 없는 지출은 수입이다('월급 300만원
            // 들어왔어'를 지출(카테고리 급여)로 낸 비교 실험 G4·G5).
            final incomeOnly =
                _incomeCue.hasMatch(text) && !_spendCue.hasMatch(text);
            if (name == 'add_expense' && incomeOnly) {
              note(NoteKind.expenseToIncome);
              out.add({
                'name': 'add_income',
                'arguments': {
                  'amount': args['amount'],
                  if (args['category'] != null) 'category': args['category'],
                  if (RegExp(r'매월|매달|다달이').hasMatch(text)) 'is_recurring': 1,
                },
              });
            } else {
              out.add(c);
            }
          } else if (hasWhen && !chatter) {
            note(NoteKind.amountlessToCalendar);
            out.add(
              asCalendar(
                args['merchant'] as String? ?? koreanTitleFallback(text),
              ),
            );
          } else {
            note(NoteKind.amountlessDropped);
          }
          break;
        case 'set_alarm':
          if (hasAlarm) {
            out.add(c);
          } else if (!chatter) {
            note(NoteKind.alarmToCalendar);
            out.add(
              asCalendar(koreanTitleFallback(text) ?? args['label'] as String?),
            );
          } else {
            note(NoteKind.calendarDropped);
          }
          break;
        case 'add_calendar':
          if (chatter || (!hasWhen && !_scheduleVerb.hasMatch(text))) {
            note(NoteKind.calendarDropped);
            break;
          }
          out.add(c);
          break;
        default:
          out.add(c);
      }
    }
    return out;
  }

  /// 평가 계측용 — 파이프라인의 중간 산출을 그대로 돌려준다.
  ///
  /// [parse] 는 절 분할 재시도 정책까지 적용한 최종값만 주므로, 정책 자체를
  /// 바꿔 보는 실험(재시도를 끄면 방해 문장이 어떻게 되는가)에는 쓸 수 없다.
  /// 전체 문장 결과와 절별 결과를 따로 남겨 두면 PC 쪽 replay_policy.py 가
  /// 추론 없이 임의 정책을 재적용해 채점할 수 있다. FG_EVAL 훅 전용.
  Future<Map<String, dynamic>> _parseTrace(String text) async {
    const empty = <String, dynamic>{'whole': [], 'clauses': [], 'segments': []};
    if (!_onDevice) return empty;
    final model = await _ensureModel();
    if (model == null) return empty;
    final sw = Stopwatch()..start();
    final whole = await _parseOnce(model, text);
    final wholeMs = sw.elapsedMilliseconds;
    final clauses = <Map<String, dynamic>>[];
    for (final c in actionClauses(text)) {
      clauses.add({'text': c, 'calls': await _parseOnce(model, c)});
    }
    // 의도 조각(앱이 실제로 쓰는 분할)마다의 모델 출력과 지연 — 조각을 다시 묻지 않은
    // 문장도 남겨, 정책을 바꿨을 때의 결과와 지연을 기기 없이 계산한다.
    final segments = <Map<String, dynamic>>[];
    final segs = intentSegments(text);
    if (segs.length > 1) {
      for (final seg in segs) {
        sw
          ..reset()
          ..start();
        final calls = await _parseOnce(model, seg);
        segments.add({
          'text': seg,
          'calls': calls,
          'ms': sw.elapsedMilliseconds,
        });
      }
    }
    return {
      'whole': whole,
      'whole_ms': wholeMs,
      'clauses': clauses,
      'segments': segments,
    };
  }

  Future<List<Map<String, dynamic>>> _parseOnce(
    InferenceModel model,
    String text, [
    List<VerificationNote>? notes,
  ]) async {
    try {
      final chat = await model.createChat(
        tools: _tools,
        modelType: ModelType.functionGemma,
        supportsFunctionCalls: true, // 기본 false — 미지정 시 tools 무시됨
        temperature: 0.1,
        topK: 1,
      );
      // 상대 날짜('내일' 등) 환산을 돕기 위해 오늘 날짜를 함께 전달.
      final today = ymd(_now);
      await chat.addQuery(
        Message.text(text: 'Today is $today. $text', isUser: true),
      );
      final calls = <Map<String, dynamic>>[];
      final textBuf = StringBuffer();
      // 에뮬레이터 ARM 변환 실행은 매우 느릴 수 있어 타임아웃을 넉넉히 둔다.
      final stream = chat.generateChatResponseAsync().timeout(
        const Duration(seconds: 180),
        onTimeout: (sink) => sink.close(),
      );
      await for (final r in stream) {
        if (r is TextResponse) {
          textBuf.write(r.token);
        }
        if (r is FunctionCallResponse) {
          calls.add({
            'name': r.name,
            'arguments': Map<String, dynamic>.from(r.args),
          });
        } else if (r is ParallelFunctionCallResponse) {
          for (final c in r.calls) {
            calls.add({
              'name': c.name,
              'arguments': Map<String, dynamic>.from(c.args),
            });
          }
        }
      }
      if (kDebugMode) {
        debugPrint(
          'FunctionGemma raw calls: $calls | text: "${textBuf.toString().trim()}"',
        );
      }
      // 관대 파서: 모델이 call: 대신 declaration: 접두어로 새는 경우를 구제.
      if (calls.isEmpty) {
        calls.addAll(parseLenient(textBuf.toString()));
      }
      // 파인튜닝 데모 함수 등 정의 밖 호출은 걸러내고, 날짜·시각은 코드로 보정.
      // 유령 금액 호출은 보정 이전에 걷어낸다 — 1콜로 줄어야 fixDateTime 의
      // single 가드가 다시 켜져 금액·날짜 덮어쓰기가 살아난다.
      final filtered = dropGhostAmountCalls(
        retargetMisclassified(
          calls.where((c) => _allowed.contains(c['name'])).toList(),
          text,
          notes: notes,
        ),
        text,
        notes: notes,
      );
      return dropInventedTimes(
        filtered
            .map(
              (c) => _fixAndMark(
                c['name'] as String,
                c['arguments'] as Map<String, dynamic>,
                text,
                totalCalls: filtered.length,
                notes: notes,
              ),
            )
            .toList(),
        text,
        notes: notes,
      );
    } catch (e) {
      debugPrint('FunctionGemma parse failed: $e');
      return const [];
    }
  }

  /// FunctionGemma 원시 출력에서 함수 호출을 직접 파싱(폴백).
  /// `<start_function_call>(call|declaration):name{k:<escape>v<escape>,n:123}` 형태.
  @visibleForTesting
  static List<Map<String, dynamic>> parseLenient(String text) {
    final out = <Map<String, dynamic>>[];
    final callRe = RegExp(
      r'<start_function_call>(?:call|declaration):(\w+)\{(.*?)\}(?:<end_function_call>|$)',
      dotAll: true,
    );
    final argRe = RegExp(r'(\w+):(?:<escape>(.*?)<escape>|([-\d.]+))');
    for (final m in callRe.allMatches(text)) {
      final name = m.group(1)!;
      final args = <String, dynamic>{};
      for (final a in argRe.allMatches(m.group(2)!)) {
        final key = a.group(1)!;
        final strVal = a.group(2);
        if (strVal != null) {
          args[key] = strVal;
        } else {
          args[key] = num.tryParse(a.group(3)!) ?? a.group(3);
        }
      }
      out.add({'name': name, 'arguments': args});
    }
    return out;
  }

  /// [fixDateTime] + 오전/오후 추정 표식. 보정 함수 자체는 채점기 미러와 골든으로
  /// 대조되므로 인자 집합을 바꾸지 않고, 표식은 여기서 따로 붙인다(같은 가드).
  Map<String, dynamic> _fixAndMark(
    String name,
    Map<String, dynamic> args,
    String text, {
    required int totalCalls,
    List<VerificationNote>? notes,
  }) {
    final fixed = fixDateTime(
      name,
      args,
      text,
      totalCalls: totalCalls,
      notes: notes,
    );
    if (ampmInferredFor(name, text, totalCalls: totalCalls)) {
      (fixed['arguments'] as Map<String, dynamic>)['ampm_inferred'] = 1;
    }
    return fixed;
  }

  /// 날짜 산술은 270M 이 월말/연말 롤오버에서 틀리므로 결정적 코드로 덮어쓴다.
  /// 단, 안전한 경우에만: 단일 호출이고 해당 표현이 텍스트에 정확히 1개일 때.
  /// (멀티 호출·방해 숫자 문장에서 전역 덮어쓰기가 오히려 오염시키는 것 방지)
  @visibleForTesting
  Map<String, dynamic> fixDateTime(
    String name,
    Map<String, dynamic> args,
    String text, {
    required int totalCalls,
    List<VerificationNote>? notes,
  }) {
    final single = totalCalls == 1;
    // 근거 보기 — 덮어쓴 값을 모델 값과 함께 남긴다(인자 집합은 그대로).
    final subject = callSubject({'arguments': args});
    void note(NoteKind kind, Object? before, Object? after) => notes?.add(
      VerificationNote(
        kind,
        fn: name,
        subject: subject,
        before: before?.toString(),
        after: after?.toString(),
      ),
    );
    if (name == 'add_calendar' || name == 'add_expense') {
      final dateCount = countKoreanDateExprs(text);
      if (single && dateCount == 1) {
        final d = extractKoreanDate(text, now: _now);
        if (d != null) {
          note(NoteKind.dateComputed, args['date'], d);
          args['date'] = d;
        }
      } else if (name == 'add_expense' && dateCount == 0) {
        if (args['date'] != null) {
          note(NoteKind.dateComputed, args['date'], null);
        }
        args.remove('date'); // 환각 방지 — 언급 없으면 오늘로
      }
    }
    if (name == 'add_calendar' || name == 'set_alarm') {
      if (single && countKoreanTimeExprs(text) == 1) {
        final tm = extractKoreanTime(text);
        if (tm != null) {
          note(NoteKind.timeFromRule, args['time'], tm);
          args['time'] = tm;
        }
      }
    }
    // 압축 금액('만 2천원'·'45만원')의 자릿수 산술도 날짜와 같은 이유로 덮어쓴다.
    if (name == 'add_expense' || name == 'add_income') {
      if (single && countKoreanAmountExprs(text) == 1) {
        final a = extractKoreanAmount(text);
        if (a != null) {
          final before = num.tryParse('${args['amount']}');
          note(
            NoteKind.amountComputed,
            before == null ? args['amount'] : before.round(),
            a,
          );
          args['amount'] = a;
        }
      }
    }
    return {'name': name, 'arguments': args};
  }
}
