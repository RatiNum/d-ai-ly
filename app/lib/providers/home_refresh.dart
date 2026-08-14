import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/widget_service.dart';
import '../core/utils/date_keys.dart';
import 'calendar_provider.dart';
import 'expenses_provider.dart';
import 'goals_provider.dart';
import 'rewards_provider.dart';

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
  // 홈스크린 위젯의 '이번 달 지출/예산' 도 같은 시점에 최신화(실패 무해 best-effort).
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
  // 홈스크린 위젯도 같은 변경 시점에 최신화(실패 무해 best-effort).
  unawaited(WidgetService.update());
}
