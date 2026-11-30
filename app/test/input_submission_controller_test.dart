// 제출 흐름을 **위젯 없이** 검증한다.
//
// bottom_input_bar 에 이 흐름이 살던 동안은 offline_fallback_flow_test 가 위젯을
// 펌프해야 했고, 규칙 파서·상호작용 로깅은 위젯 내부 직접 생성이라 갈아끼울 수
// 없었다. 추출 후에는 협력자 5종을 전부 가짜로 두고 흐름의 계약만 고정한다:
//   · 백엔드 성공 → 반영 + 입력 소비 + source='backend' 로깅
//   · unreachable → 초안 Future 재사용(같은 문장 두 번 추론 금지) 후 강등
//   · 체인 빈손 → 입력 보존(사용자 문장을 잃지 않는다)
//   · 401 → 강등하지 않고 예외 노출(설정 오류가 묻히면 안 된다)
import 'package:daily_app/core/network/gate_denied.dart';
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/features/exhibit/data/exhibit_probe.dart';
import 'package:daily_app/features/input/data/input_submission_controller.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

class _Api extends ApiService {
  _Api({this.result, this.error});

  final Map<String, dynamic>? result;
  final DioException? error;

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    if (error != null) throw error!;
    return result!;
  }
}

class _Link extends ConnectivityService {
  _Link(this.connected);
  final bool connected;

  @override
  Future<bool> isConnected() async => connected;
}

class _OnDevice implements OnDeviceLlm {
  _OnDevice(this.calls);
  final List<Map<String, dynamic>> calls;
  int parseCount = 0;

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    parseCount++;
    return calls;
  }
}

class _Rule extends RuleBasedOfflineLlm {
  const _Rule(this.calls);
  final List<Map<String, dynamic>> calls;

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async => calls;
}

class _Log extends InteractionRepository {
  final entries = <Map<String, Object?>>[];

  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async {
    entries.add({'text': inputText, 'source': source, 'n': functions.length});
    return entries.length;
  }
}

const _call = {
  'name': 'add_expense',
  'arguments': {'amount': 4500},
};

DioException _dioStatus(int code) => DioException(
  requestOptions: RequestOptions(path: '/parse'),
  type: DioExceptionType.badResponse,
  response: Response(
    requestOptions: RequestOptions(path: '/parse'),
    statusCode: code,
  ),
);

void main() {
  InputSubmissionController make({
    _Api? api,
    bool connected = true,
    _OnDevice? onDevice,
    RuleBasedOfflineLlm rule = const _Rule([]),
    _Log? log,
  }) => InputSubmissionController(
    api: api ?? _Api(result: const {'success': true}),
    connectivity: _Link(connected),
    onDevice: onDevice ?? _OnDevice(const []),
    ruleBased: rule,
    interactions: log ?? _Log(),
  );

  test('백엔드 성공 → 반영·입력 소비·backend 로깅·메시지 전달', () async {
    final applied = <List<Map<String, dynamic>>>[];
    final log = _Log();
    var consumed = false;

    final outcome =
        await make(
          api: _Api(
            result: const {
              'success': true,
              'message': '기록했어요',
              'functions_called': [_call],
            },
          ),
          log: log,
        ).submit(
          text: '커피 4500원',
          contextTab: 'expenses',
          draftEnabled: false,
          apply: (calls) async => applied.add(calls),
          onInputConsumed: () => consumed = true,
        );

    expect(outcome.kind, SubmitKind.backendDone);
    expect(outcome.message, '기록했어요');
    expect(consumed, isTrue);
    expect(applied.single.single['name'], 'add_expense');
    expect(log.entries.single['source'], 'backend');
  });

  test('서버가 되물으면 결과에 물은 내용(의도·모자란 값·질문)을 싣는다', () async {
    final outcome =
        await make(
          api: _Api(
            result: const {
              'success': true,
              'needs_clarification': true,
              'message': '어느 목표를 말씀하시는지 알려주세요.',
              'functions_called': [
                {
                  'name': 'request_clarification',
                  'arguments': {
                    'intent': 'reschedule_goal',
                    'missing_fields': ['goal_hint'],
                    'question_ko': '어느 목표를 말씀하시는지 알려주세요.',
                  },
                },
              ],
            },
          ),
        ).submit(
          text: '그거 다음 주로 미뤄줘',
          contextTab: 'goals',
          draftEnabled: false,
          apply: (_) async {},
          onInputConsumed: () {},
        );
    expect(outcome.kind, SubmitKind.backendDone);
    expect(outcome.clarification?.intent, 'reschedule_goal');
    expect(outcome.clarification?.missing, ['goal_hint']);
    expect(outcome.clarification?.question, '어느 목표를 말씀하시는지 알려주세요.');
  });

  test('되묻기가 없으면 결과에도 없다', () async {
    final outcome =
        await make(
          api: _Api(
            result: const {
              'success': true,
              'functions_called': [_call],
            },
          ),
        ).submit(
          text: '커피 4500원',
          contextTab: 'home',
          draftEnabled: false,
          apply: (_) async {},
          onInputConsumed: () {},
        );
    expect(outcome.clarification, isNull);
  });

  test('unreachable(503) → 강등 성공 + 초안 Future 재사용(추론 1회)', () async {
    final onDevice = _OnDevice(const [_call]);
    final log = _Log();
    final applied = <List<Map<String, dynamic>>>[];

    final outcome =
        await make(
          api: _Api(error: _dioStatus(503)),
          onDevice: onDevice,
          log: log,
        ).submit(
          text: '커피 4500원',
          contextTab: 'home',
          draftEnabled: true, // 초안이 먼저 돌기 시작한다
          apply: (calls) async => applied.add(calls),
          onInputConsumed: () {},
        );

    expect(outcome.kind, SubmitKind.offlineFallback);
    expect(applied.single.single['name'], 'add_expense');
    expect(log.entries.single['source'], 'on_device');
    // 초안으로 시작한 추론을 강등이 재사용해야 한다 — 두 번 돌면 배터리·지연 낭비.
    expect(onDevice.parseCount, 1);
  });

  test('링크 없음 + 체인 빈손 → 입력 보존·반영 없음', () async {
    var consumed = false;
    final outcome = await make(connected: false).submit(
      text: '오늘 뭔가 애매한 말',
      contextTab: 'home',
      draftEnabled: false,
      apply: (_) async => fail('빈손인데 반영이 불렸다'),
      onInputConsumed: () => consumed = true,
    );
    expect(outcome.kind, SubmitKind.offlineUnavailable);
    expect(consumed, isFalse, reason: '실패했는데 문장까지 사라지면 다시 타이핑해야 한다');
  });

  test('링크 없음 + 모델 빈손 → 규칙 파서가 이어받는다', () async {
    final applied = <List<Map<String, dynamic>>>[];
    final outcome = await make(connected: false, rule: const _Rule([_call]))
        .submit(
          text: '커피 4500원',
          contextTab: 'home',
          draftEnabled: false,
          apply: (calls) async => applied.add(calls),
          onInputConsumed: () {},
        );
    expect(outcome.kind, SubmitKind.offlineDone);
    expect(applied.single.single['name'], 'add_expense');
  });

  test('401 은 강등하지 않고 그대로 던진다 — 설정 오류가 묻히면 안 된다', () async {
    final onDevice = _OnDevice(const [_call]);
    await expectLater(
      make(
        api: _Api(error: _dioStatus(401)),
        onDevice: onDevice,
      ).submit(
        text: '커피 4500원',
        contextTab: 'home',
        draftEnabled: false,
        apply: (_) async {},
        onInputConsumed: () {},
      ),
      throwsA(isA<DioException>()),
    );
    expect(onDevice.parseCount, 0, reason: '401 에서 온디바이스가 돌면 조용한 강등이다');
  });

  _offlineChainIsolation();
  _gateHandling();
  group('전시 기록', () {
    test('백엔드 경로 — 검증 전 호출과 반영한 호출, 읽은 쪽, 결과를 한 건으로 남긴다', () async {
      ExhibitProbe.resetForTest();
      final got = <Map<String, Object?>>[];
      final sub = ExhibitProbe.events.listen(got.add);
      addTearDown(sub.cancel);
      await make(
        api: _Api(
          result: const {
            'success': true,
            'functions_called': [
              {
                'name': 'add_calendar',
                'arguments': {'title': '회식', 'time': '19:00'},
              },
            ],
          },
        ),
      ).submit(
        text: '금욜 저녁 회식',
        contextTab: 'home',
        draftEnabled: false,
        apply: (_) async {},
        onInputConsumed: () {},
      );
      expect(got, hasLength(1));
      final e = got.single;
      expect(e['type'], 'input');
      expect(e['typed'], '금욜 저녁 회식');
      expect(e['text'], isNot('금욜 저녁 회식')); // 정규화한 문장
      expect(e['path'], 'server');
      expect(e['outcome'], 'backendDone');
      final raw = (e['raw']! as List).single as Map;
      expect((raw['arguments'] as Map)['time'], '19:00');
      // 모델이 지어낸 19:00 은 검증이 지우고 '저녁'의 기본 시각 18:00 을 넣었다 —
      // 원본(raw)은 그대로 남는다.
      final call = (e['calls']! as List).single as Map;
      expect((call['arguments'] as Map)['time'], '18:00');
      expect(e['notes'], isNotEmpty);
    });

    test('체인이 빈손이면 실패로 남는다(호출 없음)', () async {
      final got = <Map<String, Object?>>[];
      final sub = ExhibitProbe.events.listen(got.add);
      addTearDown(sub.cancel);
      await make(connected: false).submit(
        text: '음',
        contextTab: 'home',
        draftEnabled: false,
        apply: (_) async {},
        onInputConsumed: () {},
      );
      expect(got.single['outcome'], 'offlineUnavailable');
      expect(got.single['path'], 'none');
      expect(got.single['calls'], isEmpty);
    });

    test('듣는 쪽이 없으면 아무것도 하지 않는다', () async {
      expect(ExhibitProbe.listening, isFalse);
      await make().submit(
        text: '커피 4500원',
        contextTab: 'home',
        draftEnabled: false,
        apply: (_) async {},
        onInputConsumed: () {},
      );
    });
  });
}

class _ThrowingOnDevice implements OnDeviceLlm {
  int parseCount = 0;

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    parseCount++;
    throw StateError('model load failed');
  }
}

void _offlineChainIsolation() {
  test('온디바이스 모델이 던져도 규칙 파서는 돈다 — 최후 보루가 1차 실패에 가려지지 않는다', () async {
    final applied = <List<Map<String, dynamic>>>[];
    final outcome =
        await InputSubmissionController(
          api: _Api(result: const {'success': true}),
          connectivity: _Link(false),
          onDevice: _ThrowingOnDevice(),
          ruleBased: const _Rule([_call]),
          interactions: _Log(),
        ).submit(
          text: '커피 4500원',
          contextTab: 'home',
          draftEnabled: false,
          apply: (calls) async => applied.add(calls),
          onInputConsumed: () {},
        );
    expect(outcome.kind, SubmitKind.offlineDone);
    expect(applied.single.single['name'], 'add_expense');
  });
}

DioException _gate402({String reason = 'limit_daily'}) {
  final req = RequestOptions(path: '/parse');
  return DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(
      requestOptions: req,
      statusCode: 402,
      data: {
        'detail': {
          'error_code': 'GATE_DENIED',
          'reason': reason,
          'remaining': 0,
          'resets_at': '2026-08-16T00:00:00+00:00',
        },
      },
    ),
  );
}

void _gateHandling() {
  test('402 게이트 거부 + 모델 있음 → 기기에서 처리(gateFallback)', () async {
    final applied = <List<Map<String, dynamic>>>[];
    final outcome =
        await InputSubmissionController(
          api: _Api(error: _gate402()),
          connectivity: _Link(true),
          onDevice: _OnDevice(const [_call]),
          ruleBased: const _Rule([]),
          interactions: _Log(),
        ).submit(
          text: '커피 4500원',
          contextTab: 'home',
          draftEnabled: false,
          apply: (calls) async => applied.add(calls),
          onInputConsumed: () {},
        );
    expect(outcome.kind, SubmitKind.gateFallback);
    expect(outcome.gate?.reason, GateReason.limitDaily);
    expect(applied.single.single['name'], 'add_expense');
  });

  test('402 게이트 거부 + 체인 빈손 → 안내(gateDenied) + 입력 보존', () async {
    var consumed = false;
    final outcome =
        await InputSubmissionController(
          api: _Api(error: _gate402(reason: 'feature_locked')),
          connectivity: _Link(true),
          onDevice: _OnDevice(const []),
          ruleBased: const _Rule([]),
          interactions: _Log(),
        ).submit(
          text: '뭔가 애매한 말',
          contextTab: 'home',
          draftEnabled: false,
          apply: (_) async => fail('빈손인데 반영이 불렸다'),
          onInputConsumed: () => consumed = true,
        );
    expect(outcome.kind, SubmitKind.gateDenied);
    expect(outcome.gate?.reason, GateReason.featureLocked);
    expect(consumed, isFalse, reason: '상한은 내일 풀린다 — 문장을 지우면 다시 타이핑해야 한다');
  });
}
