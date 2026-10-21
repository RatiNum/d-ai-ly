import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'speech_to_text_voice_input.dart';

/// 듣는 동안 들어오는 글자. [isFinal] 이면 이 세션의 마지막 결과다.
class VoiceTranscript {
  const VoiceTranscript(this.text, {required this.isFinal});

  final String text;
  final bool isFinal;

  @override
  String toString() => 'VoiceTranscript($text, final: $isFinal)';
}

/// 음성 입력이 실패한 까닭. 화면은 종류별로 다른 말을 한다.
enum VoiceError {
  /// 마이크·음성 인식을 쓸 수 없다 — 권한 거부, 엔진 없음, 듣기 시작 실패.
  unavailable,

  /// 아무 말도 알아듣지 못했다(침묵·잡음).
  nothingHeard,
}

class VoiceInputException implements Exception {
  const VoiceInputException(this.error, [this.detail]);

  final VoiceError error;
  final String? detail;

  @override
  String toString() =>
      'VoiceInputException(${error.name}${detail == null ? '' : ': $detail'})';
}

/// 음성 → 글자 관문. 실제 구현은 speech_to_text 플러그인이고, 테스트는 가짜를 끼운다.
///
/// [listen] 한 번이 세션 하나다: 부분 결과가 여러 번, 최종 결과가 한 번 온 뒤 닫힌다.
/// 실패는 [VoiceInputException] 으로 온 뒤 닫힌다. 결과 없이 닫히면 아무 말도 못
/// 알아들은 것이다. 알아들은 글자 말고는 아무것도 밖으로 내보내지 않는다 — 그 글자는
/// 입력바가 평소 경로(/parse)로 보낸다.
abstract class VoiceInput {
  /// 기기에서 음성 인식을 쓸 수 있는가. 처음 부를 때 권한을 묻는다.
  Future<bool> available();

  /// 듣기 시작. [localeId] 는 'ko-KR'·'en-US' 같은 BCP-47 태그.
  Stream<VoiceTranscript> listen({required String localeId});

  /// 듣기를 멈춘다 — 지금까지 말한 것으로 최종 결과가 온 뒤 세션이 닫힌다.
  Future<void> stop();

  /// 듣기를 버린다 — 최종 결과 없이 세션이 닫힌다.
  Future<void> cancel();
}

final voiceInputProvider = Provider<VoiceInput>((ref) {
  final voice = SpeechToTextVoiceInput();
  ref.onDispose(voice.cancel);
  return voice;
});
