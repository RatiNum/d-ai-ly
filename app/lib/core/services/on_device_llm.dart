/// 오프라인 폴백용 온디바이스 LLM 인터페이스.
///
/// 정식 구현은 FunctionGemma 270M(LiteRT)로 BASIC 4함수만 처리할 예정.
/// 현재는 인터페이스 + 스텁만 제공한다(온라인 경로가 기본).
abstract class OnDeviceLlm {
  /// 자연어 → function call 목록 [{name, arguments}]. 미구현 시 빈 목록.
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  });
}

/// 아직 모델이 탑재되지 않은 단계의 스텁: 항상 빈 결과.
class StubOnDeviceLlm implements OnDeviceLlm {
  const StubOnDeviceLlm();

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    return const [];
  }
}
