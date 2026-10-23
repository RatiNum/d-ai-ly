import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/alarms/data/alarm_scheduler.dart';
import '../features/alarms/data/alarm_store.dart';

/// 입력으로 맞춘 알람 기록. 테스트가 가짜로 갈아 끼운다.
final alarmStoreProvider = Provider<AlarmStore>((_) => AlarmStore());

/// 알람 예약·취소(기본값 NotificationService) — 알람 간편 입력과 맞춘 알람 화면이 쓴다.
/// 테스트가 가짜로 갈아 끼운다.
final alarmPlatformProvider = Provider<AlarmPlatform>(
  (_) => const AlarmPlatform(),
);

/// 알람 간편 입력의 지금(기본값 DateTime.now) — '10분 뒤'와 오늘·내일을 정한다.
final alarmClockProvider = Provider<DateTime Function()>((_) => DateTime.now);

/// 아직 울릴 알람 목록(설정 > 맞춘 알람). 알람을 맞추거나 끄거나 고치면 저장소가
/// 알려 와 다시 읽는다 — 쓰는 쪽이 이 프로바이더를 무효화하지 않아도 된다.
final savedAlarmsProvider = FutureProvider.autoDispose<List<SavedAlarm>>((ref) {
  void reload() => ref.invalidateSelf();
  AlarmStore.changes.addListener(reload);
  ref.onDispose(() => AlarmStore.changes.removeListener(reload));
  return ref.watch(alarmStoreProvider).all();
});
