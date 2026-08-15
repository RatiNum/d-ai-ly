import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/api_service.dart';
import '../core/services/connectivity_service.dart';
import '../core/services/function_gemma_llm.dart';
import '../core/services/on_device_llm.dart';

/// 입력 경로(온라인 /parse ↔ 온디바이스 강등)의 협력자 주입점.
///
/// 이 셋이 위젯 안에서 `ApiService()` 처럼 직접 생성되던 동안은 **강등 흐름 자체를
/// 자동 검증할 수 없었다** — 백엔드를 죽여 놓고 손으로 보는 수밖에 없었고, 그래서
/// "실패 종류에 따라 강등한다"는 규칙이 분류 함수 단위로만 테스트돼 있었다.
/// provider 로 빼면 테스트가 실패하는 백엔드를 끼워 흐름 전체를 돌려볼 수 있다.
final apiServiceProvider = Provider<ApiService>((_) => ApiService());

final connectivityProvider = Provider<ConnectivityService>(
  (_) => ConnectivityService(),
);

/// 온디바이스 1차(FunctionGemma). 모델 미탑재·로드 실패 시 빈 목록을 돌려주므로
/// 호출부는 그대로 규칙 파서로 넘어간다.
final onDeviceLlmProvider = Provider<OnDeviceLlm>(
  (_) => FunctionGemmaLlm.instance,
);
