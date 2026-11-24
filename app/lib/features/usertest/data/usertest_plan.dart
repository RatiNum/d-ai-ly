import 'package:flutter/foundation.dart';

import '../../../core/utils/date_keys.dart';
import '../../alarms/data/alarm_store.dart';

/// 웹 사용자 테스트의 과제 — 상황만 주고 정답 문장은 주지 않는다(참가자의 말투가 데이터다).
///
/// 성공은 참가자의 말이 아니라 저장된 기록으로 판정한다([UtTask.check]). 그래서 문장·간편
/// 입력·폼 어느 길로 넣어도 같은 과제로 센다.

/// 과제 판정이 읽는 앱 상태 — 실제 구현은 기기 DB·알람 저장소, 테스트는 가짜.
abstract class UtWorld {
  Future<List<Map<String, Object?>>> calendarOn(String date);
  Future<List<Map<String, Object?>>> expensesOn(String date);
  Future<double> expenseSum(String fromDate, String toDate);
  Future<List<SavedAlarm>> alarms();
  Future<int> goalsCreatedSince(DateTime at);

  /// 고치기 과제를 앞 과제 없이 시작할 때 고칠 일정을 넣어 둔다.
  Future<void> addCalendar({
    required String title,
    required String date,
    required String time,
  });
}

/// 과제 문장에 넣을 날짜들 — 참가자가 테스트하는 날을 기준으로 정한다.
@immutable
class UtDates {
  UtDates(DateTime now)
    : today = DateTime(now.year, now.month, now.day),
      nextThursday = _nextWeek(now, DateTime.thursday);

  final DateTime today;

  /// 앱과 같은 한국식 주 계산(월요일 시작)의 '다음 주 목요일'.
  final DateTime nextThursday;

  DateTime get tomorrow => today.add(const Duration(days: 1));

  String get todayKey => ymd(today);
  String get nextThursdayKey => ymd(nextThursday);
  String get monthStartKey => ymd(DateTime(today.year, today.month));
  String get monthEndKey => ymd(DateTime(today.year, today.month + 1, 0));

  static DateTime _nextWeek(DateTime now, int weekday) {
    final today = DateTime(now.year, now.month, now.day);
    final monday = today.subtract(Duration(days: today.weekday - 1));
    return monday.add(Duration(days: 7 + weekday - 1));
  }
}

const _weekdays = ['월', '화', '수', '목', '금', '토', '일'];

/// '12월 3일 목요일'.
String utDayLabel(DateTime d) =>
    '${d.month}월 ${d.day}일 ${_weekdays[d.weekday - 1]}요일';

/// 판정 결과 — [ok] 와 함께 분석에 쓸 세부 값([detail])을 남긴다.
@immutable
class UtCheck {
  const UtCheck(this.ok, [this.detail = const {}]);
  final bool ok;
  final Map<String, Object?> detail;
}

typedef UtCheckFn =
    Future<UtCheck> Function(UtWorld w, UtDates d, DateTime startedAt, String? answer);

typedef UtPrepareFn = Future<Map<String, Object?>> Function(UtWorld w, UtDates d);

@immutable
class UtTask {
  const UtTask({
    required this.id,
    required this.title,
    required this.body,
    required this.check,
    this.prepare,
    this.answerLabel,
    this.sampleImage,
  });

  final String id;
  final String title;

  /// 참가자에게 보이는 상황 설명. 날짜는 테스트하는 날로 채운다.
  final String Function(UtDates d) body;
  final UtCheckFn check;

  /// 과제를 시작하기 전에 할 일(고칠 일정이 없으면 넣어 두기 등). 돌려준 값은 기록에 남는다.
  final UtPrepareFn? prepare;

  /// 답을 적는 과제(찾기)면 입력칸 이름.
  final String? answerLabel;

  /// 사진 과제의 예시 사진(페이지 기준 상대 주소) — 안내에 보여 주고 받을 수 있게 한다.
  final String? sampleImage;

  bool get needsAnswer => answerLabel != null;
}

bool _hasTitle(Map<String, Object?> r, String word) =>
    '${r['title'] ?? ''}'.replaceAll(' ', '').contains(word);

double? _parseAmount(String? s) {
  if (s == null) return null;
  final digits = s.replaceAll(RegExp(r'[^0-9]'), '');
  if (digits.isEmpty) return null;
  return double.tryParse(digits);
}

/// 과제 목록 — 바꾸면 id 도 새로 준다(분석이 id 로 묶는다).
final List<UtTask> utTasks = [
  UtTask(
    id: 'U1',
    title: '지출 기록',
    body: (d) => '방금 편의점에서 삼각김밥과 음료를 사고 3,800원을 냈어요. 이 지출을 기록해 보세요.',
    check: (w, d, _, _) async {
      final rows = await w.expensesOn(d.todayKey);
      final hit = rows.any((r) => (r['amount'] as num?) == 3800);
      return UtCheck(hit, {'expenses_today': rows.length});
    },
  ),
  UtTask(
    id: 'U2',
    title: '일정 넣기',
    body: (d) =>
        '다음 주 목요일(${utDayLabel(d.nextThursday)}) 오후 2시에 치과 예약이 있어요. 일정으로 넣어 보세요.',
    check: (w, d, _, _) async {
      final rows = await w.calendarOn(d.nextThursdayKey);
      final hit = rows.any((r) => r['time'] == '14:00');
      final titled = rows.any((r) => r['time'] == '14:00' && _hasTitle(r, '치과'));
      return UtCheck(hit, {'titled': titled, 'events_that_day': rows.length});
    },
  ),
  UtTask(
    id: 'U3',
    title: '두 가지 한 번에',
    body: (d) =>
        '오늘 저녁 7시에 강남역에서 친구를 만나기로 했고, 오는 길에 택시비 12,000원을 냈어요. 두 가지를 모두 기록해 보세요.',
    check: (w, d, _, _) async {
      final events = await w.calendarOn(d.todayKey);
      final expenses = await w.expensesOn(d.todayKey);
      final event = events.any((r) => r['time'] == '19:00');
      final taxi = expenses.any((r) => (r['amount'] as num?) == 12000);
      return UtCheck(event && taxi, {'event': event, 'expense': taxi});
    },
  ),
  UtTask(
    id: 'U4',
    title: '고치기',
    body: (d) =>
        '치과 예약이 같은 날 오후 4시로 바뀌었어요. 앞에서 넣은 치과 일정(${utDayLabel(d.nextThursday)})을 고쳐 보세요.',
    prepare: (w, d) async {
      final rows = await w.calendarOn(d.nextThursdayKey);
      if (rows.any((r) => _hasTitle(r, '치과'))) return const {'seeded': false};
      await w.addCalendar(
        title: '치과 예약',
        date: d.nextThursdayKey,
        time: '14:00',
      );
      return const {'seeded': true};
    },
    check: (w, d, _, _) async {
      final rows = (await w.calendarOn(
        d.nextThursdayKey,
      )).where((r) => _hasTitle(r, '치과')).toList();
      final moved = rows.any((r) => r['time'] == '16:00');
      final leftOld = rows.any((r) => r['time'] == '14:00');
      return UtCheck(moved && !leftOld, {
        'moved': moved,
        'old_left': leftOld,
        'dentist_events': rows.length,
      });
    },
  ),
  UtTask(
    id: 'U5',
    title: '알람',
    body: (d) => '내일 아침 7시에 일어나야 해요. 알람을 맞춰 보세요.',
    check: (w, d, _, _) async {
      final list = await w.alarms();
      final hit = list.any((a) => a.time == '07:00');
      return UtCheck(hit, {'alarms': list.length});
    },
  ),
  UtTask(
    id: 'U6',
    title: '목표 만들기',
    body: (d) =>
        "'한 달 동안 책 2권 읽기'처럼 이루고 싶은 목표를 하나 만들어 보세요. 목표는 자유롭게 정해도 돼요.",
    check: (w, d, startedAt, _) async {
      final n = await w.goalsCreatedSince(startedAt);
      return UtCheck(n > 0, {'goals_created': n});
    },
  ),
  UtTask(
    id: 'U7',
    title: '찾아보기',
    body: (d) => '이번 달에 쓴 돈이 모두 얼마인지 앱에서 찾아서 아래에 적어 주세요.',
    answerLabel: '이번 달 지출 합계(원)',
    check: (w, d, _, answer) async {
      final sum = await w.expenseSum(d.monthStartKey, d.monthEndKey);
      final given = _parseAmount(answer);
      final ok = given != null && (given - sum).abs() < 1;
      return UtCheck(ok, {'expected': sum, 'given': given});
    },
  ),
  UtTask(
    id: 'U8',
    title: '사진으로 일정 넣기',
    body: (d) =>
        '아래 행사 포스터 사진을 받은 뒤, 앱에서 사진으로 포스터의 일정을 넣어 보세요. 사진은 서버로 가지 않고 브라우저 안에서 읽어요.',
    sampleImage: 'usertest/poster.png',
    check: (w, d, _, _) async {
      // 포스터(docs/experiments/fixtures/poster_exhibit.png)의 일정 셋.
      const want = {
        '2026-12-02': '14:00',
        '2026-12-03': '10:00',
        '2026-12-05': '13:30',
      };
      var hit = 0;
      for (final MapEntry(key: date, value: time) in want.entries) {
        final rows = await w.calendarOn(date);
        if (rows.any((r) => r['time'] == time)) hit++;
      }
      return UtCheck(hit > 0, {'poster_events': hit});
    },
  ),
];

/// 자유 입력 단계에서 권하는 개수(더 적어도 넘어갈 수 있다).
const utFreeSuggested = 3;
