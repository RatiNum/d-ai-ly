import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';

/// habit 목표의 연속 달성 요약(Duolingo 표준 🔥 스트릭).
class StreakInfo {
  /// 오늘(오늘 완료가 없으면 어제)부터 거꾸로 연속 완료된 일수.
  final int dailyStreak;

  /// 이번 주(월~일) 완료한 날 수. 주 N회 빈도 목표는 일 연속이 무의미해 이 값을 쓴다.
  final int weekDone;

  /// 스케줄 간격으로 추정한 '매일 반복' 여부. false 면 주 N회형으로 본다.
  final bool isDailyCadence;

  const StreakInfo({
    required this.dailyStreak,
    required this.weekDone,
    required this.isDailyCadence,
  });

  static const empty = StreakInfo(
    dailyStreak: 0,
    weekDone: 0,
    isDailyCadence: true,
  );
}

class StreakService {
  /// tasks 행(is_done, scheduled_date)만으로 스트릭 계산. [now] 는 테스트 주입용.
  StreakInfo compute(List<Map<String, dynamic>> tasks, {DateTime? now}) {
    // UTC 자정으로 정규화해야 DST 타임존에서도 하루 차 계산이 어긋나지 않는다.
    final n = now ?? DateTime.now();
    final today = DateTime.utc(n.year, n.month, n.day);

    final allDates = <DateTime>{};
    final doneDates = <DateTime>{};
    for (final t in tasks) {
      final raw = t['scheduled_date'] as String?;
      if (raw == null || raw.length < 10) continue;
      final d = DateTime.tryParse(raw.substring(0, 10));
      if (d == null) continue;
      final day = DateTime.utc(d.year, d.month, d.day);
      allDates.add(day);
      if (t['is_done'] == 1) doneDates.add(day);
    }

    // 오늘 완료가 아직 없다고 스트릭을 끊지 않는다 — 오늘 몫은 아직 '진행 중'이므로
    // 어제부터 거꾸로 센다(어제도 없으면 0).
    var cursor = doneDates.contains(today)
        ? today
        : today.subtract(const Duration(days: 1));
    var streak = 0;
    while (doneDates.contains(cursor)) {
      streak++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    // 이번 주(월요일 시작) 달성한 날 수 — 주 3회형 목표의 진행 표기용.
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final weekDone = doneDates
        .where((d) => !d.isBefore(monday) && d.difference(monday).inDays < 7)
        .length;

    // goals 테이블에 빈도 컬럼이 없어 스케줄 밀도로 추정: 예정일 간격 중
    // '하루 간격'이 과반이면 매일 반복으로 본다(표본 2개 미만이면 매일로 간주).
    final sorted = allDates.toList()..sort();
    var oneDayGaps = 0;
    final gapCount = sorted.length - 1;
    for (var i = 1; i < sorted.length; i++) {
      if (sorted[i].difference(sorted[i - 1]).inDays == 1) oneDayGaps++;
    }
    final isDaily = gapCount < 2 || oneDayGaps * 2 >= gapCount;

    return StreakInfo(
      dailyStreak: streak,
      weekDone: weekDone,
      isDailyCadence: isDaily,
    );
  }
}

final streakServiceProvider = Provider((ref) => StreakService());

/// 목표별 스트릭. tasksProvider 파생이라 태스크 완료 시(invalidateTaskRelated)
/// 별도 무효화 없이 자동 재계산된다.
final goalStreakProvider = FutureProvider.family<StreakInfo, int>((
  ref,
  goalId,
) async {
  final tasks = await ref.watch(tasksProvider(goalId).future);
  return ref.watch(streakServiceProvider).compute(tasks);
});

/// 진행 중 habit 목표 전체의 최대 일일 스트릭(홈 히어로 칩용).
final maxHabitStreakProvider = FutureProvider<int>((ref) async {
  final goals = await ref.watch(activeGoalsProvider.future);
  var maxStreak = 0;
  for (final g in goals) {
    if (g['type'] != 'habit') continue;
    final info = await ref.watch(goalStreakProvider(g['id'] as int).future);
    if (info.dailyStreak > maxStreak) maxStreak = info.dailyStreak;
  }
  return maxStreak;
});
