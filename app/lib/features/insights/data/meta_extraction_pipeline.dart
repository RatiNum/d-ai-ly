import 'package:flutter/foundation.dart';

import 'interaction_repository.dart';

/// 한 건의 추출 결과.
@immutable
class InteractionMeta {
  const InteractionMeta({
    this.emotion,
    this.sentimentScore,
    this.topics,
    this.goalsMentioned,
    this.sessionSummary,
  });

  final String? emotion;
  final double? sentimentScore;
  final List<String>? topics;
  final List<String>? goalsMentioned;
  final String? sessionSummary;
}

/// 원문 → 메타데이터 추출기. 구현은 갈아끼울 수 있다.
///
/// 지금은 규칙 기반 초안만 있고, 나중에 백엔드 LLM 엔드포인트나 온디바이스 모델로
/// 교체한다. 인터페이스를 먼저 고정해 두면 그 교체가 호출부를 건드리지 않는다.
abstract class MetaExtractor {
  /// 실패는 예외가 아니라 null 로 표현한다 — 배치가 한 건 때문에 멈추면 안 된다.
  Future<InteractionMeta?> extract(Map<String, Object?> interaction);

  /// 계량·재추출 대상 선별에 쓸 식별자(예: 'rules-v1', 'gemini-3.5-flash-lite').
  String get name;
}

/// 메타데이터 추출 배치.
///
/// ■ 왜 실시간이 아니라 배치인가
/// 추출은 LLM 호출이 될 수 있고, 그걸 입력 응답 경로에 끼우면 사용자가 그만큼 더
/// 기다린다. 이 앱의 /parse 는 실측 632ms 인데 거기에 추출 지연이 얹히면 체감이
/// 무너진다. 원문은 즉시 남기고 메타데이터는 나중에 채운다.
///
/// ■ 실패 격리
/// 한 건이 실패해도 다음 건으로 넘어가고, 배치 전체가 실패해도 원문은 그대로다.
/// 추출되지 않은 행은 `pendingExtraction` 에 계속 남아 다음 회차에 다시 시도된다.
///
/// ■ ⚠️ 현재 미배선 (의도)
/// 이 파이프라인을 부르는 프로덕션 경로가 아직 없다 — interaction_meta 는 비어
/// 있는 게 정상이다. 규칙 기반 추출은 없느니만 못한 반쪽 데이터를 만들 수 있어,
/// LLM 추출기(또는 통계가 필요한 인사이트 화면)를 도입할 때 background_worker 에
/// 일일 배치로 등록한다. 그전까지 이 파일과 테스트는 스키마 계약의 고정 장치다.
class MetaExtractionPipeline {
  MetaExtractionPipeline({
    required this.extractor,
    InteractionRepository? repository,
  }) : _repo = repository ?? InteractionRepository();

  final MetaExtractor extractor;
  final InteractionRepository _repo;

  /// 미추출 건을 처리한다. 반환값은 (시도, 성공) 쌍.
  Future<({int attempted, int succeeded})> runOnce({int limit = 50}) async {
    List<Map<String, Object?>> pending;
    try {
      pending = await _repo.pendingExtraction(limit: limit);
    } catch (e) {
      debugPrint('추출 대상 조회 실패(무시): $e');
      return (attempted: 0, succeeded: 0);
    }

    var succeeded = 0;
    for (final row in pending) {
      final id = row['id'] as int?;
      if (id == null) continue;
      try {
        final meta = await extractor.extract(row);
        if (meta == null) continue; // 이번엔 못 뽑았다 — 다음 회차에 다시 시도
        await _repo.saveMeta(
          interactionId: id,
          emotion: meta.emotion,
          sentimentScore: meta.sentimentScore,
          topics: meta.topics,
          goalsMentioned: meta.goalsMentioned,
          sessionSummary: meta.sessionSummary,
          extractor: extractor.name,
        );
        succeeded++;
      } catch (e) {
        // 한 건의 실패가 배치를 멈추지 않는다.
        debugPrint('메타 추출 실패(id=$id, 무시): $e');
      }
    }
    return (attempted: pending.length, succeeded: succeeded);
  }
}

/// LLM 없이 도는 초안 추출기 — 스키마·파이프라인 검증용.
///
/// **이건 감정 분석이 아니다.** 어휘 몇 개를 세는 수준이고, 실제 품질은 LLM 추출기로
/// 교체한 뒤에야 논할 수 있다. 그럼에도 지금 넣는 이유는 파이프라인과 스키마가
/// 실제로 채워지는지를 LLM 비용 없이 확인하기 위해서다.
class RuleBasedMetaExtractor implements MetaExtractor {
  const RuleBasedMetaExtractor();

  @override
  String get name => 'rules-v1';

  static const _positive = ['좋', '해냈', '성공', '뿌듯', '기쁘', '완료', '했다'];
  static const _negative = ['힘들', '못했', '실패', '지침', '피곤', '짜증', '밀렸'];

  /// 함수명 → 주제. 이 앱이 실제로 다루는 4영역에 맞춘다.
  static const _topicOf = {
    'add_calendar': '일정',
    'set_alarm': '알림',
    'add_expense': '지출',
    'add_income': '수입',
    'create_goal': '목표',
    'complete_task': '실행',
    'check_progress': '점검',
    'reschedule_goal': '재조정',
  };

  @override
  Future<InteractionMeta?> extract(Map<String, Object?> interaction) async {
    final text = interaction['input_text'] as String? ?? '';
    if (text.trim().isEmpty) return null;

    final positive = _positive.where(text.contains).length;
    final negative = _negative.where(text.contains).length;
    final total = positive + negative;
    // 근거가 없으면 점수를 지어내지 않는다 — null 이 '중립'보다 정직하다.
    final score = total == 0 ? null : (positive - negative) / total;

    final functions = interaction['functions_json'] as String? ?? '[]';
    final topics = _topicOf.entries
        .where((e) => functions.contains('"${e.key}"'))
        .map((e) => e.value)
        .toSet()
        .toList();

    return InteractionMeta(
      emotion: score == null
          ? null
          : score > 0
              ? 'positive'
              : score < 0
                  ? 'negative'
                  : 'neutral',
      sentimentScore: score,
      topics: topics.isEmpty ? null : topics,
      goalsMentioned: functions.contains('"create_goal"') ||
              functions.contains('"reschedule_goal"')
          ? const ['(목표 관련 입력)']
          : null,
      // 세션 요약은 한 건만 보고는 쓸 수 없다 — LLM 추출기의 몫으로 남긴다.
      sessionSummary: null,
    );
  }
}
