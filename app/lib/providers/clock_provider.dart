import 'dart:async';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// 지금 시각에 따라 바뀌는 값 — 오늘 날짜와 '시간 자동' 테마의 밤/낮.
///
/// keep-alive 프로바이더와 화면은 만들 때의 `DateTime.now()` 를 계속 들고 있어서, 앱을
/// 켜 둔 채 자정을 넘기면 '오늘 할 일'·'오늘 일정'이 어제 것으로 남았다. 이 값들을 watch
/// 하면 경계(자정, 07:00·19:00)에서 타이머로, 앱이 다시 앞으로 올 때 [ClockValue.refresh]
/// 로 다시 계산된다(잠든 사이 타이머가 밀리거나 기기 시각이 바뀌었을 수 있다).

/// 테스트용 시계(기본 [DateTime.now]).
@visibleForTesting
DateTime Function() appClock = DateTime.now;

/// 오늘(그날 0시). 날짜를 키로 쓰는 프로바이더와 '오늘' 기준 화면이 watch 한다.
final currentDayProvider = NotifierProvider<CurrentDay, DateTime>(
  CurrentDay.new,
);

/// '시간 자동' 테마의 밤(19시~7시)인가.
final isNightProvider = NotifierProvider<IsNight, bool>(IsNight.new);

/// 지금 시각의 함수인 값. 다음 경계에 타이머를 걸어 두고, 값이 바뀔 때만 알린다.
abstract class ClockValue<T> extends Notifier<T> {
  Timer? _timer;

  T valueAt(DateTime now);

  /// [now] 다음에 값이 바뀔 수 있는 시각.
  DateTime nextBoundaryAfter(DateTime now);

  @override
  T build() {
    ref.onDispose(() => _timer?.cancel());
    final now = appClock();
    _arm(now);
    return valueAt(now);
  }

  void _arm(DateTime now) {
    _timer?.cancel();
    // 경계 직후에 깨도록 1초 여유(타이머가 조금 일찍 울려도 같은 값을 다시 걸지 않게).
    final wait =
        nextBoundaryAfter(now).difference(now) + const Duration(seconds: 1);
    _timer = Timer(wait.isNegative ? Duration.zero : wait, refresh);
  }

  /// 지금 시각으로 다시 맞춘다. 값이 그대로면 아무도 다시 그리지 않는다.
  void refresh() {
    final now = appClock();
    final next = valueAt(now);
    if (next != state) state = next;
    _arm(now);
  }
}

class CurrentDay extends ClockValue<DateTime> {
  @override
  DateTime valueAt(DateTime now) => DateTime(now.year, now.month, now.day);

  @override
  DateTime nextBoundaryAfter(DateTime now) =>
      DateTime(now.year, now.month, now.day + 1);
}

/// '시간 자동' 테마의 낮 시작·밤 시작 시(時).
const dayStartHour = 7;
const nightStartHour = 19;

bool isNightAt(DateTime now) =>
    now.hour >= nightStartHour || now.hour < dayStartHour;

class IsNight extends ClockValue<bool> {
  @override
  bool valueAt(DateTime now) => isNightAt(now);

  @override
  DateTime nextBoundaryAfter(DateTime now) {
    if (now.hour < dayStartHour) {
      return DateTime(now.year, now.month, now.day, dayStartHour);
    }
    if (now.hour < nightStartHour) {
      return DateTime(now.year, now.month, now.day, nightStartHour);
    }
    return DateTime(now.year, now.month, now.day + 1, dayStartHour);
  }
}
