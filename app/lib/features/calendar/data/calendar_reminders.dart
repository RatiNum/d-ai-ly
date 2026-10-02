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

/// 알림 시각. 이미 지났으면 null(예약하지 않는다).
DateTime? reminderTimeFor({
  required String date,
  String? time,
  required DateTime now,
}) {
  final d = DateTime.tryParse(date);
  if (d == null) return null;
  DateTime when;
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(time ?? '');
  if (m != null) {
    when = DateTime(
      d.year,
      d.month,
      d.day,
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
    ).subtract(reminderLead);
  } else {
    when = DateTime(d.year, d.month, d.day - 1, allDayReminderHour);
  }
  return when.isAfter(now) ? when : null;
}

/// 알림 예약 포트 — 테스트가 갈아 끼운다.
abstract class ReminderScheduler {
  Future<void> schedule(int id, String title, String body, DateTime when);
  Future<void> cancel(int id);
}

class NotificationReminderScheduler implements ReminderScheduler {
  const NotificationReminderScheduler();

  @override
  Future<void> schedule(int id, String title, String body, DateTime when) =>
      NotificationService.scheduleOnce(
        id: id,
        title: title,
        body: body,
        when: when,
      );

  @override
  Future<void> cancel(int id) => NotificationService.cancel(id);
}

class CalendarReminders {
  CalendarReminders._();

  static ReminderScheduler scheduler = const NotificationReminderScheduler();

  /// 일정 행 하나의 알림을 지금 상태에 맞춘다. 실패는 일정 저장과 무관하게 삼킨다.
  static Future<void> sync(Map<String, Object?> row, {DateTime? now}) async {
    final id = row['id'] as int?;
    if (id == null) return;
    try {
      await scheduler.cancel(reminderIdFor(id));
      if (row['alarm_yn'] != 1) return;
      final date = row['date'] as String? ?? '';
      final time = row['time'] as String?;
      final when = reminderTimeFor(
        date: date,
        time: time,
        now: now ?? DateTime.now(),
      );
      if (when == null) return;
      final l = await _l10n();
      final body = time == null
          ? l.calReminderAllDay
          : l.calReminderSoon(time, reminderLead.inMinutes);
      await scheduler.schedule(
        reminderIdFor(id),
        (row['title'] as String?) ?? '',
        body,
        when,
      );
    } catch (e) {
      debugPrint('calendar reminder skipped: $e');
    }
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
