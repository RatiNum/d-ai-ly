import 'verification_note.dart';

/// 오프라인 폴백용 온디바이스 LLM 인터페이스.
///
/// 구현: FunctionGemma 270M 한국어 파인튜닝(LiteRT-LM, function_gemma_llm.dart)
/// → 실패 시 규칙 파서(rule_based_offline_llm.dart) 체이닝. BASIC 4함수만 처리.
abstract class OnDeviceLlm {
  /// 자연어 → function call 목록 [{name, arguments}]. 미구현 시 빈 목록.
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  });
}

/// 마지막 parse 에서 보정 단계가 무엇을 바꿨는지 알려 주는 구현 — 근거 보기의 재료.
/// 호출 목록은 그대로이고 기록만 따로 낸다.
abstract interface class VerificationReporter {
  /// [text] 를 마지막으로 읽을 때 남긴 기록. 그 문장을 읽은 적이 없으면 빈 목록.
  List<VerificationNote> notesFor(String text);
}
