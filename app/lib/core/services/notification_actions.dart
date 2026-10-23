import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/calendar/data/calendar_reminders.dart' show reminderKey;
import '../../features/goals/data/goals_repository.dart';
import '../../l10n/app_localizations.dart';
import '../database/database_helper.dart';
import '../launch/app_actions.dart';
import '../settings/app_prefs.dart';
import '../utils/date_keys.dart';
import 'notification_service.dart';

/// 알림에서 바로 답하기 — 알림 종류별 버튼과, 버튼이 눌렸을 때 할 일.
///
/// 버튼은 두 갈래로 온다. 앱을 앞으로 부르는 버튼(간편 입력·일정 보기)과 본문 탭은
/// 메인 isolate 의 [NotificationActions.onResponse] 로, 앱을 부르지 않는 버튼(완료·
/// 내일로·30분 뒤 다시·답장)은 화면 없는 별도 isolate 의
/// [notificationActionBackground] 로 온다(Android·iOS). macOS 는 모두 메인 isolate 다.
/// 두 길이 같은 [NotificationActions.perform] 을 지나고, 결과를 화면에 어떻게
/// 전하느냐만 다르다 — 메인 isolate 는 [AppActionBus] 로 바로, 백그라운드는 prefs 에
/// 적어 두었다가 앱이 뜰 때 [NotificationActions.drainQueued] 가 넘긴다.

/// 알림 버튼 id. 어떤 알림에 붙었든 id 가 할 일을 정한다.
class NotificationActionIds {
  NotificationActionIds._();

  static const taskDone = 'task_done';
  static const taskTomorrow = 'task_tomorrow';
  static const remindLater = 'remind_later';
  static const reply = 'reply';
  static const quickEntry = 'quick_entry';
  static const openCalendar = 'open_calendar';
}

/// 버튼이 붙는 알림의 종류. [category] 는 Darwin 카테고리 id(초기화 때 등록).
enum NotificationKind {
  /// 목표 넛지 — 그 목표의 다음 할 일을 [완료] [내일로].
  nudgeTask('nudge_task'),

  /// 일정 알림 — [30분 뒤 다시].
  reminder('reminder'),

  /// 저녁 한 줄 기록 — 답장 입력 + [간편 입력].
  evening('evening'),

  /// 아침 브리핑 — [일정 보기] [기록하기].
  morning('morning');

  const NotificationKind(this.category);

  final String category;
}

/// 화면 없는 곳(알림 예약·백그라운드 isolate)에서 앱 언어의 문구를 쓴다.
/// 설정을 읽지 못하면 한국어.
Future<AppLocalizations> notificationL10n() async {
  var code = 'ko';
  try {
    code = switch (await AppPrefs().languageChoice()) {
      'en' => 'en',
      'system' => PlatformDispatcher.instance.locale.languageCode,
      _ => 'ko',
    };
  } catch (e) {
    debugPrint('notification language unavailable: $e');
  }
  return lookupAppLocalizations(Locale(code == 'en' ? 'en' : 'ko'));
}

/// 알림 종류별 버튼. 제목은 앱 언어를 따른다.
class NotificationButtons {
  NotificationButtons._();

  /// Darwin(iOS·macOS) 카테고리 — 플러그인 초기화 때 한 번 등록한다.
  /// 앞으로 오는(foreground) 버튼만 앱을 띄우고, 나머지는 백그라운드에서 처리한다.
  static Future<List<DarwinNotificationCategory>> darwin() async {
    final l = await notificationL10n();
    const front = {DarwinNotificationActionOption.foreground};
    return [
      DarwinNotificationCategory(
        NotificationKind.nudgeTask.category,
        actions: [
          DarwinNotificationAction.plain(
            NotificationActionIds.taskDone,
            l.notifTaskDone,
          ),
          DarwinNotificationAction.plain(
            NotificationActionIds.taskTomorrow,
            l.notifTaskTomorrow,
          ),
        ],
      ),
      DarwinNotificationCategory(
        NotificationKind.reminder.category,
        actions: [
          DarwinNotificationAction.plain(
            NotificationActionIds.remindLater,
            l.notifRemindLater,
          ),
        ],
      ),
      DarwinNotificationCategory(
        NotificationKind.evening.category,
        actions: [
          DarwinNotificationAction.text(
            NotificationActionIds.reply,
            l.notifReply,
            buttonTitle: l.notifReplySend,
            placeholder: l.notifReplyHint,
          ),
          DarwinNotificationAction.plain(
            NotificationActionIds.quickEntry,
            l.quickEntry,
            options: front,
          ),
        ],
      ),
      DarwinNotificationCategory(
        NotificationKind.morning.category,
        actions: [
          DarwinNotificationAction.plain(
            NotificationActionIds.openCalendar,
            l.notifOpenCalendar,
            options: front,
          ),
          DarwinNotificationAction.plain(
            NotificationActionIds.quickEntry,
            l.notifRecord,
            options: front,
          ),
        ],
      ),
    ];
  }

  /// Android 버튼 — 알림을 띄울 때마다 붙인다. [showsUserInterface] 가 없는 버튼은
  /// 앱을 띄우지 않고 백그라운드 isolate 로 간다.
  static Future<List<AndroidNotificationAction>> android(
    NotificationKind kind,
  ) async {
    final l = await notificationL10n();
    return switch (kind) {
      NotificationKind.nudgeTask => [
        AndroidNotificationAction(
          NotificationActionIds.taskDone,
          l.notifTaskDone,
        ),
        AndroidNotificationAction(
          NotificationActionIds.taskTomorrow,
          l.notifTaskTomorrow,
        ),
      ],
      NotificationKind.reminder => [
        AndroidNotificationAction(
          NotificationActionIds.remindLater,
          l.notifRemindLater,
        ),
      ],
      NotificationKind.evening => [
        AndroidNotificationAction(
          NotificationActionIds.reply,
          l.notifReply,
          inputs: [AndroidNotificationActionInput(label: l.notifReplyHint)],
        ),
        AndroidNotificationAction(
          NotificationActionIds.quickEntry,
          l.quickEntry,
          showsUserInterface: true,
        ),
      ],
      NotificationKind.morning => [
        AndroidNotificationAction(
          NotificationActionIds.openCalendar,
          l.notifOpenCalendar,
          showsUserInterface: true,
        ),
        AndroidNotificationAction(
          NotificationActionIds.quickEntry,
          l.notifRecord,
          showsUserInterface: true,
        ),
      ],
    };
  }
}

/// 버튼 하나를 처리한 결과 — 화면에 전할 것만 담는다(DB 변경은 이미 끝났다).
class NotificationOutcome {
  const NotificationOutcome({this.reply, this.open, this.tasksChanged = false});

  static const none = NotificationOutcome();

  /// 답장 문장 — 입력바의 평소 경로로 보낸다.
  final String? reply;

  /// 열어 달라는 화면.
  final AppAction? open;

  /// 할 일이 바뀌어 목표·할 일 화면을 다시 읽어야 한다.
  final bool tasksChanged;
}

/// 백그라운드 isolate 진입점 — 앱을 띄우지 않는 버튼(완료·내일로·30분 뒤 다시·답장).
/// 플러그인이 별도 엔진을 띄워 부르므로 최상위 함수여야 하고, 화면·프로바이더가 없다.
@pragma('vm:entry-point')
Future<void> notificationActionBackground(NotificationResponse response) =>
    NotificationActions.onBackgroundResponse(response);

class NotificationActions {
  NotificationActions._();

  static const _kQueuedReplies = 'notification_queued_replies';
  static const _kTasksChanged = 'notification_tasks_changed';

  /// 넛지 알림의 payload — 버튼이 다룰 할 일.
  static String taskPayload(int taskId) => jsonEncode({'task': taskId});

  static int? taskIdOf(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      return decoded is Map ? decoded['task'] as int? : null;
    } catch (_) {
      return null;
    }
  }

  /// 버튼 없이 본문을 누르면 탭 하나를 여는 알림(결제 알림 요약 → 가계부)의 payload.
  static String openTabPayload(int index) => jsonEncode({'open_tab': index});

  static int? openTabOf(String? payload) {
    if (payload == null || payload.isEmpty) return null;
    try {
      final decoded = jsonDecode(payload);
      return decoded is Map ? decoded['open_tab'] as int? : null;
    } catch (_) {
      return null;
    }
  }

  /// 메인 isolate 가 받는 응답 — 본문 탭, 앱을 띄우는 버튼, macOS 의 모든 버튼.
  static Future<void> onResponse(NotificationResponse response) async {
    try {
      final outcome = await perform(response);
      final bus = AppActionBus.instance;
      if (outcome.reply != null) bus.submitText(outcome.reply!);
      if (outcome.tasksChanged) bus.dispatch(const RefreshTasks());
      if (outcome.open != null) bus.dispatch(outcome.open!);
    } catch (e) {
      debugPrint('notification action failed: $e');
    }
  }

  /// 화면 없는 isolate 가 받는 응답 — 결과를 prefs 에 적어 두고, 앱이 다음에 뜨거나
  /// 돌아올 때 [drainQueued] 가 화면에 반영한다.
  static Future<void> onBackgroundResponse(
    NotificationResponse response,
  ) async {
    try {
      final outcome = await perform(response);
      if (outcome.reply != null) await queueReply(outcome.reply!);
      if (outcome.tasksChanged) await _markTasksChanged();
    } catch (e) {
      debugPrint('background notification action failed: $e');
    }
  }

  /// 버튼 id 에 따라 할 일을 한다. 본문 탭은 앱을 여는 것으로 끝이라 아무것도 하지
  /// 않는다 — payload 가 열 탭을 적어 둔 알림([openTabPayload])만 그 탭을 연다.
  static Future<NotificationOutcome> perform(
    NotificationResponse response,
  ) async {
    if (response.notificationResponseType !=
        NotificationResponseType.selectedNotificationAction) {
      final tab = openTabOf(response.payload);
      return tab == null
          ? NotificationOutcome.none
          : NotificationOutcome(open: OpenTab(tab));
    }
    switch (response.actionId) {
      case NotificationActionIds.taskDone:
        final id = taskIdOf(response.payload);
        if (id == null) return NotificationOutcome.none;
        await TasksRepository().completeTask(id);
        return const NotificationOutcome(tasksChanged: true);
      case NotificationActionIds.taskTomorrow:
        final id = taskIdOf(response.payload);
        if (id == null) return NotificationOutcome.none;
        await moveTaskByOneDay(id);
        return const NotificationOutcome(tasksChanged: true);
      case NotificationActionIds.remindLater:
        final id = response.id;
        if (id != null) await snoozeReminder(id, response.payload);
        return NotificationOutcome.none;
      case NotificationActionIds.reply:
        final text = response.input?.trim() ?? '';
        return text.isEmpty
            ? NotificationOutcome.none
            : NotificationOutcome(reply: text);
      case NotificationActionIds.quickEntry:
        return const NotificationOutcome(open: OpenQuickMoney());
      case NotificationActionIds.openCalendar:
        return const NotificationOutcome(open: OpenTab.calendar);
    }
    return NotificationOutcome.none;
  }

  /// 할 일을 예정일 하루 뒤로 옮긴다(예정일이 없으면 내일). 재조정 표시를 남긴다.
  static Future<void> moveTaskByOneDay(int taskId, {DateTime? now}) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'tasks',
      columns: ['scheduled_date', 'is_done'],
      where: 'id = ?',
      whereArgs: [taskId],
      limit: 1,
    );
    if (rows.isEmpty || rows.first['is_done'] == 1) return;
    final base =
        DateTime.tryParse(rows.first['scheduled_date'] as String? ?? '') ??
        (now ?? DateTime.now());
    await TasksRepository().setTaskSchedule(
      taskId,
      date: ymd(DateTime(base.year, base.month, base.day + 1)),
      rescheduled: 1,
    );
  }

  /// 같은 일정 알림을 30분 뒤에 한 번 더 — 그 알림에는 다시 미루기 버튼이 없다.
  /// payload 는 [reminderKey] 형식('시각|제목|본문')이라 제목·본문을 거기서 꺼낸다.
  static const snoozeDelay = Duration(minutes: 30);

  static Future<void> snoozeReminder(
    int id,
    String? payload, {
    DateTime? now,
  }) async {
    final parts = (payload ?? '').split('|');
    if (parts.length < 3) return;
    final when = (now ?? DateTime.now()).add(snoozeDelay);
    final title = parts[1];
    final body = parts[2];
    await NotificationService.scheduleOnce(
      id: id,
      title: title,
      body: body,
      when: when,
      payload: '${reminderKey(title, body, when)}|snoozed',
      remindLater: false,
    );
  }

  /// 백그라운드에서 받은 답장을 앱이 뜰 때까지 들고 있는다.
  static Future<void> queueReply(String text) async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final queued = p.getStringList(_kQueuedReplies) ?? const [];
    await p.setStringList(_kQueuedReplies, [...queued, text]);
  }

  /// 들고 있던 답장을 꺼내고 비운다. 다른 isolate 가 적은 값이라 캐시를 다시 읽는다.
  static Future<List<String>> takeQueuedReplies() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final queued = p.getStringList(_kQueuedReplies) ?? const [];
    if (queued.isNotEmpty) await p.remove(_kQueuedReplies);
    return queued;
  }

  static Future<void> _markTasksChanged() async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kTasksChanged, true);
  }

  static Future<bool> takeTasksChanged() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final changed = p.getBool(_kTasksChanged) ?? false;
    if (changed) await p.remove(_kTasksChanged);
    return changed;
  }

  /// 앱이 뜨거나 돌아올 때 — 밀린 답장은 입력바로, 바뀐 할 일은 화면으로.
  static Future<void> drainQueued() async {
    try {
      final bus = AppActionBus.instance;
      for (final text in await takeQueuedReplies()) {
        bus.submitText(text);
      }
      if (await takeTasksChanged()) bus.dispatch(const RefreshTasks());
    } catch (e) {
      debugPrint('queued notification replies unavailable: $e');
    }
  }
}
