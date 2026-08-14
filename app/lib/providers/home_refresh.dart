import 'dart:async' show unawaited;

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/services/widget_service.dart';
import 'calendar_provider.dart';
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

/// 가계부(지출·수입·예산) 변경 후: 홈스크린 위젯의 '이번 달 지출/예산' 최신화.
/// 프로바이더 무효화는 대상 월(family)이 호출부마다 달라 각자 수행하고, 여기서는
/// 화면 밖 동기화만 맡는다 — 변경 지점이 10곳 이상이라 누락 방지를 위해 중앙화한다.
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
