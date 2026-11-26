import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/widget_service.dart';
import '../core/utils/date_keys.dart';
import 'calendar_provider.dart';
import 'expenses_provider.dart';
import 'goals_provider.dart';
import 'rewards_provider.dart';
import 'streak_provider.dart';

/// keep-alive 프로바이더는 스스로 갱신되지 않으므로, 변경 지점에서 관련
/// 대시보드 프로바이더를 한 번에 무효화하는 공용 헬퍼.

/// 태스크/목표 변경 후: 목표 목록·진행률 + 홈의 밀림 배너/칩 + XP·배지.
void invalidateTaskRelated(WidgetRef ref, {int? goalId}) {
  if (goalId != null) {
    ref.invalidate(tasksProvider(goalId));
    ref.invalidate(goalProgressProvider(goalId));
  }
  ref.invalidate(activeGoalsProvider);
  ref.invalidate(overdueTasksProvider);
  ref.invalidate(rewardStatsProvider);
  // 홈스크린 위젯도 같은 변경 시점에 최신화(실패 무해 best-effort).
  unawaited(WidgetService.update());
}

/// [invalidateTaskRelated] 의 컨테이너 판 — 입력바 '되돌리기'처럼 스낵바 콜백에서 쓴다.
void invalidateTaskRelatedIn(ProviderContainer container, {int? goalId}) {
  if (goalId != null) {
    container.invalidate(tasksProvider(goalId));
    container.invalidate(goalProgressProvider(goalId));
  }
  container.invalidate(activeGoalsProvider);
  container.invalidate(overdueTasksProvider);
  container.invalidate(rewardStatsProvider);
  unawaited(WidgetService.update());
}

/// 목표를 지우거나 되살리거나 포기한 뒤: [invalidateTaskRelatedIn] 에 더해 보관함과 그
/// 목표의 연속 기록까지.
void invalidateGoalChangedIn(ProviderContainer container, int goalId) {
  invalidateTaskRelatedIn(container, goalId: goalId);
  container
    ..invalidate(archivedGoalsProvider)
    ..invalidate(goalStreakProvider(goalId))
    ..invalidate(maxHabitStreakProvider);
}

/// 가계부(지출·수입) 변경 후: 대상 월 프로바이더 무효화 + 홈스크린 위젯 최신화.
///
/// [month] 는 'YYYY-MM' — 반드시 **저장한 레코드의 날짜**가 속한 월을 넘긴다.
/// null 이면 이번 달. 변경 지점이 9곳이라 무효화 누락을 막으려 중앙화한다.
void invalidateMoneyRelated(
  WidgetRef ref, {
  String? month,
  bool income = true,
  bool expense = true,
}) {
  final m = month ?? todayYm();
  if (expense) ref.invalidate(expensesProvider(m));
  if (income) ref.invalidate(incomesProvider(m));
  // 기록 1건 = XP 5 — 홈 레벨 카드도 같이 다시 센다.
  ref.invalidate(rewardStatsProvider);
  // 홈스크린 위젯의 '이번 달 지출/예산' 도 같은 시점에 최신화(실패 무해 best-effort).
  unawaited(WidgetService.update());
}

/// [invalidateMoneyRelated] 의 컨테이너 판 — 위젯이 사라진 뒤 도는 콜백(삭제 되돌리기
/// 스낵바)은 ref 를 쓸 수 없어 컨테이너로 무효화한다.
void invalidateMoneyRelatedIn(
  ProviderContainer container, {
  String? month,
  bool income = true,
  bool expense = true,
}) {
  final m = month ?? todayYm();
  if (expense) container.invalidate(expensesProvider(m));
  if (income) container.invalidate(incomesProvider(m));
  container.invalidate(rewardStatsProvider);
  unawaited(WidgetService.update());
}

/// 프로바이더는 그대로 두고 홈스크린 위젯만 갱신(예산 설정 등 화면 밖 동기화 전용).
void notifyMoneyChanged() {
  unawaited(WidgetService.update());
}

/// 일정 변경 후: 캘린더 탭 + 홈 '오늘 일정 N' 카운트.
void invalidateCalendarRelated(WidgetRef ref) {
  ref.invalidate(calendarEventsProvider);
  ref.invalidate(todayEventsProvider);
  ref.invalidate(rewardStatsProvider);
  // 홈스크린 위젯도 같은 변경 시점에 최신화(실패 무해 best-effort).
  unawaited(WidgetService.update());
}

/// [invalidateCalendarRelated] 의 컨테이너 판 — 위젯이 이미 사라진 뒤에 도는 콜백
/// (삭제 되돌리기 스낵바 등)은 ref 를 쓸 수 없어 컨테이너로 무효화한다.
void invalidateCalendarRelatedIn(ProviderContainer container) {
  container.invalidate(calendarEventsProvider);
  container.invalidate(todayEventsProvider);
  container.invalidate(rewardStatsProvider);
  unawaited(WidgetService.update());
}
