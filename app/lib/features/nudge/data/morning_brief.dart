/// 하루 두 번의 정기 알림 — 아침 브리핑('오늘 일정 3개 · 할 일 2개 · 이번 달 예산 72%
/// 남음')과 저녁 한 줄 기록 묻기('오늘 쓴 돈이나 한 일, 한 줄로 알려 주세요').
///
/// 둘 다 기본 켜짐이고 설정에서 끄거나 시각을 바꾼다. 아침 브리핑은 그날의 기기
/// 데이터로 문장을 만들어야 해서 반복 예약이 아니라, 앱이 뜨거나 돌아올 때와
/// 백그라운드 작업에서 **다음 아침** 것을 다시 건다(같은 id 라 앞의 예약을 대신한다).
/// 저녁 묻기는 문구가 늘 같아 매일 반복으로 한 번 건다.
library;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/services/notification_actions.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';

/// 아침 브리핑·저녁 묻기의 켜짐과 시각('HH:mm'). 알림 ID 는 회고(7700) 옆에 둔다.
class DailyBriefSettings {
  static const _kMorningOn = 'morning_brief_enabled';
  static const _kMorningTime = 'morning_brief_time';
  static const _kEveningOn = 'evening_prompt_enabled';
  static const _kEveningTime = 'evening_prompt_time';

  static const defaultMorningTime = '08:00';
  static const defaultEveningTime = '21:00';

  Future<bool> morningEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kMorningOn) ?? true;
  }

  Future<void> setMorningEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kMorningOn, value);
  }

  Future<String> morningTime() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kMorningTime) ?? defaultMorningTime;
  }

  Future<void> setMorningTime(String hhmm) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kMorningTime, hhmm);
  }

  Future<bool> eveningEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kEveningOn) ?? true;
  }

  Future<void> setEveningEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEveningOn, value);
  }

  Future<String> eveningTime() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kEveningTime) ?? defaultEveningTime;
  }

  Future<void> setEveningTime(String hhmm) async {
    final p = await SharedPreferences.getInstance();
    await p.setString(_kEveningTime, hhmm);
  }
}

/// 'HH:mm' → (시, 분). 깨진 값은 [fallback].
(int hour, int minute) parseHhmm(String value, {required String fallback}) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(value.trim());
  if (m != null) {
    final h = int.parse(m.group(1)!);
    final min = int.parse(m.group(2)!);
    if (h < 24 && min < 60) return (h, min);
  }
  return parseHhmm(fallback, fallback: '00:00');
}

/// [now] 다음에 오는 그 시각 — 오늘 아직 안 지났으면 오늘, 지났으면 내일.
DateTime nextOccurrence(DateTime now, int hour, int minute) {
  final today = DateTime(now.year, now.month, now.day, hour, minute);
  return today.isAfter(now) ? today : today.add(const Duration(days: 1));
}

/// 아침 브리핑의 재료 — 그날의 일정·할 일 수와 그달 예산의 남은 비율.
class MorningBriefData {
  const MorningBriefData({
    this.events = 0,
    this.tasks = 0,
    this.budgetLeftPercent,
  });

  final int events;
  final int tasks;

  /// 전체 월 예산이 있을 때만. 음수면 예산을 넘긴 것.
  final int? budgetLeftPercent;

  bool get isEmpty => events == 0 && tasks == 0 && budgetLeftPercent == null;
}

class MorningBrief {
  MorningBrief._();

  static const notificationId = 7701;

  /// 문장 한 줄. 있는 것만 '·' 로 잇고, 아무것도 없으면 그래도 짧게 한 줄 —
  /// 습관이 되게 알림은 거르지 않는다.
  static String text(AppLocalizations l, MorningBriefData d) {
    if (d.isEmpty) return l.morningBriefEmpty;
    final left = d.budgetLeftPercent;
    return [
      if (d.events > 0) l.morningBriefEvents(d.events),
      if (d.tasks > 0) l.morningBriefTasks(d.tasks),
      if (left != null)
        left < 0 ? l.morningBriefBudgetOver : l.morningBriefBudgetLeft(left),
    ].join(' · ');
  }

  /// [day] 의 재료를 기기 데이터에서 읽는다. 할 일은 홈의 '오늘 할 일'과 같은 기준
  /// (포기한 목표 제외), 예산은 전체 월 예산(category NULL) 대비 그달 지출.
  static Future<MorningBriefData> load(DateTime day) async {
    final db = await DatabaseHelper.database;
    final date = ymd(day);
    final events = await db.rawQuery(
      'SELECT COUNT(*) AS n FROM calendar WHERE date = ?',
      [date],
    );
    final tasks = await db.rawQuery(
      '''
      SELECT COUNT(*) AS n FROM tasks t
      JOIN goals g ON t.goal_id = g.id
      WHERE t.scheduled_date = ? AND t.is_done = 0 AND g.status != 'abandoned'
      ''',
      [date],
    );
    final budgetRows = await db.query(
      'budgets',
      where: 'category IS NULL',
      limit: 1,
    );
    int? left;
    final budget = budgetRows.isEmpty
        ? null
        : (budgetRows.first['amount'] as num?)?.toDouble();
    if (budget != null && budget > 0) {
      final spent =
          ((await db.rawQuery(
                    'SELECT SUM(amount) AS total FROM expenses WHERE date LIKE ?',
                    ['${ym(day)}%'],
                  )).first['total']
                  as num?)
              ?.toDouble() ??
          0;
      left = ((budget - spent) / budget * 100).round();
    }
    return MorningBriefData(
      events: (events.first['n'] as int?) ?? 0,
      tasks: (tasks.first['n'] as int?) ?? 0,
      budgetLeftPercent: left,
    );
  }

  /// 다음 아침 것을 건다(앞의 예약은 대신한다). 꺼져 있으면 걸린 것을 내린다.
  static Future<void> schedule({DateTime? now}) async {
    final settings = DailyBriefSettings();
    await NotificationService.cancel(notificationId);
    if (!await settings.morningEnabled()) return;
    final (hour, minute) = parseHhmm(
      await settings.morningTime(),
      fallback: DailyBriefSettings.defaultMorningTime,
    );
    final when = nextOccurrence(now ?? DateTime.now(), hour, minute);
    final l = await notificationL10n();
    await NotificationService.scheduleBrief(
      id: notificationId,
      title: l.morningBriefTitle,
      body: text(l, await load(when)),
      when: when,
      kind: NotificationKind.morning,
    );
  }
}

class EveningPrompt {
  EveningPrompt._();

  static const notificationId = 7702;

  /// 매일 그 시각에 묻는다(반복 예약 하나). 꺼져 있으면 걸린 것을 내린다.
  static Future<void> schedule({DateTime? now}) async {
    final settings = DailyBriefSettings();
    await NotificationService.cancel(notificationId);
    if (!await settings.eveningEnabled()) return;
    final (hour, minute) = parseHhmm(
      await settings.eveningTime(),
      fallback: DailyBriefSettings.defaultEveningTime,
    );
    final l = await notificationL10n();
    await NotificationService.scheduleBrief(
      id: notificationId,
      title: l.eveningPromptTitle,
      body: l.eveningPromptBody,
      when: nextOccurrence(now ?? DateTime.now(), hour, minute),
      kind: NotificationKind.evening,
      daily: true,
    );
  }
}

/// 앱이 뜨거나 돌아올 때·백그라운드 작업에서 — 둘 다 지금 설정대로 다시 건다.
/// 실패는 삼킨다(알림은 부가 기능이라 앱 흐름을 막지 않는다).
Future<void> scheduleDailyBriefs({DateTime? now}) async {
  try {
    await MorningBrief.schedule(now: now);
  } catch (e) {
    debugPrint('morning brief skipped: $e');
  }
  try {
    await EveningPrompt.schedule(now: now);
  } catch (e) {
    debugPrint('evening prompt skipped: $e');
  }
}
