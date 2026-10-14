import 'dart:convert';

import 'package:flutter/foundation.dart' show ValueNotifier, debugPrint;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/services/notification_service.dart';

/// 입력으로 맞춘 알람(set_alarm) 하나.
///
/// 알람은 OS 알림 예약으로만 존재해서 앱이 목록을 보여 줄 수도, 나중에 끌 수도 없었다
/// (방금 맞춘 것을 6초 안에 되돌리는 것뿐). 예약할 때 여기에 함께 남긴다. 일정이 아니라
/// 기기에 걸린 예약이라 DB·백업이 아니라 기기 설정 저장소에 둔다.
class SavedAlarm {
  const SavedAlarm({
    required this.id,
    required this.label,
    required this.time,
    this.repeat,
    this.date,
    required this.createdAt,
  });

  /// 알림 예약 id(요일 반복은 요일마다 id*10+요일).
  final int id;
  final String label;

  /// 'HH:MM'.
  final String time;

  /// set_alarm 의 repeat 문자열 그대로([parseAlarmRepeat] 가 읽는다). 한 번이면 null.
  final String? repeat;

  /// 그 날 한 번만 울리는 알람의 'YYYY-MM-DD'.
  final String? date;

  final DateTime createdAt;

  bool get repeats => parseAlarmRepeat(repeat).kind != AlarmRepeatKind.once;

  /// 한 번짜리 알람이 울리는 시각. 날짜가 없으면 맞춘 뒤 처음 오는 그 시각.
  /// 반복 알람이거나 시각이 깨졌으면 null.
  DateTime? get onceAt {
    if (repeats) return null;
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(time);
    if (m == null) return null;
    final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
    final d = date == null ? null : DateTime.tryParse(date!);
    if (d != null) return DateTime(d.year, d.month, d.day, h, min);
    final c = createdAt;
    final today = DateTime(c.year, c.month, c.day, h, min);
    return today.isAfter(c)
        ? today
        : DateTime(c.year, c.month, c.day + 1, h, min);
  }

  /// 이미 울리고 끝난 한 번짜리 알람인가.
  bool isOver(DateTime now) => onceAt?.isBefore(now) ?? false;

  SavedAlarm withTime(String time) => SavedAlarm(
    id: id,
    label: label,
    time: time,
    repeat: repeat,
    date: date,
    createdAt: createdAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'label': label,
    'time': time,
    'repeat': repeat,
    'date': date,
    'created_at': createdAt.toIso8601String(),
  };

  static SavedAlarm? fromJson(Object? json) {
    if (json is! Map) return null;
    final id = json['id'], label = json['label'], time = json['time'];
    final created = DateTime.tryParse('${json['created_at']}');
    if (id is! int || label is! String || time is! String || created == null) {
      return null;
    }
    return SavedAlarm(
      id: id,
      label: label,
      time: time,
      repeat: json['repeat'] as String?,
      date: json['date'] as String?,
      createdAt: created,
    );
  }
}

/// 맞춘 알람 목록. 기록은 알림 예약을 돕는 부가 정보라 실패해도 예약 흐름을 막지 않고,
/// 호출부는 기다리지 않아도 된다. 바꾸고 나면 [changes] 로 알려 목록 화면이 다시 읽는다
/// (시연 레이아웃에서 다른 칸이 맞춘 알람도 바로 보인다).
class AlarmStore {
  static const prefsKey = 'saved_alarms';

  /// 목록이 바뀔 때마다 1씩 오른다.
  static final ValueNotifier<int> changes = ValueNotifier(0);

  /// 아직 울릴 알람(반복 알람 + 시각이 남은 한 번짜리), 시각 순. 끝난 것은 함께 정리한다.
  Future<List<SavedAlarm>> all({DateTime? now}) async {
    final at = now ?? DateTime.now();
    final p = await SharedPreferences.getInstance();
    final saved = _decode(p.getString(prefsKey));
    final live = saved.where((a) => !a.isOver(at)).toList();
    if (live.length != saved.length) await p.setString(prefsKey, _encode(live));
    return live..sort((a, b) => a.time.compareTo(b.time));
  }

  Future<void> add(SavedAlarm alarm) => _update(
    (list) => list
      ..removeWhere((a) => a.id == alarm.id)
      ..add(alarm),
    'add',
  );

  /// 오전/오후 정정처럼 같은 알람의 시각만 바뀌었을 때.
  Future<void> updateTime(int id, String time) => _update(
    (list) => [for (final a in list) a.id == id ? a.withTime(time) : a],
    'update',
  );

  Future<void> remove(int id) =>
      _update((list) => list..removeWhere((a) => a.id == id), 'remove');

  Future<void> _update(
    List<SavedAlarm> Function(List<SavedAlarm>) change,
    String what,
  ) async {
    try {
      final p = await SharedPreferences.getInstance();
      // 읽고·고치고·쓰기를 await 없이 한 번에 — 맞추자마자 되돌리는 것처럼 겹친 호출이
      // 서로의 변경을 덮지 않는다(설정 저장소는 값을 메모리에 바로 반영한다).
      final next = change(_decode(p.getString(prefsKey)));
      final saving = p.setString(prefsKey, _encode(next));
      changes.value++;
      await saving;
    } catch (e) {
      debugPrint('alarm record $what skipped: $e');
    }
  }

  static List<SavedAlarm> _decode(String? raw) {
    if (raw == null) return [];
    try {
      return [for (final j in jsonDecode(raw) as List) ?SavedAlarm.fromJson(j)];
    } catch (_) {
      return [];
    }
  }

  static String _encode(List<SavedAlarm> list) =>
      jsonEncode([for (final a in list) a.toJson()]);
}

/// 알람 하나를 끈다 — 그 알람이 쓸 수 있는 예약을 모두 취소하고(요일 반복은
/// id*10+요일) 목록에서 뺀다.
Future<void> turnOffAlarm(
  int id, {
  required AlarmStore store,
  Future<void> Function(int id)? cancel,
}) async {
  final c = cancel ?? NotificationService.cancel;
  await c(id);
  for (var d = 1; d <= 7; d++) {
    await c(id * 10 + d);
  }
  await store.remove(id);
}
