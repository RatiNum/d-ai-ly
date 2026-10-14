/// 일정 알림 — 알람을 켠 일정(alarm_yn=1)을 시작 전에 실제로 알린다.
///
/// 6~10주차 결정 2번(DECISIONS_W6_10.md): 날짜가 있는 일에 "까먹지 않게"라고 하면
/// 모델은 add_calendar(alarm_yn=1)을 부른다. 예전에는 이 값이 저장·아이콘으로만 남고
/// 아무것도 울리지 않았다. 일정과 알림이 한 항목이라 일정을 고치면 알림도 다시
/// 맞추고, 지우면 같이 취소한다(CalendarRepository 가 모든 변경 뒤 여기를 부른다).
library;

import 'dart:ui' show Locale;

import 'package:flutter/foundation.dart' show debugPrint;

import '../../../core/services/notification_service.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../l10n/app_localizations.dart';

/// 시각 있는 일정은 시작 30분 전.
const reminderLead = Duration(minutes: 30);

/// 종일 일정은 전날 21시.
const allDayReminderHour = 21;

/// 알림 ID 공간. 알람(0~999,997)·넛지(목표 id)·회고(7700)와 겹치지 않게 띄운다.
const reminderIdBase = 2000000;

int reminderIdFor(int eventId) => reminderIdBase + eventId;

/// 알림 ID 범위의 끝(제외). 이 범위 밖의 예약 알림은 일정 알림이 아니다.
const reminderIdEnd = 3000000;

bool isReminderId(int id) => id >= reminderIdBase && id < reminderIdEnd;

/// 일정 시작 시각. 종일 일정은 그날 0시. 날짜가 깨졌으면 null.
DateTime? eventStartFor({required String date, String? time}) {
  final d = DateTime.tryParse(date);
  if (d == null) return null;
  final m = _hhmm.firstMatch(time ?? '');
  if (m == null) return DateTime(d.year, d.month, d.day);
  return DateTime(
    d.year,
    d.month,
    d.day,
    int.parse(m.group(1)!),
    int.parse(m.group(2)!),
  );
}

final _hhmm = RegExp(r'^(\d{1,2}):(\d{2})');

/// 알림 시각. 이미 지났으면 null(예약하지 않는다).
DateTime? reminderTimeFor({
  required String date,
  String? time,
  required DateTime now,
}) {
  final start = eventStartFor(date: date, time: time);
  if (start == null) return null;
  final when = _hhmm.hasMatch(time ?? '')
      ? start.subtract(reminderLead)
      : DateTime(start.year, start.month, start.day - 1, allDayReminderHour);
  return when.isAfter(now) ? when : null;
}

/// 정해진 알림 시각이 지났어도 일정이 이보다 많이 남았으면 곧([lateReminderDelay] 뒤) 알린다.
const lateReminderMinLeft = Duration(minutes: 5);
const lateReminderDelay = Duration(minutes: 1);

/// 늦은 알림 시각 — 정해진 시각([reminderTimeFor])은 지났지만 일정은 아직 앞에 있을 때.
/// 시작 25분 전에 넣은 회의처럼 30분 전 알림을 놓친 일정을 말없이 건너뛰지 않는다.
/// 시각 있는 일정은 시작까지 [lateReminderMinLeft] 넘게 남았으면 1분 뒤, 종일 일정은
/// 알림 문구가 '내일 종일 일정'이라 내일 일정일 때만(전날 21시가 지나서 넣은 경우) 1분 뒤.
/// 정해진 시각이 아직이거나, 일정이 곧·이미 시작했으면 null.
DateTime? lateReminderTimeFor({
  required String date,
  String? time,
  required DateTime now,
}) {
  if (reminderTimeFor(date: date, time: time, now: now) != null) return null;
  final start = eventStartFor(date: date, time: time);
  if (start == null) return null;
  final soon = now.add(lateReminderDelay);
  if (_hhmm.hasMatch(time ?? '')) {
    return start.difference(now) > lateReminderMinLeft ? soon : null;
  }
  final tomorrow = DateTime(now.year, now.month, now.day + 1);
  return start == tomorrow ? soon : null;
}

/// 예약 내용의 지문 — 알림 payload 에 실어 두고, 시작 시 재예약이 바뀐 것만 다시 건다.
String reminderKey(String title, String body, DateTime when) =>
    '${when.toIso8601String()}|$title|$body';

/// 알림 예약 포트 — 테스트가 갈아 끼운다.
abstract class ReminderScheduler {
  Future<void> schedule(int id, String title, String body, DateTime when);
  Future<void> cancel(int id);
}

/// 걸려 있는 일정 알림을 읽을 수 있는 스케줄러. 이것이면 시작 시 재예약이 전부 다시
/// 걸지 않고 바뀐 것만 고친다.
abstract class PendingReminderSource implements ReminderScheduler {
  /// 걸려 있는 일정 알림 id → [reminderKey]. 알 수 없으면 null.
  Future<Map<int, String?>?> pendingReminders();
}

class NotificationReminderScheduler implements PendingReminderSource {
  const NotificationReminderScheduler();

  @override
  Future<void> schedule(int id, String title, String body, DateTime when) =>
      NotificationService.scheduleOnce(
        id: id,
        title: title,
        body: body,
        when: when,
        payload: reminderKey(title, body, when),
      );

  @override
  Future<void> cancel(int id) => NotificationService.cancel(id);

  @override
  Future<Map<int, String?>?> pendingReminders() async {
    final all = await NotificationService.pendingPayloads();
    if (all == null) return null;
    return {
      for (final e in all.entries)
        if (isReminderId(e.key)) e.key: e.value,
    };
  }
}

/// 일정 한 건의 알림 예약 내용.
class _Plan {
  const _Plan(this.title, this.body, this.when);
  final String title;
  final String body;
  final DateTime when;
  String get key => reminderKey(title, body, when);
}

class CalendarReminders {
  CalendarReminders._();

  static ReminderScheduler scheduler = const NotificationReminderScheduler();

  /// 일정 행 → 알림 예약 내용. 알림을 걸 일이 없으면 null.
  /// [allowLate] 면 정해진 시각을 놓친 일정에 [lateReminderTimeFor] 를 쓴다.
  static Future<_Plan?> _planFor(
    Map<String, Object?> row, {
    required DateTime now,
    required bool allowLate,
  }) async {
    if (row['alarm_yn'] != 1) return null;
    final date = row['date'] as String? ?? '';
    final time = row['time'] as String?;
    var when = reminderTimeFor(date: date, time: time, now: now);
    var lead = reminderLead;
    if (when == null && allowLate) {
      when = lateReminderTimeFor(date: date, time: time, now: now);
      final start = eventStartFor(date: date, time: time);
      if (when != null && start != null) lead = start.difference(when);
    }
    if (when == null) return null;
    final l = await _l10n();
    final body = _hhmm.hasMatch(time ?? '')
        ? l.calReminderSoon(time!, lead.inMinutes)
        : l.calReminderAllDay;
    return _Plan((row['title'] as String?) ?? '', body, when);
  }

  /// 일정 행 하나의 알림을 지금 상태에 맞춘다. 실패는 일정 저장과 무관하게 삼킨다.
  /// [allowLate]: 정해진 알림 시각을 놓쳤으면 곧 알린다([lateReminderTimeFor]) — 일정을
  /// 넣거나 날짜·시각·알람을 바꿨을 때만 켠다(제목만 고쳐도 다시 울리지 않게).
  static Future<void> sync(
    Map<String, Object?> row, {
    DateTime? now,
    bool allowLate = false,
  }) async {
    final id = row['id'] as int?;
    if (id == null) return;
    try {
      await scheduler.cancel(reminderIdFor(id));
      final plan = await _planFor(
        row,
        now: now ?? DateTime.now(),
        allowLate: allowLate,
      );
      if (plan == null) return;
      await scheduler.schedule(
        reminderIdFor(id),
        plan.title,
        plan.body,
        plan.when,
      );
    } catch (e) {
      debugPrint('calendar reminder skipped: $e');
    }
  }

  /// 앱 시작 시 재예약. 걸려 있는 알림을 읽을 수 있으면 내용이 같은 것은 그대로 두고,
  /// 바뀐 것만 다시 걸고, 어느 알람 일정에도 속하지 않는 일정 알림(지운 일정·복원 전
  /// 기록)은 취소한다. 읽을 수 없으면 행마다 [sync] 한다.
  static Future<void> resync(
    List<Map<String, Object?>> alarmRows, {
    DateTime? now,
  }) async {
    final at = now ?? DateTime.now();
    final source = scheduler;
    Map<int, String?>? pending;
    if (source is PendingReminderSource) {
      try {
        pending = await source.pendingReminders();
      } catch (e) {
        debugPrint('pending reminders unavailable: $e');
      }
    }
    if (pending == null) {
      for (final r in alarmRows) {
        await sync(r, now: at);
      }
      return;
    }
    final keep = <int>{};
    for (final r in alarmRows) {
      final eventId = r['id'] as int?;
      if (eventId == null) continue;
      final id = reminderIdFor(eventId);
      try {
        final plan = await _planFor(r, now: at, allowLate: false);
        if (plan == null) {
          // 정해진 시각이 지난 일정 — 넣을 때 건 늦은 알림이 아직 남았으면 그대로 둔다.
          if (_isLateReminderFor(pending[id], r, at)) keep.add(id);
          continue;
        }
        keep.add(id);
        if (pending[id] == plan.key) continue;
        await scheduler.schedule(id, plan.title, plan.body, plan.when);
      } catch (e) {
        debugPrint('calendar reminder resync skipped: $e');
      }
    }
    for (final id in pending.keys) {
      if (keep.contains(id)) continue;
      try {
        await scheduler.cancel(id);
      } catch (e) {
        debugPrint('stale reminder cancel skipped: $e');
      }
    }
  }

  /// 걸려 있는 알림이 이 일정의 늦은 알림인가 — 제목이 같고, 아직 울리지 않았고,
  /// 일정 시작 전에 울린다.
  static bool _isLateReminderFor(
    String? key,
    Map<String, Object?> row,
    DateTime now,
  ) {
    if (key == null) return false;
    final parts = key.split('|');
    if (parts.length < 3) return false;
    final when = DateTime.tryParse(parts.first);
    final start = eventStartFor(
      date: row['date'] as String? ?? '',
      time: row['time'] as String?,
    );
    return when != null &&
        start != null &&
        parts[1] == ((row['title'] as String?) ?? '') &&
        when.isAfter(now) &&
        when.isBefore(start);
  }

  static Future<void> cancel(int eventId) async {
    try {
      await scheduler.cancel(reminderIdFor(eventId));
    } catch (e) {
      debugPrint('calendar reminder cancel skipped: $e');
    }
  }

  static Future<AppLocalizations> _l10n() async {
    final code = await AppPrefs().languageChoice();
    return lookupAppLocalizations(Locale(code == 'en' ? 'en' : 'ko'));
  }
}
