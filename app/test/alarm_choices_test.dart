// 알람 간편 입력의 칩 규칙 — 요일 고르기 → repeat 문자열, 반복 칩 채우기, 한 번짜리가 울릴 날
// (오늘, 지났으면 내일), '10분 뒤', 언제 울리는지 문구(울릴 날·매달의 날을 더한다).
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/features/alarms/data/alarm_choices.dart';
import 'package:daily_app/features/alarms/data/alarm_store.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ko');
    await initializeDateFormatting('en');
  });

  final ko = lookupAppLocalizations(const Locale('ko'));
  final en = lookupAppLocalizations(const Locale('en'));

  group('요일 고르기 → repeat 문자열', () {
    test("고른 요일은 '월수금'처럼, 그 문자열을 알림 예약이 같은 요일로 읽는다", () {
      expect(weekdayRepeat({5, 1, 3}), '월수금');
      expect(parseAlarmRepeat('월수금').weekdays, [1, 3, 5]);
      expect(weekdayRepeat({7}), '일');
      expect(parseAlarmRepeat('일').weekdays, [7]);
      expect(weekdayRepeat({2, 4, 6}), '화목토');
      expect(parseAlarmRepeat('화목토').weekdays, [2, 4, 6]);
    });

    test('일곱 요일은 매일, 월~금은 평일, 토·일은 주말, 하나도 없으면 빈 문자열', () {
      expect(weekdayRepeat({1, 2, 3, 4, 5, 6, 7}), 'daily');
      expect(weekdayRepeat({1, 2, 3, 4, 5}), 'weekdays');
      expect(weekdayRepeat({6, 7}), 'weekend');
      expect(weekdayRepeat({}), '');
    });

    test('반복 칩마다 repeat 문자열', () {
      expect(alarmRepeatFor(AlarmRepeatChoice.once, {}), isNull);
      expect(alarmRepeatFor(AlarmRepeatChoice.daily, {}), 'daily');
      expect(alarmRepeatFor(AlarmRepeatChoice.weekdays, {}), 'weekdays');
      expect(alarmRepeatFor(AlarmRepeatChoice.weekend, {}), 'weekend');
      expect(alarmRepeatFor(AlarmRepeatChoice.monthly, {}), 'monthly');
      expect(alarmRepeatFor(AlarmRepeatChoice.days, {1, 3}), '월수');
    });
  });

  test('repeat 문자열 → 반복 칩(고치기·최근 타일이 채운다)', () {
    expect(alarmRepeatChoiceOf(null).$1, AlarmRepeatChoice.once);
    expect(alarmRepeatChoiceOf('daily').$1, AlarmRepeatChoice.daily);
    expect(alarmRepeatChoiceOf('monthly').$1, AlarmRepeatChoice.monthly);
    expect(alarmRepeatChoiceOf('weekdays').$1, AlarmRepeatChoice.weekdays);
    expect(alarmRepeatChoiceOf('월~금').$1, AlarmRepeatChoice.weekdays);
    expect(alarmRepeatChoiceOf('weekend').$1, AlarmRepeatChoice.weekend);
    final (choice, days) = alarmRepeatChoiceOf('mon,wed,fri');
    expect(choice, AlarmRepeatChoice.days);
    expect(days, {1, 3, 5});
    // 요일 없는 'weekly' 는 맞춘 날의 요일(2026-10-21 은 수요일).
    final (weekly, day) = alarmRepeatChoiceOf(
      'weekly',
      createdAt: DateTime(2026, 10, 21),
    );
    expect(weekly, AlarmRepeatChoice.days);
    expect(day, {3});
  });

  group('한 번짜리가 울릴 날', () {
    final now = DateTime(2026, 10, 23, 9);

    test('고르지 않으면 오늘, 그 시각이 이미 지났으면 내일', () {
      expect(onceAlarmDay(now, 19, 30), DateTime(2026, 10, 23));
      expect(onceAlarmDay(now, 7, 30), DateTime(2026, 10, 24));
      expect(
        onceAlarmDay(now, 9, 0),
        DateTime(2026, 10, 24),
        reason: '지금 그 시각',
      );
    });

    test('고른 날이 오늘 뒤면 그 날, 오늘을 골랐으면 오늘 규칙', () {
      expect(
        onceAlarmDay(now, 7, 30, picked: DateTime(2026, 10, 30)),
        DateTime(2026, 10, 30),
      );
      expect(
        onceAlarmDay(now, 7, 30, picked: DateTime(2026, 10, 23)),
        DateTime(2026, 10, 24),
      );
      expect(
        onceAlarmDay(now, 7, 30, picked: DateTime(2026, 10, 1)),
        DateTime(2026, 10, 24),
        reason: '지난 날은 고를 수 없다',
      );
    });

    test("'10분 뒤'는 보이는 시각에 더한다(초는 버린다), 자정을 넘기면 다음 날", () {
      expect(
        alarmAfter(DateTime(2026, 10, 23, 9, 47, 30), 10),
        DateTime(2026, 10, 23, 9, 57),
      );
      expect(
        alarmAfter(DateTime(2026, 10, 23, 23, 55), 60),
        DateTime(2026, 10, 24, 0, 55),
      );
    });
  });

  group('언제 울리는지', () {
    final now = DateTime(2026, 10, 23, 9);
    SavedAlarm alarm(
      String time, {
      String? repeat,
      String? date,
      DateTime? createdAt,
    }) => SavedAlarm(
      id: 1,
      label: '기상',
      time: time,
      repeat: repeat,
      date: date,
      createdAt: createdAt ?? now,
    );

    test('한 번짜리는 울릴 날을 말한다 — 날짜 없이 맞춘 것도', () {
      expect(
        alarmWhenText(
          alarm('07:30', date: '2026-10-24'),
          ko,
          korean: true,
          now: now,
        ),
        '내일 오전 7:30',
      );
      expect(
        alarmWhenText(alarm('07:00'), ko, korean: true, now: now),
        '내일 오전 7:00',
        reason: '9시에 날짜 없이 맞춘 7시는 내일',
      );
      expect(
        alarmWhenText(alarm('21:00'), ko, korean: true, now: now),
        '오늘 오후 9:00',
      );
      expect(
        alarmWhenText(
          alarm('20:00', date: '2026-10-30'),
          ko,
          korean: true,
          now: now,
        ),
        '10월 30일(금) 오후 8:00',
      );
    });

    test('반복은 주기와 시각, 매달은 울릴 날까지', () {
      expect(
        alarmWhenText(
          alarm('06:30', repeat: 'weekdays'),
          ko,
          korean: true,
          now: now,
        ),
        '평일 오전 6:30',
      );
      expect(
        alarmWhenText(
          alarm('19:00', repeat: '월수금'),
          ko,
          korean: true,
          now: now,
        ),
        '매주 월·수·금 오후 7:00',
      );
      // 10월 23일 9시에 맞춘 매달 7시 30분은 24일부터(오늘 시각이 지났다), 10시는 23일.
      expect(
        alarmWhenText(
          alarm('07:30', repeat: 'monthly'),
          ko,
          korean: true,
          now: now,
        ),
        '매달 24일 오전 7:30',
      );
      expect(
        alarmWhenText(
          alarm('10:00', repeat: 'monthly'),
          ko,
          korean: true,
          now: now,
        ),
        '매달 23일 오전 10:00',
      );
      expect(
        alarmWhenText(
          alarm('10:00', repeat: 'monthly'),
          en,
          korean: false,
          now: now,
        ),
        'monthly on day 23 10:00 AM',
      );
    });

    test('최근 타일의 반복 줄은 짧게, 한 번짜리는 없다', () {
      String? short(String? repeat, {String locale = 'ko'}) => alarmRepeatShort(
        alarm('07:30', repeat: repeat),
        locale == 'ko' ? ko : en,
        locale: locale,
      );
      expect(short(null), isNull);
      expect(short('daily'), '매일');
      expect(short('monthly'), '매월');
      expect(short('weekdays'), '평일');
      expect(short('토,일'), '주말');
      expect(short('월수금'), '월·수·금');
      expect(short('월수금', locale: 'en'), 'Mon·Wed·Fri');
      expect(alarmTimeText('21:05', ko, korean: true), '오후 9:05');
    });
  });

  test("기본 이름 — '기타'는 이름 없는 알람, 이름으로 템플릿을 찾는다", () {
    expect(AlarmTemplate.values.map((t) => t.label(ko)), [
      '기상',
      '약 먹기',
      '출발',
      '물 마시기',
      '운동',
      '공부',
      '회의',
      '기타',
    ]);
    expect(AlarmTemplate.values.map((t) => t.label(en)), [
      'Wake up',
      'Medicine',
      'Leave',
      'Drink water',
      'Workout',
      'Study',
      'Meeting',
      'Other',
    ]);
    expect(AlarmTemplate.other.alarmLabel(ko), '알람');
    expect(AlarmTemplate.water.alarmLabel(ko), '물 마시기');
    expect(AlarmTemplate.forLabel(ko, ' 약 먹기 '), AlarmTemplate.medicine);
    expect(AlarmTemplate.forLabel(ko, '기타'), isNull);
    expect(AlarmTemplate.forLabel(ko, '면접 전날'), isNull);
  });
}
