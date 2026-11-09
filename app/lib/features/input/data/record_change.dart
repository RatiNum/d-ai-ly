import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/alarm_provider.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/mood_provider.dart';
import '../../alarms/data/alarm_scheduler.dart';
import '../../alarms/data/alarm_store.dart';
import '../../goals/data/saving_service.dart';
import 'applied_record.dart';

/// 문장으로 고치거나 지운 기록 한 건의 앞뒤 — 결과 줄과 '되돌리기'의 재료.
///
/// [before] 가 없으면 만든 것(되살린 것), [after] 가 없으면 지운 것, 둘 다 있으면 고친
/// 것이다. 되돌리기는 앞뒤를 바꾼 [inverse] 를 적용한다 — 고친 것은 원래 값으로 다시
/// 쓰고, 지운 것은 같은 내용으로 되살린다(일정·지출·수입은 id 가 새로 난다, 화면의
/// 삭제 되돌리기와 같다). 행은 DB 행(일정·지출·수입)이나 [SavedAlarm.toJson] 그대로다.
@immutable
class RecordChange {
  const RecordChange({
    required this.kind,
    required this.id,
    this.before,
    this.after,
    this.saving,
  });

  /// 'calendar' | 'expense' | 'income' | 'alarm' | 'task'
  final String kind;

  /// 지금 그 기록의 id(되살린 기록은 새 id).
  final int id;

  final Map<String, Object?>? before;
  final Map<String, Object?>? after;

  /// 지운 수입이 저축 목표에서 뺀 돈 — 되살리면 같은 목표에 다시 넣는다.
  final SavingReceipt? saving;

  bool get removes => after == null;
  bool get creates => before == null;

  RecordChange get inverse => RecordChange(
    kind: kind,
    id: id,
    before: after,
    after: before,
    saving: saving,
  );

  RecordChange _with({
    int? id,
    Map<String, Object?>? after,
    SavingReceipt? saving,
  }) => RecordChange(
    kind: kind,
    id: id ?? this.id,
    before: before,
    after: after ?? this.after,
    saving: saving ?? this.saving,
  );

  /// 고친 칸 이름(앞뒤 값이 다른 것). 만들거나 지운 것은 빈 집합.
  Set<String> get changedFields {
    final b = before, a = after;
    if (b == null || a == null) return const {};
    return {
      for (final k in {...b.keys, ...a.keys})
        if (b[k] != a[k]) k,
    };
  }
}

/// 알람을 다시 맞추지 못했다(알림을 못 쓰는 기기·알림 꺼짐) — 이전 예약은 되살렸다.
class AlarmRescheduleFailed implements Exception {
  const AlarmRescheduleFailed();
}

typedef ProviderRead = T Function<T>(ProviderListenable<T> provider);

/// 저장소를 읽고 화면을 새로 읽게 하는 길 — 디스패처는 위젯 ref 로, 결과 스낵바의
/// '되돌리기'는 컨테이너로 같은 일을 한다(스낵바 콜백은 입력바보다 오래 산다).
class EditorDeps {
  const EditorDeps({
    required this.read,
    required this.calendarChanged,
    required this.moneyChanged,
    required this.tasksChanged,
    required this.moodChanged,
    required this.goalDeleted,
  });

  factory EditorDeps.ofRef(WidgetRef ref) => EditorDeps(
    read: ref.read,
    calendarChanged: () => invalidateCalendarRelated(ref),
    moneyChanged: (month, {required income}) => invalidateMoneyRelated(
      ref,
      month: month,
      income: income,
      expense: !income,
    ),
    tasksChanged: (goalId) => invalidateTaskRelated(ref, goalId: goalId),
    moodChanged: () => ref
      ..invalidate(latestMoodProvider)
      ..invalidate(recentMoodsProvider),
    goalDeleted: (_) => invalidateTaskRelated(ref),
  );

  factory EditorDeps.ofContainer(ProviderContainer c) => EditorDeps(
    read: c.read,
    calendarChanged: () => invalidateCalendarRelatedIn(c),
    moneyChanged: (month, {required income}) => invalidateMoneyRelatedIn(
      c,
      month: month,
      income: income,
      expense: !income,
    ),
    tasksChanged: (goalId) => invalidateTaskRelatedIn(c, goalId: goalId),
    moodChanged: () => c
      ..invalidate(latestMoodProvider)
      ..invalidate(recentMoodsProvider),
    goalDeleted: (id) => invalidateGoalChangedIn(c, id),
  );

  final ProviderRead read;
  final void Function() calendarChanged;
  final void Function(String? month, {required bool income}) moneyChanged;
  final void Function(int? goalId) tasksChanged;
  final void Function() moodChanged;
  final void Function(int goalId) goalDeleted;
}

/// [RecordChange] 를 저장소에 적용한다. 알림도 함께 맞춘다 — 일정은 저장소의
/// updateEvent·deleteEvent 가 일정 알림을 다시 걸거나 취소하고, 알람은 같은 id 로 다시
/// 예약하거나 끈다.
class RecordEditor {
  const RecordEditor(this.deps);

  final EditorDeps deps;

  /// 적용하고, 적용된 모습(되살린 기록의 새 id·뺀 저축 영수증·실제로 맞춘 알람)을 돌려준다.
  /// 되돌리기는 돌려받은 값의 [RecordChange.inverse] 를 다시 적용한다.
  Future<RecordChange> apply(RecordChange c) async {
    switch (c.kind) {
      case 'calendar':
        return _calendar(c);
      case 'expense':
        return _expense(c);
      case 'income':
        return _income(c);
      case 'alarm':
        return _alarm(c);
      case 'task':
        return _task(c);
    }
    throw ArgumentError.value(c.kind, 'kind');
  }

  Future<RecordChange> revert(RecordChange applied) => apply(applied.inverse);

  Future<RecordChange> _calendar(RecordChange c) async {
    final repo = deps.read(calendarRepositoryProvider);
    try {
      if (c.removes) {
        // 일정 알림(alarm_yn)도 deleteEvent 가 함께 취소한다.
        await repo.deleteEvent(c.id);
        return c;
      }
      if (c.creates) {
        return c._with(id: await repo.restoreEvent({...c.after!}));
      }
      final a = c.after!, b = c.before!;
      final time = a['time'] as String?;
      final moved = a['date'] != b['date'] || time != b['time'];
      if (moved || a['title'] != b['title']) {
        // 날짜·시각이 바뀌면 updateEvent 가 일정 알림을 새 시각으로 다시 건다.
        await repo.updateEvent(
          c.id,
          title: a['title'] != b['title'] ? a['title'] as String? : null,
          date: a['date'] != b['date'] ? a['date'] as String? : null,
          time: time != b['time'] ? time : null,
          clearTime: time == null && b['time'] != null,
        );
      }
      if (a['end_time'] != b['end_time']) {
        await repo.setEndTime(c.id, a['end_time'] as String?);
      }
      return c;
    } finally {
      deps.calendarChanged();
    }
  }

  Future<RecordChange> _expense(RecordChange c) async {
    final repo = deps.read(expensesRepositoryProvider);
    try {
      if (c.removes) {
        await repo.deleteExpense(c.id);
        return c;
      }
      if (c.creates) {
        return c._with(id: await repo.restoreExpense({...c.after!}));
      }
      final a = c.after!, b = c.before!;
      await repo.updateExpense(
        c.id,
        amount: a['amount'] != b['amount']
            ? (a['amount'] as num?)?.toDouble()
            : null,
        category: a['category'] as String?,
        clearCategory: a['category'] == null && b['category'] != null,
        merchant: a['merchant'] as String?,
        clearMerchant: a['merchant'] == null && b['merchant'] != null,
        date: a['date'] != b['date'] ? a['date'] as String? : null,
      );
      return c;
    } finally {
      for (final m in _months(c)) {
        deps.moneyChanged(m, income: false);
      }
    }
  }

  Future<RecordChange> _income(RecordChange c) async {
    final repo = deps.read(expensesRepositoryProvider);
    final saving = deps.read(savingServiceProvider);
    try {
      if (c.removes) {
        // 저축 목표에 나눠 넣은 돈도 뺀다(되살리면 다시 넣는다) — 목록에서 지울 때와 같다.
        final receipt = await saving.releaseIncome(c.id);
        await repo.deleteIncome(c.id);
        if (receipt != null) deps.tasksChanged(null);
        return c._with(saving: receipt);
      }
      if (c.creates) {
        final id = await repo.restoreIncome({...c.after!});
        final receipt = c.saving;
        if (receipt != null) {
          await saving.reapply(receipt, incomeId: id);
          deps.tasksChanged(null);
        }
        return c._with(id: id);
      }
      final a = c.after!, b = c.before!;
      final amount = a['amount'] != b['amount']
          ? (a['amount'] as num?)?.toDouble()
          : null;
      await repo.updateIncome(
        c.id,
        amount: amount,
        category: a['category'] as String?,
        clearCategory: a['category'] == null && b['category'] != null,
        date: a['date'] != b['date'] ? a['date'] as String? : null,
      );
      // 금액을 고치면 그 수입이 저축 목표에 넣은 돈도 새 금액으로 다시 나눈다(폼과 같다).
      if (amount != null &&
          await saving.reallocateIncome(c.id, amount) != null) {
        deps.tasksChanged(null);
      }
      return c;
    } finally {
      for (final m in _months(c)) {
        deps.moneyChanged(m, income: true);
      }
    }
  }

  Future<RecordChange> _alarm(RecordChange c) async {
    final store = deps.read(alarmStoreProvider);
    final platform = deps.read(alarmPlatformProvider);
    final now = deps.read(alarmClockProvider)();
    // 요일 반복 알람은 요일마다 id*10+요일로 예약된다 — 끌 때는 그 id 들도 모두 취소한다.
    Future<void> off() =>
        turnOffAlarm(c.id, store: store, cancel: platform.cancel);
    Future<SavedAlarm?> on(Map<String, Object?> json) async {
      final alarm = SavedAlarm.fromJson(json);
      if (alarm == null) return null;
      return restoreAlarm(
        alarm,
        store: store,
        now: now,
        schedule: platform.schedule,
        scheduleOnce: platform.scheduleOnce,
      );
    }

    if (c.removes) {
      await off();
      return c;
    }
    if (c.creates) {
      final back = await on(c.after!);
      if (back == null) throw const AlarmRescheduleFailed();
      return c._with(after: back.toJson());
    }
    // 같은 id 로 새 시각을 건다. 못 걸면 원래 알람을 되살리고 실패를 알린다.
    await off();
    final next = SavedAlarm.fromJson(c.after!);
    final set = next == null
        ? null
        : await setAlarm(
            store: store,
            label: next.label,
            time: next.time,
            repeat: next.repeat,
            date: next.date,
            id: c.id,
            now: now,
            createdAt: next.repeats ? next.createdAt : now,
            remember: false,
            schedule: platform.schedule,
            scheduleOnce: platform.scheduleOnce,
          );
    if (set == null) {
      await on(c.before!);
      throw const AlarmRescheduleFailed();
    }
    return c._with(after: set.toJson());
  }

  Future<RecordChange> _task(RecordChange c) async {
    final repo = deps.read(tasksRepositoryProvider);
    if (c.after?['is_done'] == 1) {
      await repo.completeTask(c.id);
    } else {
      await repo.uncompleteTask(c.id);
    }
    deps.tasksChanged(c.after?['goal_id'] as int?);
    return c;
  }

  /// 고치기 앞뒤 날짜가 속한 달(둘이 다르면 둘 다) — 그 달의 가계부를 새로 읽힌다.
  static Set<String?> _months(RecordChange c) => {
    for (final row in [c.before, c.after])
      if (row != null) _month(row['date']),
  };

  static String? _month(Object? date) =>
      date is String && date.length >= 7 ? date.substring(0, 7) : null;
}

/// 바로 앞 입력에서 저장한 것 — '방금 거 취소'의 대상.
@immutable
class LastInput {
  const LastInput(this.records, this.at);

  final List<AppliedRecord> records;
  final DateTime at;

  /// 이만큼 지나면 '방금'이 아니다(되돌리지 않는다).
  static const ttl = Duration(minutes: 10);

  bool expiredAt(DateTime now) => now.difference(at) > ttl;
}

class LastInputNotifier extends Notifier<LastInput?> {
  @override
  LastInput? build() => null;

  void remember(List<AppliedRecord> records, {DateTime? at}) =>
      state = LastInput(List.unmodifiable(records), at ?? DateTime.now());

  void forget() => state = null;
}

final lastInputProvider = NotifierProvider<LastInputNotifier, LastInput?>(
  LastInputNotifier.new,
);

/// 입력바가 결과를 띄울 때 — 저장한 것을 '방금 거'로 기억한다. '방금 거 취소'로 되돌린
/// 결과는 기억하지 않는다(한 번 더 말하면 되돌린 것을 다시 살리게 된다).
void rememberLastInput(ProviderContainer c, List<AppliedRecord> applied) {
  if (applied.isEmpty) return;
  final notifier = c.read(lastInputProvider.notifier);
  if (applied.any((r) => r.kind == 'undo')) {
    notifier.forget();
  } else {
    notifier.remember(applied);
  }
}

/// 결과 줄의 '되돌리기'를 눌렀으면 그 입력은 더 이상 '방금 거'가 아니다.
void forgetLastInput(ProviderContainer c, List<AppliedRecord> records) {
  final last = c.read(lastInputProvider);
  if (last != null && listEquals(last.records, records)) {
    c.read(lastInputProvider.notifier).forget();
  }
}
