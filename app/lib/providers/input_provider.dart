import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/api_service.dart';
import '../core/services/connectivity_service.dart';
import '../core/services/function_gemma_llm.dart';
import '../core/services/on_device_llm.dart';
import '../core/services/rule_based_offline_llm.dart';
import '../features/input/data/ampm_correction.dart';
import '../features/input/data/input_suggestions.dart';
import '../features/input/data/record_correction.dart';
import '../features/insights/data/interaction_repository.dart';
import '../features/learning/sources/ampm_learning.dart';
import '../features/learning/sources/input_suggestions_learning.dart';
import 'calendar_provider.dart';
import 'expenses_provider.dart';
import 'settings_provider.dart';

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

/// 온디바이스 2차(규칙 파서). 1차와 달리 위젯 안에서 직접 생성되던 반쪽 주입을
/// 마저 닫는다 — "모델은 있는데 규칙 파서가 틀린" 시나리오를 격리 테스트할 수
/// 있어야 한다.
final ruleBasedOfflineLlmProvider = Provider<RuleBasedOfflineLlm>(
  (_) => const RuleBasedOfflineLlm(),
);

/// 상호작용 로그 저장소. 7개 repository 중 유일하게 provider 가 없던 곳 —
/// "입력바가 실제로 로깅을 호출하는가"를 가짜로 갈아끼워 검증하기 위해 필요하다.
final interactionRepositoryProvider = Provider<InteractionRepository>(
  (_) => InteractionRepository(),
);

/// 원탭 정정 서비스(시각 모호성 3층). 정정 실행과 학습 집계를 한 객체가 맡는다.
final ampmCorrectionServiceProvider = Provider<AmpmCorrectionService>(
  (ref) => AmpmCorrectionService(
    calendar: ref.read(calendarRepositoryProvider),
    interactions: ref.read(interactionRepositoryProvider),
  ),
);

/// 저장 직후 고치기(지출 날짜·분류, 일정 날짜).
final recordCorrectionServiceProvider = Provider<RecordCorrectionService>(
  (ref) => RecordCorrectionService(
    calendar: ref.read(calendarRepositoryProvider),
    expenses: ref.read(expensesRepositoryProvider),
  ),
);

/// 오전·오후 고친 것 학습(LearningSource 'ampm_preference').
final ampmLearningProvider = Provider<AmpmLearning>(
  (ref) => AmpmLearning(ref.watch(interactionRepositoryProvider)),
);

/// 정정 이력에서 배운 시(1~11)별 오전/오후 선호. 정정할 때마다, 그리고 배운 것 화면에서
/// 끄거나 초기화하면 invalidate 해 다음 제출부터 디스패처가 새 선호를 쓴다. 꺼져 있으면
/// 빈 값.
final ampmPreferenceProvider = FutureProvider<Map<int, String>>(
  (ref) => ref.read(ampmLearningProvider).preference(),
);

/// 제출 직전에 쓰는 학습 선호. 캐시가 비었거나(첫 제출) 정정으로 무효화돼 다시 읽는
/// 중이면 그 결과를 기다린다 — 이전 값(정정 전)이나 빈 값으로 넘어가지 않는다.
/// 읽기에 실패하면 빈 선호(규칙 기본값 그대로, 틀려도 원탭으로 고친다).
Future<Map<int, String>> learnedAmpmPreference(WidgetRef ref) async {
  try {
    return await ref.read(ampmPreferenceProvider.future);
  } catch (e) {
    debugPrint('ampm preference unavailable: $e');
    return const {};
  }
}

final inputSuggestionStoreProvider = Provider<InputSuggestionStore>(
  (_) => const InputSuggestionStore(),
);

/// 최근 입력 제안 학습(LearningSource 'input_suggestions') — 켜짐 값이 곧 설정의 '최근
/// 입력 제안'이다.
final inputSuggestionsLearningProvider = Provider<InputSuggestionsLearning>(
  (ref) => InputSuggestionsLearning(
    ref.watch(interactionRepositoryProvider),
    prefs: ref.watch(appPrefsProvider),
    store: ref.watch(inputSuggestionStoreProvider),
  ),
);

/// 설정 > 최근 입력 제안(기본 on). 토글하면 무효화한다.
final inputSuggestionsEnabledProvider = FutureProvider<bool>(
  (ref) => ref.read(inputSuggestionsLearningProvider).isEnabled(),
);

/// 최근·자주 쓰는 입력의 순위(탭 구분 전). 기기 기록 최근 300건만 본다 — 입력바가
/// 뜰 때마다 계산하지 않고 캐시하며, 제출이 기록된 뒤·제안을 숨긴 뒤·학습을 초기화한
/// 뒤 무효화한다.
final inputSuggestionsProvider = FutureProvider<List<InputSuggestion>>((
  ref,
) async {
  try {
    if (!await ref.watch(inputSuggestionsEnabledProvider.future)) {
      return const [];
    }
    return await ref.read(inputSuggestionsLearningProvider).ranked();
  } catch (e) {
    // 제안은 덤이다 — 설정·기록을 못 읽어도 입력바는 그대로 쓴다.
    debugPrint('input suggestions unavailable: $e');
    return const [];
  }
});
