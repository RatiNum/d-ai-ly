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
