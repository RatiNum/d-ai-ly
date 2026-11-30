// 저장 직후 고치기 — 어떤 값에 칩을 내밀고, 누르면 그 행이 어떻게 바뀌는가.
//
// 짧게 친 문장은 날짜·분류를 앱이 골라 저장한다. 고를 여지가 있었던 값만 칩이 되고,
// 사용자가 말한 값(날짜 말·분류 이름)은 칩이 없다.
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/record_correction.dart';
import 'package:daily_app/shared/korean_josa.dart';
import 'package:flutter_test/flutter_test.dart';

final _today = DateTime(2026, 10, 14);
final _t = ymd(_today);
final _yesterday = '2026-10-13';
final _tomorrow = '2026-10-15';

AppliedRecord _expense({String? date, String? category = '카페'}) =>
    AppliedRecord(
      kind: 'expense',
      id: 7,
      title: '커피',
      date: date,
      amount: 4500,
      month: date?.substring(0, 7),
      category: category,
    );

AppliedRecord _event(String date, {String? repeat}) => AppliedRecord(
  kind: 'calendar',
  id: 3,
  title: '회의',
  date: date,
  time: '15:00',
  repeat: repeat,
);

QuickFix? _fix(AppliedRecord r, String text) =>
    QuickFix.from([r], text, today: _today);

class _Expenses extends ExpensesRepository {
  final updates = <Map<String, Object?>>[];

  @override
  Future<void> updateExpense(
    int id, {
    double? amount,
    String? category,
    bool clearCategory = false,
    String? merchant,
    bool clearMerchant = false,
    String? date,
  }) async => updates.add({
    'id': id,
    'category': category,
    'clearCategory': clearCategory,
    'date': date,
  });
}

class _Calendar extends CalendarRepository {
  final updates = <Map<String, Object?>>[];

  @override
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async => updates.add({
    'id': id,
    'date': date,
    'time': time,
    if (clearTime) 'clearTime': true,
  });

  final ends = <(int, String?)>[];

  @override
  Future<void> setEndTime(int id, String? endTime) async =>
      ends.add((id, endTime));
}

void main() {
  group('지출', () {
    test('날짜 말·분류 이름 없는 짧은 지출 → 날짜(어제로)·분류 칩', () {
      final f = _fix(_expense(), '커피 4500')!;
      expect(f.moveDay, isTrue);
      expect(f.recategorize, isTrue);
      expect(f.otherDay(_today), _yesterday);
    });

    test('날짜 말이 있으면 날짜 칩이 없다', () {
      final f = _fix(_expense(date: _yesterday), '어제 커피 4500')!;
      expect(f.moveDay, isFalse);
      expect(f.recategorize, isTrue);
    });

    test('분류 이름을 말했으면 분류 칩이 없다', () {
      expect(_fix(_expense(), '카페 4500')!.recategorize, isFalse);
      expect(_fix(_expense(category: '교통'), '교통비 3000')!.recategorize, isFalse);
      expect(_fix(_expense(date: _t), '어제 교통비 3000'), isNull);
    });

    test('어제로 저장된 것은 오늘로 되돌린다', () {
      final f = _fix(_expense(date: _yesterday), '커피 4500')!;
      expect(f.moveDay, isTrue);
      expect(f.otherDay(_today), _t);
    });
  });

  group('일정', () {
    test('날짜 말 없는 일정 → 오늘↔내일', () {
      final f = _fix(_event(_t), '3시 회의')!;
      expect(f.moveDay, isTrue);
      expect(f.recategorize, isFalse);
      expect(f.otherDay(_today), _tomorrow);
      expect(_fix(_event(_tomorrow), '3시 회의')!.otherDay(_today), _t);
    });

    test('날짜를 말했거나(한 글자 요일 포함) 반복이면 칩이 없다', () {
      expect(_fix(_event(_tomorrow), '내일 3시 회의'), isNull);
      expect(_fix(_event(_tomorrow), '목 3시 회의'), isNull);
      expect(_fix(_event(_t, repeat: 'weekly'), '3시 회의'), isNull);
      expect(_fix(_event('2026-10-20'), '3시 회의'), isNull);
    });
  });

  test('여럿을 저장했거나 고칠 수 없는 종류면 칩이 없다', () {
    expect(
      QuickFix.from([_expense(), _event(_t)], '커피 4500, 3시 회의', today: _today),
      isNull,
    );
    expect(
      _fix(
        const AppliedRecord(kind: 'income', id: 1, amount: 3000000),
        '월급 300만원',
      ),
      isNull,
    );
    expect(
      _fix(const AppliedRecord(kind: 'task', id: 1, title: '헬스'), '헬스 완료'),
      isNull,
    );
  });

  group('고치기는 그 행을 바꾼다', () {
    test('지출 날짜와 달', () async {
      final expenses = _Expenses();
      final next = await RecordCorrectionService(
        calendar: _Calendar(),
        expenses: expenses,
      ).moveTo(_expense(), '2026-09-30');
      expect(expenses.updates.single, {
        'id': 7,
        'category': null,
        'clearCategory': false,
        'date': '2026-09-30',
      });
      expect(next.date, '2026-09-30');
      expect(next.month, '2026-09');
      expect(next.category, '카페');
    });

    test('일정 날짜(알림은 리포지토리가 다시 맞춘다)', () async {
      final calendar = _Calendar();
      final next = await RecordCorrectionService(
        calendar: calendar,
        expenses: _Expenses(),
      ).moveTo(_event(_t), _tomorrow);
      expect(calendar.updates.single, {'id': 3, 'date': _tomorrow, 'time': null});
      expect(next.date, _tomorrow);
      expect(next.time, '15:00');
    });

    test('분류 — 기타는 비운다', () async {
      final expenses = _Expenses();
      final service = RecordCorrectionService(
        calendar: _Calendar(),
        expenses: expenses,
      );
      expect((await service.recategorize(_expense(), '식비')).category, '식비');
      expect((await service.recategorize(_expense(), null)).category, isNull);
      expect(expenses.updates.last['clearCategory'], isTrue);
    });
  });

  test('분류 이름 뒤의 로/으로', () {
    expect(josaRo('카페'), '로');
    expect(josaRo('식비'), '로');
    expect(josaRo('교통'), '으로');
    expect(josaRo('문화'), '로');
    expect(josaRo('의료'), '로');
    expect(josaRo('쇼핑'), '으로');
    expect(josaRo('술'), '로', reason: 'ㄹ 받침');
    expect(josaRo('GS25'), '로');
    expect(josaRo('편의점3'), '으로');
  });

  group('시각 정하기 칩', () {
    AppliedRecord allDay() => const AppliedRecord(
      kind: 'calendar',
      id: 5,
      title: '회식',
      date: '2026-10-16',
    );

    test('검증이 지운 시각이 있는 종일 일정에만 제안한다', () {
      final fix = QuickFix.from(
        [allDay()],
        '금욜 저녁 회식',
        today: _today,
        removedTime: '19:00',
      )!;
      expect(fix.suggestTime, '19:00');
      // 시각이 있는 일정·지운 시각이 없는 경우는 제안하지 않는다.
      expect(
        QuickFix.from(
          [_event(_t)],
          '3시 회의',
          today: _today,
          removedTime: '19:00',
        )?.suggestTime,
        isNull,
      );
      expect(QuickFix.from([allDay()], '금욜 회식', today: _today), isNull);
    });

    test('누르면 그 시각으로 저장하고 칩이 사라진다', () async {
      final cal = _Calendar();
      final service = RecordCorrectionService(
        calendar: cal,
        expenses: _Expenses(),
      );
      final fix = QuickFix.from(
        [allDay()],
        '금욜 저녁 회식',
        today: _today,
        removedTime: '19:00',
      )!;
      final next = await service.setTime(fix.record, '19:00');
      expect(next.time, '19:00');
      expect(cal.updates.single['time'], '19:00');
      expect(fix.withRecord(next).isEmpty, isTrue);
      expect(clockLabel('19:00', korean: true), '오후 7:00');
      expect(clockLabel('09:30', korean: false), '9:30 AM');
    });
  });

  group('종일로 칩', () {
    AppliedRecord evening({String? end}) => AppliedRecord(
      kind: 'calendar',
      id: 9,
      title: '보고서 제출',
      date: _t,
      time: '18:00',
      endTime: end,
      usualMinutes: end == null ? null : 60,
    );

    test('때 말로 앱이 넣은 시각인 일정에만 띄운다', () {
      final fix = QuickFix.from(
        [evening()],
        '오늘 저녁까지 보고서 제출',
        today: _today,
        partOfDayTime: '18:00',
      )!;
      expect(fix.allDay, isTrue);
      expect(fix.suggestTime, isNull);
      // 사용자가 말한 시각(저장 시각이 기본 시각과 다르다)이나 기본 시각이 없으면 띄우지 않는다.
      expect(
        QuickFix.from(
          [_event(_t)],
          '오늘 3시 회의',
          today: _today,
          partOfDayTime: '18:00',
        )?.allDay,
        anyOf(isNull, isFalse),
      );
      expect(
        QuickFix.from([evening()], '오늘 저녁 6시 보고서 제출', today: _today)?.allDay,
        anyOf(isNull, isFalse),
      );
    });

    test('누르면 시각과 끝 시각을 비우고 칩이 사라진다', () async {
      final cal = _Calendar();
      final service = RecordCorrectionService(
        calendar: cal,
        expenses: _Expenses(),
      );
      final fix = QuickFix.from(
        [evening(end: '19:00')],
        '오늘 저녁까지 보고서 제출',
        today: _today,
        partOfDayTime: '18:00',
      )!;
      final next = await service.clearTime(fix.record);
      expect((next.time, next.endTime, next.usualMinutes), (null, null, null));
      expect(cal.updates.single['clearTime'], isTrue);
      expect(cal.ends.single, (9, null));
      expect(fix.withRecord(next).allDay, isFalse);
    });
  });
}
