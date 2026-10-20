import 'package:flutter/material.dart';

import '../../../core/learning/learning_source.dart';
import '../../../l10n/app_localizations.dart';
import 'expenses_repository.dart';
import 'quick_learning.dart';
import 'quick_money_catalog.dart';

/// 금액 버튼 사다리(원) — 배운 버튼은 여기서 고른다.
const quickStepLadder = [
  10,
  100,
  500,
  1000,
  5000,
  10000,
  50000,
  100000,
  500000,
  1000000,
];

/// 사다리 맨 위(100만)를 넘는 금액의 버튼 — 100만을 몇 번 누르고 끝자리는 만 원
/// 단위로 맞추게 5만 대신 1만을 둔다(월급 3,210,000원 등).
const quickTopSteps = [10000, 100000, 500000, 1000000];

/// 한 분류에 기록이 이만큼(최근 180일) 있어야 금액 버튼을 배운다.
const amountStepsMinRecords = 5;

/// 보통 금액 [median] 에 맞춘 금액 버튼 네 개.
///
/// 규칙: 가장 큰 버튼은 사다리에서 [median] 보다 큰 첫 값이고, 나머지 셋은 사다리에서
/// 그 바로 아래로 이어지는 값이다. 그러면 보통 금액은 셋째 버튼(보통 금액 이하)과 넷째
/// 버튼 사이에 놓여 셋째 버튼 1–4번에 작은 버튼 몇 번으로 맞춰지고, 가장 작은 버튼은
/// 보통 금액의 10% 이하다(4,500 → +100 +500 +1천 +5천, 32,000 → +1천 +5천 +1만 +5만).
/// 아래 끝(500원 미만)은 [10, 100, 500, 1000], 더 큰 버튼이 없는 위 끝(100만 이상)은
/// [quickTopSteps].
List<int> stepsForMedian(int median) {
  final above = quickStepLadder.indexWhere((v) => v > median);
  if (above < 0) return quickTopSteps;
  final start = (above - 3).clamp(0, quickStepLadder.length - 4);
  return quickStepLadder.sublist(start, start + 4);
}

/// 한 분류에서 배운 금액 버튼.
@immutable
class LearnedSteps {
  const LearnedSteps({
    required this.median,
    required this.count,
    required this.steps,
  });

  /// 보통 금액 — 기록한 금액의 중앙값(짝수 개면 가운데 둘 중 작은 쪽, 실제로 쓴 금액).
  final int median;

  /// 배운 기록 수.
  final int count;
  final List<int> steps;
}

/// 분류마다 배운 금액 버튼(분류 id → 배운 것). 기록이 [amountStepsMinRecords]건 이상인
/// 분류만 들어 있고, 나머지 분류는 목록의 기본 버튼을 쓴다.
Map<String, LearnedSteps> learnedSteps(Iterable<QuickRecord> records) {
  final amounts = <String, List<int>>{};
  for (final r in records) {
    (amounts[r.categoryId] ??= []).add(r.amount);
  }
  return {
    for (final e in amounts.entries)
      if (e.value.length >= amountStepsMinRecords) e.key: _learn(e.value),
  };
}

LearnedSteps _learn(List<int> amounts) {
  final sorted = [...amounts]..sort();
  final median = sorted[(sorted.length - 1) ~/ 2];
  return LearnedSteps(
    median: median,
    count: sorted.length,
    steps: stepsForMedian(median),
  );
}

/// 금액 버튼 학습(`amount_steps`) — 분류마다 자주 쓰는 금액에 맞춰 간편 입력 2단계의
/// 금액 버튼 네 개를 고른다. 기록이 적거나 끄면 목록의 기본 버튼.
class AmountStepsLearning extends LearningSource {
  AmountStepsLearning(this._repo, {DateTime Function() clock = DateTime.now})
    : _clock = clock;

  final ExpensesRepository _repo;
  final DateTime Function() _clock;

  @override
  String get id => 'amount_steps';

  @override
  String title(AppLocalizations l) => l.amountStepsLearnTitle;

  @override
  String description(AppLocalizations l) => l.amountStepsLearnDesc;

  /// 시트에 쓸 분류별 금액 버튼(분류 id → 버튼). 꺼져 있으면 빈 값.
  Future<Map<String, List<int>>> steps(List<QuickRecord> records) async {
    if (!await isEnabled()) return const {};
    final learned = learnedSteps(
      quickRecordsSince(records, await LearningPrefs.since(id)),
    );
    return {for (final e in learned.entries) e.key: e.value.steps};
  }

  /// '카페는 보통 4,500원, 금액 버튼은 +100 · +500 · +1천 · +5천' — 배운 분류마다 한 줄
  /// (지출 먼저, 기록이 많은 순).
  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async {
    final now = _clock();
    final since = await LearningPrefs.since(id);
    final korean = l.localeName.startsWith('ko');
    final out = <LearnedFact>[];
    for (final kind in QuickMoneyKind.values) {
      final learned =
          learnedSteps(
              quickRecordsSince(
                await loadQuickRecords(_repo, kind, now: now),
                since,
              ),
            ).entries.toList()
            ..sort((a, b) => b.value.count.compareTo(a.value.count));
      for (final e in learned) {
        final name = quickCategoryById(kind, e.key)?.name ?? l.otherCategory;
        out.add(
          LearnedFact(
            l.amountStepsFact(
              korean ? '$name${topicJosa(name)}' : name,
              l.amountWon(e.value.median),
              e.value.steps
                  .map((s) => quickStepLabel(s, korean: korean))
                  .join(' · '),
            ),
            icon: Icons.add_circle_outline_rounded,
          ),
        );
      }
    }
    return out;
  }
}
