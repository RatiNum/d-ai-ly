import 'dart:async' show unawaited;

import '../../../core/services/notification_service.dart';
import '../../../core/utils/date_keys.dart';
import 'alarm_store.dart';

/// 알람 예약(기본값 NotificationService.scheduleAlarm) — 테스트에서 교체 가능.
typedef AlarmScheduler =
    Future<bool> Function({
      required int id,
      required String label,
      required String time,
      String? repeat,
    });

/// 날짜가 있는 한 번짜리 알람 예약(기본값 NotificationService.scheduleAlarmOnce).
typedef OneShotAlarmScheduler =
    Future<bool> Function({
      required int id,
      required String label,
      required DateTime when,
    });

/// 'YYYY-MM-DD' + 'HH:MM' → 그 시각. 형식이 아니면 null.
DateTime? alarmMoment(Object? date, String time) {
  final d = date is String
      ? RegExp(r'^(\d{4})-(\d{2})-(\d{2})$').firstMatch(date)
      : null;
  final t = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(time);
  if (d == null || t == null) return null;
  return DateTime(
    int.parse(d.group(1)!),
    int.parse(d.group(2)!),
    int.parse(d.group(3)!),
    int.parse(t.group(1)!),
    int.parse(t.group(2)!),
  );
}

/// 알림 예약·취소(기본값 NotificationService) — 알람 간편 입력과 맞춘 알람 화면이 쓰고,
/// 테스트는 가짜로 갈아 끼운다(alarmPlatformProvider).
class AlarmPlatform {
  const AlarmPlatform({
    this.schedule = NotificationService.scheduleAlarm,
    this.scheduleOnce = NotificationService.scheduleAlarmOnce,
    this.cancel = NotificationService.cancel,
  });

  final AlarmScheduler schedule;
  final OneShotAlarmScheduler scheduleOnce;
  final Future<void> Function(int id) cancel;
}

/// 새 알람 id — 입력과 같은 규칙(지금 밀리초의 끝 다섯 자리). [taken] 과 겹치면 하나씩 민다.
int newAlarmId({Iterable<int> taken = const []}) {
  final used = taken.toSet();
  var id = DateTime.now().millisecondsSinceEpoch.remainder(100000);
  while (used.contains(id)) {
    id = (id + 1) % 100000;
  }
  return id;
}

/// [live] 알람들과 알림 예약 id 가 겹치지 않는 새 알람 id. 요일 반복은 id*10+요일로도
/// 예약해서, 겹치면 새 예약이 다른 알람의 예약을 덮거나 고친 알람을 끌 때 새 알람까지
/// 취소된다.
int newAlarmIdBeside(Iterable<int> live) {
  final used = <int>{};
  for (final id in live) {
    used.add(id);
    for (var d = 1; d <= 7; d++) {
      used.add(id * 10 + d);
      // 새 알람의 요일 예약(새 id*10+요일)이 이 알람의 id 와 같아지는 경우.
      if (id > d && (id - d) % 10 == 0) used.add((id - d) ~/ 10);
    }
  }
  return newAlarmId(taken: used);
}

/// 알람 하나를 맞추고 맞춘 알람 목록에 남긴다 — 입력(set_alarm)과 알람 간편 입력이 같은
/// 길로 맞춘다.
///
/// 반복이 없고 날짜가 있으면 그 날 그 시각에 한 번('면접 하루 전 저녁 8시'), 아니면 다음 그
/// 시각에 건다(반복 해석은 [parseAlarmRepeat]). 날짜 칸이 없던 때는 다음 20:00(오늘 밤)에
/// 울렸다. 이미 지난 시각이면(모델이 오늘 날짜를 붙인 '7시에 깨워줘') 예전처럼 다음 그
/// 시각으로 두고 날짜는 남기지 않는다.
///
/// 예약하지 못하면(알림을 못 쓰는 플랫폼·권한 거부) 목록에 남기지 않고 null — 호출부는
/// '맞췄어요'라고 말하지 않는다. 예약만으로는 나중에 보거나 끌 수 없어 설정 > 맞춘 알람
/// 목록에 남기는데, 기록은 부가 정보라 기다리지 않는다(실패해도 알람은 이미 걸렸다).
/// [remember] 가 false 면 최근 타일에 넣지 않는다('10분 뒤'처럼 다시 쓸 일 없는 시각).
Future<SavedAlarm?> setAlarm({
  required AlarmStore store,
  required String label,
  required String time,
  String? repeat,
  Object? date,
  int? id,
  DateTime? now,
  DateTime? createdAt,
  bool remember = true,
  AlarmScheduler? schedule,
  OneShotAlarmScheduler? scheduleOnce,
}) async {
  final alarmId = id ?? newAlarmId();
  final once = (repeat == null || repeat.trim().isEmpty)
      ? alarmMoment(date, time)
      : null;
  final alarmDate = once != null && once.isAfter(now ?? DateTime.now())
      ? date as String
      : null;
  final scheduled = alarmDate != null
      ? await (scheduleOnce ?? NotificationService.scheduleAlarmOnce)(
          id: alarmId,
          label: label,
          when: once!,
        )
      : await (schedule ?? NotificationService.scheduleAlarm)(
          id: alarmId,
          label: label,
          time: time,
          repeat: repeat,
        );
  if (!scheduled) return null;
  final alarm = SavedAlarm(
    id: alarmId,
    label: label,
    time: time,
    repeat: (repeat == null || repeat.trim().isEmpty) ? null : repeat,
    date: alarmDate,
    createdAt: createdAt ?? DateTime.now(),
  );
  unawaited(store.add(alarm, remember: remember));
  return alarm;
}

/// 끈 알람을 다시 맞춘다(끄기·고치기의 되돌리기) — 같은 id·이름·시각·반복으로.
///
/// 날짜 없이 맞춘 한 번짜리는 원래 울릴 시각(그 날)으로 건다. 그 시각이 그새 지났으면
/// 처음 맞출 때처럼 다음 그 시각이다. 이미 최근 타일에 있는 알람이라 다시 넣지 않는다.
Future<SavedAlarm?> restoreAlarm(
  SavedAlarm alarm, {
  required AlarmStore store,
  DateTime? now,
  AlarmScheduler? schedule,
  OneShotAlarmScheduler? scheduleOnce,
}) {
  final at = alarm.onceAt;
  return setAlarm(
    store: store,
    label: alarm.label,
    time: alarm.time,
    repeat: alarm.repeat,
    date: alarm.date ?? (at == null ? null : ymd(at)),
    id: alarm.id,
    now: now,
    // 반복 알람은 맞춘 날을 그대로(주기를 그 날 기준으로 읽는다), 한 번짜리는 지금부터.
    createdAt: alarm.repeats ? alarm.createdAt : now,
    remember: false,
    schedule: schedule,
    scheduleOnce: scheduleOnce,
  );
}
