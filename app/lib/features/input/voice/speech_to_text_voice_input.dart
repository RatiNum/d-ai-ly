import 'dart:async';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

import 'voice_input.dart';

/// speech_to_text 플러그인을 [VoiceInput] 계약에 맞춘다.
///
/// 플러그인의 결과·오류·상태 콜백을 세션 하나의 스트림으로 합친다.
///   · 부분 결과 → 그대로 흘린다.
///   · 최종 결과 → 흘리고 닫는다. stop 뒤에 기기가 최종 결과를 주지 않으면 플러그인이
///     2초 안에 마지막 부분 결과를 최종으로 만들어 준다.
///   · 오류 → [VoiceInputException] 으로 흘리고 닫는다(세션은 한 번 쓰고 버린다).
///   · 결과 없이 'done' → 그냥 닫는다(아무 말도 못 알아들은 것). 이 신호는 Android 가
///     결과 없이 끝날 때(doneNoResult) 오고, 그 밖의 맨 'done' 은 플러그인이 최종 결과를
///     기다리느라 삼킨다.
/// 그래서 듣기가 끝난 뒤 잠시 기다려도 아무것도 오지 않으면 닫는다 — 마이크가 영원히
/// '듣는 중'으로 남지 않게.
class SpeechToTextVoiceInput implements VoiceInput {
  SpeechToTextVoiceInput({SpeechToText? plugin})
    : _plugin = plugin ?? SpeechToText();

  final SpeechToText _plugin;
  StreamController<VoiceTranscript>? _session;
  Timer? _settle;
  bool _ready = false;

  /// 한 세션의 최대 길이와, 말이 끊긴 뒤 스스로 멈추기까지의 시간.
  static const listenFor = Duration(seconds: 60);
  static const pauseFor = Duration(seconds: 3);

  /// 듣기가 끝났다는 신호 뒤 최종 결과도 'done' 도 없이 기다리는 시간(플러그인의 최종
  /// 결과 대기 2초보다 길게).
  static const settleAfterStop = Duration(seconds: 4);

  @override
  Future<bool> available() async {
    if (_ready) return true;
    try {
      _ready = await _plugin.initialize(
        onError: _onError,
        onStatus: _onStatus,
        // 블루투스 헤드셋 권한까지 묻지 않는다 — 마이크 하나면 된다.
        options: [SpeechToText.androidNoBluetooth],
      );
      // 플러그인이 앞서 준비돼 있던 경우에도 콜백은 이 객체의 것이어야 한다.
      _plugin
        ..errorListener = _onError
        ..statusListener = _onStatus;
    } catch (e) {
      debugPrint('voice input unavailable: $e');
      _ready = false;
    }
    return _ready;
  }

  @override
  Stream<VoiceTranscript> listen({required String localeId}) {
    _close(_session);
    final session = StreamController<VoiceTranscript>();
    _session = session;
    unawaited(_start(session, localeId));
    return session.stream;
  }

  Future<void> _start(
    StreamController<VoiceTranscript> session,
    String localeId,
  ) async {
    try {
      if (!await available()) {
        _fail(session, VoiceError.unavailable, 'not available');
        return;
      }
      if (session.isClosed) return; // 준비하는 사이 버렸다
      await _plugin.listen(
        onResult: (r) => _onResult(session, r),
        listenOptions: SpeechListenOptions(
          localeId: localeId,
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.dictation,
          listenFor: listenFor,
          pauseFor: pauseFor,
        ),
      );
    } catch (e) {
      debugPrint('voice listen failed: $e');
      _fail(session, VoiceError.unavailable, '$e');
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _plugin.stop();
    } catch (e) {
      debugPrint('voice stop failed: $e');
      _close(_session);
    }
  }

  @override
  Future<void> cancel() async {
    final session = _session;
    _close(session);
    try {
      await _plugin.cancel();
    } catch (e) {
      debugPrint('voice cancel failed: $e');
    }
  }

  void _onResult(
    StreamController<VoiceTranscript> session,
    SpeechRecognitionResult r,
  ) {
    if (session.isClosed) return;
    final text = r.recognizedWords.trim();
    // 빈 최종 결과는 결과가 없는 것과 같다 — 흘리지 않고 닫는다.
    if (text.isNotEmpty) {
      session.add(VoiceTranscript(text, isFinal: r.finalResult));
    }
    if (r.finalResult) _close(session);
  }

  void _onError(SpeechRecognitionError e) {
    final session = _session;
    if (session == null || session.isClosed) return;
    final kind = switch (e.errorMsg) {
      'error_no_match' || 'error_speech_timeout' => VoiceError.nothingHeard,
      _ => VoiceError.unavailable,
    };
    _fail(session, kind, e.errorMsg);
  }

  void _onStatus(String status) {
    final session = _session;
    if (session == null || session.isClosed) return;
    switch (status) {
      case SpeechToText.doneStatus:
        _close(session);
      case SpeechToText.notListeningStatus:
        _settle?.cancel();
        _settle = Timer(settleAfterStop, () => _close(session));
      case SpeechToText.listeningStatus:
        _settle?.cancel();
    }
  }

  void _fail(
    StreamController<VoiceTranscript> session,
    VoiceError error,
    String detail,
  ) {
    if (session.isClosed) return;
    session.addError(VoiceInputException(error, detail));
    _close(session);
    // 플러그인이 아직 듣고 있으면 버린다 — 다음 세션이 '이미 듣는 중'에 막히지 않게.
    if (_plugin.isListening) unawaited(_plugin.cancel());
  }

  void _close(StreamController<VoiceTranscript>? session) {
    _settle?.cancel();
    _settle = null;
    if (session == null || session.isClosed) return;
    unawaited(session.close());
  }
}
