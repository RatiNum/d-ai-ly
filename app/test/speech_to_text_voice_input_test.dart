// speech_to_text 플러그인 ↔ VoiceInput 계약.
//
// 가짜 플랫폼으로 결과·오류·상태 신호를 흘려 세션 스트림이 계약대로 흐르는지 본다 —
// 부분 결과 여러 번, 최종 결과 한 번 뒤 닫힘; 오류는 종류별 예외 뒤 닫힘; 결과 없이
// 끝나면 그냥 닫힘. 기기의 권한 창과 실제 인식은 여기서 검증하지 못한다.
import 'dart:async';
import 'dart:convert';

import 'package:daily_app/features/input/voice/speech_to_text_voice_input.dart';
import 'package:daily_app/features/input/voice/voice_input.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:speech_to_text_platform_interface/speech_to_text_platform_interface.dart';

class _FakePlatform extends SpeechToTextPlatform
    with MockPlatformInterfaceMixin {
  bool initResult = true;
  Object? listenError;
  var initialized = 0;
  final localeIds = <String?>[];
  final options = <SpeechListenOptions?>[];
  var stops = 0;
  var cancels = 0;

  @override
  Future<bool> hasPermission() async => initResult;

  @override
  Future<bool> initialize({
    debugLogging = false,
    List<SpeechConfigOption>? options,
  }) async {
    initialized++;
    return initResult;
  }

  @override
  Future<bool> listen({
    String? localeId,
    partialResults = true,
    onDevice = false,
    int listenMode = 0,
    sampleRate = 0,
    SpeechListenOptions? options,
  }) async {
    if (listenError != null) throw listenError!;
    localeIds.add(localeId);
    this.options.add(options);
    onStatus?.call(SpeechToText.listeningStatus);
    return true;
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> cancel() async => cancels++;

  /// 기기가 보내는 결과 그대로의 JSON.
  void result(String words, {required bool isFinal}) => onTextRecognition!(
    jsonEncode(
      SpeechRecognitionResult.init([
        SpeechRecognitionWords(words, null, 1),
      ], isFinal ? ResultType.finalResult : ResultType.partial).toJson(),
    ),
  );

  void error(String msg, {bool permanent = true}) =>
      onError!(jsonEncode(SpeechRecognitionError(msg, permanent).toJson()));

  void status(String s) => onStatus!(s);
}

/// 세션 하나를 구독해 받은 것과 닫힘을 모은다.
class _Taken {
  final events = <VoiceTranscript>[];
  final errors = <Object>[];
  var done = false;

  _Taken(Stream<VoiceTranscript> stream) {
    stream.listen(events.add, onError: errors.add, onDone: () => done = true);
  }

  List<String> get texts => [for (final e in events) e.text];
}

void main() {
  late _FakePlatform platform;
  late SpeechToTextVoiceInput voice;

  setUp(() {
    platform = _FakePlatform();
    SpeechToTextPlatform.instance = platform;
    voice = SpeechToTextVoiceInput(plugin: SpeechToText.withMethodChannel());
  });

  // 플러그인이 건 듣기 타이머를 거둔다.
  tearDown(() => voice.cancel());

  test('요청한 로캘로 받아쓰기를 시작하고, 부분 결과 뒤 최종 결과가 오면 닫힌다', () async {
    final taken = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    expect(platform.initialized, 1);
    expect(platform.localeIds, ['ko-KR']);
    final o = platform.options.single!;
    expect(o.partialResults, isTrue);
    expect(o.cancelOnError, isTrue);
    expect(o.listenMode, ListenMode.dictation);
    expect(o.listenFor, SpeechToTextVoiceInput.listenFor);
    expect(o.pauseFor, SpeechToTextVoiceInput.pauseFor);

    platform.result('커피', isFinal: false);
    platform.result('커피 사천', isFinal: false);
    expect(taken.done, isFalse);
    platform.result('커피 4500', isFinal: true);
    await pumpEventQueue();

    expect(taken.texts, ['커피', '커피 사천', '커피 4500']);
    expect([for (final e in taken.events) e.isFinal], [false, false, true]);
    expect(taken.errors, isEmpty);
    expect(taken.done, isTrue);
  });

  test('두 번째 세션은 처음 준비한 것을 다시 쓴다(권한을 다시 묻지 않는다)', () async {
    _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    platform.result('a', isFinal: true);
    await pumpEventQueue();
    expect(await voice.available(), isTrue);
    _Taken(voice.listen(localeId: 'en-US'));
    await pumpEventQueue();
    expect(platform.initialized, 1);
    expect(platform.localeIds, ['ko-KR', 'en-US']);
  });

  test('준비에 실패하면(권한 거부·엔진 없음) 쓸 수 없다는 오류 뒤 닫히고 듣기는 걸지 않는다', () async {
    platform.initResult = false;
    final taken = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    expect(taken.errors.single, isA<VoiceInputException>());
    expect(
      (taken.errors.single as VoiceInputException).error,
      VoiceError.unavailable,
    );
    expect(taken.done, isTrue);
    expect(platform.localeIds, isEmpty);
    expect(await voice.available(), isFalse, reason: '다음에 누르면 다시 묻는다');
  });

  test('듣기 시작이 던지면 쓸 수 없다는 오류다', () async {
    platform.listenError = StateError('busy');
    final taken = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    expect(
      (taken.errors.single as VoiceInputException).error,
      VoiceError.unavailable,
    );
    expect(taken.done, isTrue);
  });

  test('아무 말도 못 알아들은 오류는 그 종류로 알리고 닫힌다', () async {
    for (final msg in ['error_no_match', 'error_speech_timeout']) {
      final taken = _Taken(voice.listen(localeId: 'ko-KR'));
      await pumpEventQueue();
      platform.error(msg);
      await pumpEventQueue();
      expect(
        (taken.errors.single as VoiceInputException).error,
        VoiceError.nothingHeard,
        reason: msg,
      );
      expect(taken.done, isTrue, reason: msg);
    }
  });

  test('권한·오디오 오류는 쓸 수 없다는 종류다', () async {
    final taken = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    platform.error('error_permission');
    await pumpEventQueue();
    expect(
      (taken.errors.single as VoiceInputException).error,
      VoiceError.unavailable,
    );
    expect(taken.done, isTrue);
  });

  test('결과 없이 끝났다는 신호가 오면 아무것도 흘리지 않고 닫힌다', () async {
    final taken = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    platform.status(SpeechToText.notListeningStatus);
    // 결과가 없을 때 기기(Android)가 보내는 신호. 맨 'done' 은 플러그인이 최종 결과를
    // 기다리느라 삼키고, 그 경우는 아래 기다렸다 닫는 테스트가 덮는다.
    platform.status('doneNoResult');
    await pumpEventQueue();
    expect(taken.events, isEmpty);
    expect(taken.errors, isEmpty);
    expect(taken.done, isTrue);
  });

  test('빈 최종 결과는 결과가 없는 것과 같다', () async {
    final taken = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    platform.result('  ', isFinal: true);
    await pumpEventQueue();
    expect(taken.events, isEmpty);
    expect(taken.done, isTrue);
  });

  test('멈추면 플러그인을 멈추고, 그 뒤에 온 최종 결과까지 흘린 뒤 닫힌다', () async {
    final taken = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    platform.result('커피', isFinal: false);
    await voice.stop();
    expect(platform.stops, 1);
    expect(taken.done, isFalse, reason: '최종 결과를 기다린다');
    platform.result('커피 4500', isFinal: true);
    await pumpEventQueue();
    expect(taken.texts, ['커피', '커피 4500']);
    expect(taken.done, isTrue);
  });

  test('버리면 최종 결과 없이 바로 닫히고 플러그인도 버린다', () async {
    final taken = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    platform.result('커피', isFinal: false);
    await voice.cancel();
    await pumpEventQueue();
    expect(platform.cancels, greaterThanOrEqualTo(1));
    expect(taken.texts, ['커피']);
    expect(taken.done, isTrue);
    // 닫힌 뒤 늦게 온 결과는 버린다.
    platform.result('커피 4500', isFinal: true);
    await pumpEventQueue();
    expect(taken.texts, ['커피']);
  });

  test('새 세션을 열면 앞 세션은 닫힌다', () async {
    final first = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    final second = _Taken(voice.listen(localeId: 'ko-KR'));
    await pumpEventQueue();
    expect(first.done, isTrue);
    expect(second.done, isFalse);
    platform.result('b', isFinal: true);
    await pumpEventQueue();
    expect(first.texts, isEmpty);
    expect(second.texts, ['b']);
  });

  test('듣기가 끝난 뒤 최종 결과도 done 도 오지 않으면 잠시 기다렸다 닫는다', () {
    fakeAsync((async) {
      final taken = _Taken(voice.listen(localeId: 'ko-KR'));
      async.flushMicrotasks();
      platform.status(SpeechToText.notListeningStatus);
      async.elapse(SpeechToTextVoiceInput.settleAfterStop ~/ 2);
      expect(taken.done, isFalse);
      async.elapse(SpeechToTextVoiceInput.settleAfterStop);
      expect(taken.done, isTrue);
      expect(taken.errors, isEmpty);
      unawaited(voice.cancel());
      async.flushMicrotasks();
    });
  });
}
