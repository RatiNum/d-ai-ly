// 온디바이스 모델 파일 — 제출 경로는 내려받지 않고, 설정 화면의 내려받기는 끝까지 받은
// 파일만 설치로 친다. 네트워크·모델 엔진은 가짜로 바꿔 끼운다.
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/function_gemma_llm.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/features/input/data/input_submission_controller.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_gemma/flutter_gemma.dart' show InferenceModel;
import 'package:flutter_test/flutter_test.dart';

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);

  final ResponseBody Function() respond;
  int fetches = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    fetches++;
    return respond();
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _body(Stream<Uint8List> bytes, int contentLength) => ResponseBody(
  bytes,
  200,
  headers: {
    Headers.contentLengthHeader: ['$contentLength'],
  },
);

Stream<Uint8List> _bytes(int n) => Stream.value(Uint8List(n));

/// 엔진 없이 '올라간 모델' 자리만 채운다 — 추론을 부르면 던져 빈 결과가 된다.
class _Model implements InferenceModel {
  @override
  dynamic noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Api extends ApiService {
  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => fail('오프라인 제출은 서버를 부르지 않는다');
}

class _Offline extends ConnectivityService {
  @override
  Future<bool> isConnected() async => false;
}

class _Log extends InteractionRepository {
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => 1;
}

void main() {
  late Directory dir;
  late String path;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('fg_model_');
    path = '${dir.path}/models/functiongemma.litertlm';
  });
  tearDown(() => dir.deleteSync(recursive: true));

  FunctionGemmaLlm make(
    _Adapter adapter, {
    int? expectedBytes = 10,
    void Function()? onLoad,
    Duration stallTimeout = const Duration(seconds: 30),
  }) => FunctionGemmaLlm.forTesting(
    modelPath: path,
    dio: Dio()..httpClientAdapter = adapter,
    expectedBytes: expectedBytes,
    stallTimeout: stallTimeout,
    load: (_) async {
      onLoad?.call();
      await Future<void>.delayed(const Duration(milliseconds: 20));
      return _Model();
    },
  );

  group('제출 경로', () {
    test('모델이 없으면 내려받지 않고 바로 빈 결과 — 제출은 규칙 파서로 기록한다', () async {
      final adapter = _Adapter(() => _body(_bytes(10), 10));
      var loads = 0;
      final llm = make(adapter, onLoad: () => loads++);

      expect(await llm.parse('스타벅스에서 4500원 썼어'), isEmpty);

      final applied = <Map<String, dynamic>>[];
      final outcome =
          await InputSubmissionController(
                api: _Api(),
                connectivity: _Offline(),
                onDevice: llm,
                ruleBased: const RuleBasedOfflineLlm(),
                interactions: _Log(),
              )
              .submit(
                text: '스타벅스에서 4500원 썼어',
                contextTab: 'home',
                draftEnabled: false,
                apply: (calls) async => applied.addAll(calls),
                onInputConsumed: () {},
              )
              .timeout(const Duration(seconds: 5));

      expect(outcome.kind, SubmitKind.offlineDone);
      expect(applied.single['name'], 'add_expense');
      expect((applied.single['arguments'] as Map)['amount'], 4500);
      expect(adapter.fetches, 0, reason: '제출이 284MB 를 몰래 받으면 안 된다');
      expect(loads, 0);
      expect(File(path).existsSync(), isFalse);
    });

    test('예전에 잘린 채 남은 파일은 설치로 치지 않고 올리지도 않는다', () async {
      File(path)
        ..createSync(recursive: true)
        ..writeAsBytesSync(Uint8List(4));
      var loads = 0;
      final llm = make(
        _Adapter(() => _body(_bytes(10), 10)),
        onLoad: () => loads++,
      );

      expect(await llm.isAvailable(), isFalse);
      expect(await llm.parse('커피 4500원'), isEmpty);
      expect(loads, 0);

      // 설정 화면에서 다시 받으면 잘린 파일을 갈아 끼운다.
      await llm.downloadModel();
      expect(File(path).lengthSync(), 10);
      expect(await llm.isAvailable(), isTrue);
    });

    test('동시에 들어온 제출은 모델을 한 번만 올린다', () async {
      File(path)
        ..createSync(recursive: true)
        ..writeAsBytesSync(Uint8List(10));
      var loads = 0;
      final llm = make(
        _Adapter(() => fail('설치돼 있으면 받지 않는다')),
        onLoad: () => loads++,
      );

      await Future.wait([llm.parse('커피 4500원'), llm.parse('택시 만원')]);
      expect(loads, 1);
    });
  });

  group('설정 화면의 내려받기', () {
    test('임시 파일에 받아 크기를 확인한 뒤 최종 경로로 옮긴다', () async {
      final llm = make(_Adapter(() => _body(_bytes(10), 10)));
      final progress = <double>[];

      await llm.downloadModel(onProgress: progress.add);

      expect(File(path).lengthSync(), 10);
      expect(File('$path.part').existsSync(), isFalse);
      expect(progress.last, 1.0);
      expect(await llm.isAvailable(), isTrue);
    });

    test('중간에 끊겨 덜 받은 파일은 남기지 않는다', () async {
      // 서버는 10바이트라고 했는데 6바이트에서 연결이 닫혔다.
      final llm = make(
        _Adapter(() => _body(_bytes(6), 10)),
        expectedBytes: null,
      );

      await expectLater(llm.downloadModel(), throwsA(isA<StateError>()));

      expect(File(path).existsSync(), isFalse);
      expect(File('$path.part').existsSync(), isFalse);
      expect(await llm.isAvailable(), isFalse);
    });

    test('배포본 크기와 다른 파일은 받아도 설치하지 않는다', () async {
      final llm = make(_Adapter(() => _body(_bytes(6), 6)));

      await expectLater(llm.downloadModel(), throwsA(isA<StateError>()));
      expect(File(path).existsSync(), isFalse);
    });

    test('멈춘 내려받기는 시간 제한으로 끊고 임시 파일을 지운다', () async {
      final stuck = StreamController<Uint8List>();
      addTearDown(stuck.close);
      stuck.add(Uint8List(3)); // 조금 받고 멈춘다
      final llm = make(
        _Adapter(() => _body(stuck.stream, 10)),
        stallTimeout: const Duration(milliseconds: 100),
      );

      await expectLater(
        llm.downloadModel().timeout(const Duration(seconds: 5)),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.cancel,
          ),
        ),
      );
      expect(File(path).existsSync(), isFalse);
      expect(File('$path.part').existsSync(), isFalse);
    });

    test('동시에 누른 내려받기는 한 번만 받고 둘 다 진행률을 받는다', () async {
      final gate = Completer<void>();
      final adapter = _Adapter(
        () => _body(gate.future.asStream().map((_) => Uint8List(10)), 10),
      );
      final llm = make(adapter);
      final a = <double>[], b = <double>[];

      final first = llm.downloadModel(onProgress: a.add);
      final second = llm.downloadModel(onProgress: b.add);
      gate.complete();
      await Future.wait([first, second]);

      expect(adapter.fetches, 1);
      expect(a.last, 1.0);
      expect(b.last, 1.0);
      expect(File(path).lengthSync(), 10);
    });
  });
}
