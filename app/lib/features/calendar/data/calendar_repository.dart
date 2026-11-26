import 'package:flutter/foundation.dart' show debugPrint;

import '../../../core/database/database_helper.dart';
import '../../../core/utils/date_keys.dart';
import '../device/device_calendar_mirror.dart';
import 'calendar_reminders.dart';

class CalendarRepository {
  /// [mirror] 는 테스트 주입용 — 기본은 이 기기의 기기 캘린더 미러(설정이 꺼져 있으면
  /// 아무것도 쓰지 않는다).
  CalendarRepository({DeviceCalendarMirror? mirror})
    : _mirror = mirror ?? DeviceCalendarMirror();

  final DeviceCalendarMirror _mirror;

  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none', // none / daily / weekly / monthly
    String? endTime,
  }) async {
    final db = await DatabaseHelper.database;
    final row = <String, Object?>{
      'title': title,
      'date': date,
      'time': time,
      'alarm_yn': alarmYn,
      'memo': memo,
      'repeat': repeat,
      'end_time': ?endTime,
      'created_at': DateTime.now().toIso8601String(),
    };
    final id = await db.insert('calendar', row);
    if (alarmYn == 1) {
      await CalendarReminders.sync({
        'id': id,
        'title': title,
        'date': date,
        'time': time,
        'alarm_yn': 1,
      }, allowLate: true);
    }
    await mirrorInserted([
      {...row, 'id': id},
    ]);
    return id;
  }

  /// 넣은 행을 기기 캘린더에도 쓰고(미러가 켜져 있을 때) 기기 쪽 id 를 남긴다. 저장소를
  /// 거치지 않고 넣은 행(정기 일정 펼치기)도 이걸로 쓴다. 실패해도 던지지 않는다.
  Future<void> mirrorInserted(List<Map<String, Object?>> rows) async {
    final deviceIds = await _mirror.created(rows);
    for (var i = 0; i < deviceIds.length; i++) {
      final deviceId = deviceIds[i];
      if (deviceId == null) continue;
      try {
        final db = await DatabaseHelper.database;
        await db.update(
          'calendar',
          {'device_event_id': deviceId},
          where: 'id = ?',
          whereArgs: [rows[i]['id']],
        );
      } catch (e) {
        debugPrint('device calendar link failed: $e');
      }
    }
  }

  /// 지운 일정을 같은 내용으로 되살린다(삭제 되돌리기). id 는 새로 난다.
  Future<int> restoreEvent(Map<String, dynamic> row) => insertEvent(
    title: row['title'] as String? ?? '',
    date: row['date'] as String? ?? '',
    time: row['time'] as String?,
    alarmYn: row['alarm_yn'] == 1 ? 1 : 0,
    memo: row['memo'] as String?,
    repeat: row['repeat'] as String? ?? 'none',
    endTime: row['end_time'] as String?,
  );

  /// 반복 규칙이 있는 일정(정기 일정 템플릿).
  Future<List<Map<String, dynamic>>> getRecurringTemplates() async {
    final db = await DatabaseHelper.database;
    return db.query(
      'calendar',
      where: "repeat IS NOT NULL AND repeat != 'none'",
    );
  }

  Future<List<Map<String, dynamic>>> getAllEvents() async {
    final db = await DatabaseHelper.database;
    return db.query('calendar', orderBy: 'date ASC, time ASC');
  }

  Future<List<Map<String, dynamic>>> getEventsByDate(String date) async {
    final db = await DatabaseHelper.database;
    return db.query(
      'calendar',
      where: 'date = ?',
      whereArgs: [date],
      orderBy: 'time ASC',
    );
  }

  /// null 인 인자는 건드리지 않는다. 시각을 '종일'로 비우려면 [clearTime].
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async {
    final db = await DatabaseHelper.database;
    final values = <String, Object?>{};
    if (title != null) values['title'] = title;
    if (date != null) values['date'] = date;
    if (clearTime) {
      values['time'] = null;
    } else if (time != null) {
      values['time'] = time;
    }
    if (alarmYn != null) values['alarm_yn'] = alarmYn;
    if (repeat != null) values['repeat'] = repeat;
    if (memo != null) values['memo'] = memo;
    if (values.isEmpty) return;
    await db.update('calendar', values, where: 'id = ?', whereArgs: [id]);
    // 날짜·시각·알람 여부가 바뀌었을 수 있다 — 저장된 행 기준으로 알림을 다시 맞춘다.
    // 그 셋이 바뀐 경우에만 놓친 알림 시각을 곧 알림으로 메운다(제목만 고치면 그대로).
    final row = await db.query('calendar', where: 'id = ?', whereArgs: [id]);
    if (row.isNotEmpty) {
      await CalendarReminders.sync(
        row.first,
        allowLate: date != null || time != null || clearTime || alarmYn != null,
      );
      await _mirror.updated(row.first);
    }
  }

  /// 끝 시각만 바꾼다(null 이면 뺀다) — 평소 길이로 채운 끝 빼기, 오전/오후 정정.
  Future<void> setEndTime(int id, String? endTime) async {
    final db = await DatabaseHelper.database;
    await db.update(
      'calendar',
      {'end_time': endTime},
      where: 'id = ?',
      whereArgs: [id],
    );
    final row = await db.query('calendar', where: 'id = ?', whereArgs: [id]);
    if (row.isNotEmpty) await _mirror.updated(row.first);
  }

  /// 일정 분류(업무·약속 …)를 정한다. null 이면 제목으로 짐작, 'none' 이면 분류 없음.
  Future<void> setCategory(int id, String? category) async {
    final db = await DatabaseHelper.database;
    await db.update(
      'calendar',
      {'category': category},
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteEvent(int id) async {
    final db = await DatabaseHelper.database;
    // 지우기 전에 기기 쪽 짝을 적어 둔다.
    final linked = await db.query(
      'calendar',
      columns: ['device_event_id'],
      where: 'id = ?',
      whereArgs: [id],
    );
    await db.delete('calendar', where: 'id = ?', whereArgs: [id]);
    await CalendarReminders.cancel(id);
    await _mirror.deleted(
      linked.isEmpty ? null : linked.first['device_event_id'] as String?,
    );
  }

  /// 앞으로 올 알람 일정의 알림을 지금 DB 에 맞춘다(앱 시작 시). 걸려 있는 알림과
  /// 비교해 바뀐 것만 다시 걸고, 지운 일정·복원 전 기록의 알림은 취소한다. ID 가 일정마다
  /// 고정이라 여러 번 불러도 같은 알림 하나만 남는다. 다른 기기에서 복원한 백업도
  /// 이걸로 살아난다.
  Future<void> resyncReminders({DateTime? now}) async {
    final db = await DatabaseHelper.database;
    final today = ymd(now ?? DateTime.now());
    final rows = await db.query(
      'calendar',
      where: 'alarm_yn = 1 AND date >= ?',
      whereArgs: [today],
    );
    await CalendarReminders.resync(rows, now: now);
  }
}
