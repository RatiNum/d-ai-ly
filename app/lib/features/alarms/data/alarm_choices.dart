import 'package:flutter/foundation.dart' show listEquals, setEquals;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/services/notification_service.dart'
    show AlarmRepeatKind, parseAlarmRepeat;
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../input/data/applied_record.dart';
import '../../input/data/input_result_summary.dart' show describeAlarmWhen;
import 'alarm_store.dart';

/// 알람 간편 입력 1단계의 기본 이름 타일 — 최근에 맞춘 알람 뒤에 이 순서로 보인다. 이름은
/// l10n 이 맡고, 누르면 그 이름이 알람 이름이 된다('기타'는 이름 없는 알람).
enum AlarmTemplate {
  wake(Icons.wb_sunny_rounded),
  medicine(Icons.medication_rounded),
  leave(Icons.directions_walk_rounded),
  water(Icons.local_drink_rounded),
  workout(Icons.fitness_center_rounded),
  study(Icons.menu_book_rounded),
  meeting(Icons.groups_rounded),
  other(Icons.more_horiz_rounded);

  const AlarmTemplate(this.icon);

  final IconData icon;

  String label(AppLocalizations l) => switch (this) {
    AlarmTemplate.wake => l.alarmTemplateWake,
    AlarmTemplate.medicine => l.alarmTemplateMedicine,
    AlarmTemplate.leave => l.alarmTemplateLeave,
    AlarmTemplate.water => l.alarmTemplateWater,
    AlarmTemplate.workout => l.alarmTemplateWorkout,
    AlarmTemplate.study => l.alarmTemplateStudy,
    AlarmTemplate.meeting => l.alarmTemplateMeeting,
    AlarmTemplate.other => l.alarmTemplateOther,
  };

  /// 알람에 붙는 이름 — '기타'는 기본 이름이다(알림에 '기타'가 뜨지 않게).
  String alarmLabel(AppLocalizations l) =>
      this == AlarmTemplate.other ? l.inputAlarmDefaultLabel : label(l);

  /// 이 이름의 템플릿 — 최근 타일·2단계 머리가 같은 아이콘을 쓰게. 없으면 null.
  static AlarmTemplate? forLabel(AppLocalizations l, String label) {
    final t = label.trim();
    for (final e in values) {
      if (e != AlarmTemplate.other && e.label(l) == t) return e;
    }
    return null;
  }
}

/// 반복 칩 — 한 번 · 매일 · 평일 · 주말 · 요일 고르기 · 매월.
enum AlarmRepeatChoice { once, daily, weekdays, weekend, days, monthly }

/// 고른 반복 → set_alarm 의 repeat 문자열([parseAlarmRepeat] 가 읽는다). 한 번이면 null,
/// 요일 고르기는 고른 요일로 만든다([weekdayRepeat]).
String? alarmRepeatFor(AlarmRepeatChoice choice, Set<int> days) =>
    switch (choice) {
      AlarmRepeatChoice.once => null,
      AlarmRepeatChoice.daily => 'daily',
      AlarmRepeatChoice.weekdays => 'weekdays',
      AlarmRepeatChoice.weekend => 'weekend',
      AlarmRepeatChoice.days => weekdayRepeat(days),
      AlarmRepeatChoice.monthly => 'monthly',
    };

const _dayChars = ['월', '화', '수', '목', '금', '토', '일'];

/// 고른 요일(월=1..일=7) → '월수금'. 일곱 요일은 'daily', 월~금은 'weekdays', 토·일은
/// 'weekend'. 하나도 고르지 않았으면 빈 문자열이다(맞출 수 없다 — 부르는 쪽이 막는다).
String weekdayRepeat(Set<int> days) {
  final sorted = days.where((d) => d >= 1 && d <= 7).toList()..sort();
  if (sorted.length == 7) return 'daily';
  if (listEquals(sorted, const [1, 2, 3, 4, 5])) return 'weekdays';
  if (listEquals(sorted, const [6, 7])) return 'weekend';
  return sorted.map((d) => _dayChars[d - 1]).join();
}

/// repeat 문자열 → 반복 칩과 그 요일(고치기·최근 타일이 2단계를 채운다). 'weekly' 만
/// 있으면 [createdAt] 의 요일.
(AlarmRepeatChoice, Set<int>) alarmRepeatChoiceOf(
  String? repeat, {
  DateTime? createdAt,
}) {
  final rule = parseAlarmRepeat(repeat, now: createdAt);
  switch (rule.kind) {
    case AlarmRepeatKind.once:
      return (AlarmRepeatChoice.once, <int>{});
    case AlarmRepeatKind.daily:
      return (AlarmRepeatChoice.daily, {1, 2, 3, 4, 5, 6, 7});
    case AlarmRepeatKind.monthly:
      return (AlarmRepeatChoice.monthly, <int>{});
    case AlarmRepeatKind.weekly:
      final days = rule.weekdays.toSet();
      if (setEquals(days, const {1, 2, 3, 4, 5})) {
        return (AlarmRepeatChoice.weekdays, days);
      }
      if (setEquals(days, const {6, 7})) {
        return (AlarmRepeatChoice.weekend, days);
      }
      return (AlarmRepeatChoice.days, days);
  }
}

/// 한 번 울리는 알람의 날 — 고른 날이 오늘 뒤면 그 날, 아니면 오늘(그 시각이 이미 지났으면
/// 내일). 날을 고르지 않아도 언제 울릴지는 늘 정해져 있고, 요약 줄이 그 날을 말한다.
DateTime onceAlarmDay(DateTime now, int hour, int minute, {DateTime? picked}) {
  final today = DateTime(now.year, now.month, now.day);
  if (picked != null) {
    final day = DateTime(picked.year, picked.month, picked.day);
    if (day.isAfter(today)) return day;
  }
  final at = DateTime(today.year, today.month, today.day, hour, minute);
  return at.isAfter(now)
      ? today
      : DateTime(today.year, today.month, today.day + 1);
}

/// '10분 뒤' — 지금 시계의 분에 [minutes] 를 더한 시각(초는 버린다: 보이는 시각 + n분).
DateTime alarmAfter(DateTime now, int minutes) =>
    DateTime(now.year, now.month, now.day, now.hour, now.minute + minutes);

/// 'HH:MM' → '오전 7:30'(결과 문장과 같은 표기).
String alarmTimeText(String time, AppLocalizations l, {required bool korean}) =>
    describeAlarmWhen(
      AppliedRecord(kind: 'alarm', time: time),
      l,
      korean: korean,
    );

/// 반복을 짧게 — '매일', '평일', '주말', '매월', '월·수·금'. 한 번이면 null. 최근 타일의
/// 둘째 줄이다(좁은 칸·큰 글자에서도 시각이 잘리지 않게 시각과 나눠 적는다).
String? alarmRepeatShort(
  SavedAlarm a,
  AppLocalizations l, {
  required String locale,
}) {
  final rule = a.rule;
  switch (rule.kind) {
    case AlarmRepeatKind.once:
      return null;
    case AlarmRepeatKind.daily:
      return l.repeatDaily;
    case AlarmRepeatKind.monthly:
      return l.repeatMonthly;
    case AlarmRepeatKind.weekly:
      final days = rule.weekdays.toSet();
      if (setEquals(days, const {1, 2, 3, 4, 5})) return l.quickAlarmWeekdays;
      if (setEquals(days, const {6, 7})) return l.quickAlarmWeekend;
      // 2024-01-01 이 월요일이다.
      return [
        for (final d in rule.weekdays)
          DateFormat.E(locale).format(DateTime(2024, 1, d)),
      ].join('·');
  }
}

/// 알람이 언제 울리는지 — '내일 오전 7:30', '평일 오전 6:30', '매달 24일 오전 7:30'.
///
/// 결과 문장·맞춘 알람 목록과 같은 표기([describeAlarmWhen])에, 날짜 없이 맞춘 한 번짜리는
/// 울릴 날을, 매달은 울릴 날을 더한다.
String alarmWhenText(
  SavedAlarm a,
  AppLocalizations l, {
  required bool korean,
  DateTime? now,
}) {
  final rule = a.rule;
  if (rule.kind == AlarmRepeatKind.monthly) {
    final first = _firstRing(a);
    if (first != null) {
      return l.alarmMonthlyOn(
        first.day,
        alarmTimeText(a.time, l, korean: korean),
      );
    }
  }
  final at = rule.kind == AlarmRepeatKind.once ? a.onceAt : null;
  return describeAlarmWhen(
    AppliedRecord(
      kind: 'alarm',
      id: a.id,
      date: at == null ? null : ymd(at),
      time: a.time,
      repeat: a.repeat,
    ),
    l,
    korean: korean,
    now: now,
  );
}

/// 맞춘 뒤 처음 울리는 시각(맞춘 날의 그 시각이 지났으면 다음 날) — 매달 울릴 날.
DateTime? _firstRing(SavedAlarm a) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(a.time);
  if (m == null) return null;
  final c = a.createdAt;
  final h = int.parse(m.group(1)!), min = int.parse(m.group(2)!);
  final same = DateTime(c.year, c.month, c.day, h, min);
  return same.isAfter(c) ? same : DateTime(c.year, c.month, c.day + 1, h, min);
}
