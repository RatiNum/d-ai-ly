import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../../core/services/korean_datetime.dart';
import '../../../core/services/notification_service.dart';
import '../../calendar/data/calendar_repository.dart';
import '../../insights/data/interaction_repository.dart';
import '../../insights/patterns/event_duration.dart'
    show hhmmPlus, minutesBetween;
import '../../exhibit/data/exhibit_probe.dart';
import '../../usability/data/usability_probe.dart';
import 'function_dispatcher.dart';

/// 오전/오후를 규칙이 골라 저장한 레코드 — 결과 카드의 원탭 정정 대상.
///
/// 3계층 대응의 3층(비차단 정정)이다. 되묻지 않고 기본값으로 저장했으니, 틀렸을
/// 때 사용자가 한 번의 터치로 뒤집을 수 있어야 하고 그 정정은 학습 재료로 남는다.
@immutable
class AmbiguousTime {
  const AmbiguousTime({
    required this.kind,
    required this.id,
    required this.time,
    required this.label,
    this.repeat,
    this.date,
    this.endTime,
  });

  /// 'calendar' | 'alarm'
  final String kind;

  /// calendar 행 id 또는 알람 예약 id.
  final int id;

  /// 저장된 'HH:MM'.
  final String time;

  /// 일정 제목 또는 알람 라벨(재예약에 필요).
  final String label;

  /// 알람 반복 규칙(재예약에 필요).
  final String? repeat;

  /// 한 번짜리 알람의 날짜('YYYY-MM-DD'). 정정해도 그 날에 다시 건다.
  final String? date;

  /// 일정의 끝 'HH:MM'(없으면 null). 시작을 뒤집으면 길이를 지켜 함께 옮긴다.
  final String? endTime;

  int get hour => int.parse(time.substring(0, 2));

  /// 12시간제 시(1~12) — 문구와 학습 키에 쓴다.
  int get hour12 => hour % 12 == 0 ? 12 : hour % 12;

  bool get isPm => hour >= 12;

  /// 뒤집었을 때의 시각.
  String get flipped => flipAmPm(time);

  AmbiguousTime withTime(String t) => AmbiguousTime(
    kind: kind,
    id: id,
    time: t,
    label: label,
    repeat: repeat,
    date: date,
    endTime: endTime,
  );

  /// [time] 으로 옮긴 시작에 맞춘 끝 — 길이는 그대로. 자정을 넘기면 끝 없이.
  String? endFor(String time) {
    final e = endTime;
    final length = e == null ? null : minutesBetween(this.time, e);
    return length == null ? null : hhmmPlus(time, length);
  }
}

/// 출처 태그 — interaction_log 에서 정정 이력을 골라내는 키.
const String ampmCorrectionSource = 'ampm_correction';

/// 원탭 정정의 실행과 학습.
///
/// 정정은 (1) 저장된 레코드의 시각을 12시간 뒤집고, (2) 상호작용 로그에 남긴다.
/// 학습은 로그를 시(1~11)별로 세어 그 사용자의 다음 기본값을 정한다 — 이 사용자의
/// 8시는 대개 오전이면, 다음부터 규칙 기본값(오후)을 오전으로 덮는다. 모델을
/// 다시 학습하지 않고도 개인화가 되는 이유는 기본값이 코드에 있기 때문이다.
class AmpmCorrectionService {
  AmpmCorrectionService({
    required this.calendar,
    required this.interactions,
    AlarmScheduler? scheduleAlarm,
    OneShotAlarmScheduler? scheduleAlarmOnce,
  }) : _scheduleAlarm = scheduleAlarm ?? NotificationService.scheduleAlarm,
       _scheduleAlarmOnce =
           scheduleAlarmOnce ?? NotificationService.scheduleAlarmOnce;

  final CalendarRepository calendar;
  final InteractionRepository interactions;
  final AlarmScheduler _scheduleAlarm;
  final OneShotAlarmScheduler _scheduleAlarmOnce;

  /// 레코드의 오전/오후를 뒤집고 이력을 남긴다. 뒤집힌 레코드를 돌려준다.
  ///
  /// 알람을 다시 맞추지 못하면 이전 예약이 그대로 울리므로 [StateError] 를 던진다 —
  /// 화면은 '바꿨어요' 대신 오류를 알리고, 정정 이력도 남기지 않는다.
  Future<AmbiguousTime> flip(
    AmbiguousTime target, {
    required String inputText,
  }) async {
    UsabilityProbe.corrected(); // 사용성 측정: 오전/오후 정정
    // 전시 기록: 어느 시각을 어디로 뒤집었나(재학습 정답에 반영).
    ExhibitProbe.corrected('ampm', {
      'target': target.kind,
      'from': target.time,
      'to': target.flipped,
    });
    var next = target.withTime(target.flipped);
    if (target.kind == 'calendar') {
      await calendar.updateEvent(target.id, time: next.time);
      // 끝이 있던 일정은 끝도 같은 길이로 옮긴다(오후 3~4시 → 오전 3~4시). 그대로 두면
      // 오전 3시~오후 4시가 된다.
      if (target.endTime != null) {
        final end = target.endFor(next.time);
        await calendar.setEndTime(target.id, end);
        next = AmbiguousTime(
          kind: next.kind,
          id: next.id,
          time: next.time,
          label: next.label,
          repeat: next.repeat,
          date: next.date,
          endTime: end,
        );
      }
    } else {
      final at = alarmMoment(target.date, next.time);
      final bool scheduled;
      if (at != null && at.isAfter(DateTime.now())) {
        // 한 번짜리 알람은 같은 날의 뒤집힌 시각으로(같은 id 라 이전 예약을 덮는다).
        scheduled = await _scheduleAlarmOnce(
          id: target.id,
          label: target.label,
          when: at,
        );
      } else {
        // 같은 id 로 다시 예약하면 이전 예약을 덮어쓴다(요일 반복은 id*10+요일도 동일).
        // 그 날의 뒤집힌 시각이 이미 지났으면(오늘 20:00 → 08:00) 처음 맞출 때처럼
        // 다음 그 시각으로 둔다.
        scheduled = await _scheduleAlarm(
          id: target.id,
          label: target.label,
          time: next.time,
          repeat: target.repeat,
        );
        if (at != null) {
          next = AmbiguousTime(
            kind: next.kind,
            id: next.id,
            time: next.time,
            label: next.label,
            repeat: next.repeat,
          );
        }
      }
      if (!scheduled) throw StateError('알람을 다시 맞추지 못했다');
    }
    await interactions.logInteraction(
      inputText: inputText,
      functions: [
        {
          'name': 'ampm_correction',
          'arguments': {
            'kind': target.kind,
            'hour': target.hour12,
            'to': next.isPm ? 'pm' : 'am',
          },
        },
      ],
      source: ampmCorrectionSource,
    );
    return next;
  }

  /// 정정 이력 → 시(1~11)별 선호. 같은 시에 오전·오후가 섞이면 다수결, 동률은 없음.
  ///
  /// 반환 값은 [FunctionDispatcher.ampmPreference] 에 그대로 들어간다.
  Future<Map<int, String>> learnedPreference() async {
    final rows = await interactions.bySource(ampmCorrectionSource);
    return preferenceFrom(
      rows.map((r) => r['functions_json'] as String? ?? '[]'),
    );
  }

  /// 순수 집계 — 테스트가 DB 없이 검증한다.
  static Map<int, String> preferenceFrom(Iterable<String> functionsJsonRows) {
    final votes = <int, Map<String, int>>{};
    for (final raw in functionsJsonRows) {
      List<dynamic> calls;
      try {
        calls = jsonDecode(raw) as List<dynamic>;
      } catch (_) {
        continue;
      }
      for (final c in calls) {
        if (c is! Map || c['name'] != 'ampm_correction') continue;
        final args = c['arguments'] as Map? ?? const {};
        final hour = args['hour'];
        final to = args['to'];
        if (hour is! int || (to != 'am' && to != 'pm')) continue;
        final v = votes.putIfAbsent(hour, () => {'am': 0, 'pm': 0});
        v[to] = v[to]! + 1;
      }
    }
    final out = <int, String>{};
    votes.forEach((hour, v) {
      if (v['am']! > v['pm']!) out[hour] = 'am';
      if (v['pm']! > v['am']!) out[hour] = 'pm';
    });
    return out;
  }
}
