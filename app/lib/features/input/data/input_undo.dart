import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/notification_service.dart';
import '../../../providers/alarm_provider.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/mood_provider.dart';
import '../../alarms/data/alarm_store.dart';
import '../../exhibit/data/exhibit_probe.dart';
import '../../usability/data/usability_probe.dart';
import 'applied_record.dart';
import 'record_change.dart';

/// 알람 알림 취소(기본값 NotificationService.cancel) — 테스트에서 교체 가능.
typedef NotificationCanceller = Future<void> Function(int id);

/// 입력바가 방금 저장한 것을 되돌린다 — 결과 스낵바의 '되돌리기'.
///
/// 지우는 순서는 저장의 역순이다. 스낵바 콜백은 입력바가 다시 그려진 뒤에 돌 수
/// 있어 위젯 ref 대신 [container] 를 쓴다(일정·가계부 삭제 되돌리기와 같은 구조).
/// 호출부는 [canUndoAll] 로 전부 지울 수 있을 때만 버튼을 띄운다.
Future<void> undoApplied(
  ProviderContainer container,
  List<AppliedRecord> records, {
  NotificationCanceller? cancelNotification,
}) async {
  final cancel = cancelNotification ?? NotificationService.cancel;
  UsabilityProbe.corrected(); // 사용성 측정: 되돌리기는 정정으로 센다
  // 전시 기록: 되돌린 입력은 무엇이 틀렸는지 모른다 — 정답은 전시 뒤 사람이 붙인다.
  ExhibitProbe.corrected('undo', {
    'kinds': [for (final r in records) r.kind],
  });
  for (final r in records.reversed) {
    final id = r.id;
    if (id == null || !r.undoable) continue;
    // 문장으로 고치거나 지운 것(되돌린 것 포함) — 앞뒤를 바꿔 적용하면 원래대로다.
    final change = r.change;
    if (change != null) {
      await RecordEditor(EditorDeps.ofContainer(container)).revert(change);
      continue;
    }
    switch (r.kind) {
      case 'calendar':
        // 일정 알림(alarm_yn)도 deleteEvent 가 함께 취소한다.
        await container.read(calendarRepositoryProvider).deleteEvent(id);
        invalidateCalendarRelatedIn(container);
      case 'expense':
        await container.read(expensesRepositoryProvider).deleteExpense(id);
        invalidateMoneyRelatedIn(container, month: r.month, income: false);
      case 'income':
        await container.read(expensesRepositoryProvider).deleteIncome(id);
        invalidateMoneyRelatedIn(container, month: r.month, expense: false);
        // 저축 목표에 나눠 넣은 돈도 뺀다(목표 완료가 풀리면 XP 도 바뀐다). DB 기록이
        // 우선이고, 기록이 없으면 저장 때 받은 영수증으로 뺀다.
        final saving = container.read(savingServiceProvider);
        final released = await saving.releaseIncome(id);
        final receipt = r.saving;
        if (released == null && receipt != null) {
          await saving.undoReceipt(receipt);
        }
        if (released != null || receipt != null) {
          invalidateTaskRelatedIn(container);
        }
      case 'alarm':
        // 요일 반복 알람은 요일마다 id*10+요일로 예약된다 — 있을 수 있는 id 를 모두 취소.
        await turnOffAlarm(
          id,
          store: container.read(alarmStoreProvider),
          cancel: cancel,
        );
      case 'mood':
        await container.read(moodRepositoryProvider).deleteMood(id);
        container
          ..invalidate(latestMoodProvider)
          ..invalidate(recentMoodsProvider);
      case 'task':
        await container.read(tasksRepositoryProvider).uncompleteTask(id);
        invalidateTaskRelatedIn(container, goalId: r.goalId);
      case 'goal':
        // 확정 시트가 만든 목표 — 함께 만든 태스크까지 지운다.
        await container.read(goalsRepositoryProvider).deleteGoal(id);
        invalidateGoalChangedIn(container, id);
    }
  }
}
