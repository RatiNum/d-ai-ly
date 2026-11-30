import 'package:flutter/foundation.dart';

import '../../../core/services/expense_category.dart';
import '../../../core/services/korean_datetime.dart';
import '../../../core/utils/date_keys.dart';
import '../../calendar/data/calendar_repository.dart';
import '../../expenses/data/expenses_repository.dart';
import '../../exhibit/data/exhibit_probe.dart';
import '../../usability/data/usability_probe.dart';
import 'applied_record.dart';
import 'short_forms.dart';

/// 저장 직후 한 번에 고칠 수 있는 것 — 입력바 위 작은 칩(오전/오후 정정과 같은 3층 대응).
///
/// 짧게 친 문장은 날짜·분류를 앱이 골라 저장한다. '커피 4500'은 오늘·카페, '3시 회의'는
/// 오늘이다. 대부분 맞지만 틀렸을 때 고치는 비용이 화면을 여는 일이면 짧게 친 의미가
/// 없다. 그래서 고를 여지가 있었던 값만 칩으로 내민다:
///   · 지출 날짜 오늘 ↔ 어제, 지출 분류(분류 메뉴)
///   · 날짜 말 없는 일정 오늘 ↔ 내일
///   · 평소 길이로 채운 일정의 끝 시각 빼기
///   · 문장에 없어서 검증이 지운 시각 다시 정하기('저녁 회식' → 종일로 저장, 칩 '오후 7:00로 정하기').
///     값은 지어내 저장하지 않되, 사용자가 원하면 한 번에 정하게 한다.
/// 문장에 날짜 말이나 분류 이름이 있었으면 그 값은 사용자가 말한 것이라 칩이 없다.
/// 한 번에 하나만 저장한 경우에만 띄운다(여럿이면 어느 것을 고치는지 칩이 말하지 못한다).
@immutable
class QuickFix {
  const QuickFix({
    required this.record,
    required this.moveDay,
    required this.recategorize,
    this.clearEnd = false,
    this.suggestTime,
    this.allDay = false,
  });

  final AppliedRecord record;

  /// 날짜 칩(지출 오늘↔어제, 일정 오늘↔내일)을 띄우는가.
  final bool moveDay;

  /// 분류 칩(지출만)을 띄우는가.
  final bool recategorize;

  /// '끝 시각 빼기' 칩(평소 길이로 끝을 채운 일정만)을 띄우는가.
  final bool clearEnd;

  /// '시각 정하기' 칩이 제안할 시각('HH:MM') — 모델이 넣었다가 문장에 없어 검증이 지운 값.
  /// 종일로 저장된 일정에만 띄운다.
  final String? suggestTime;

  /// '종일로' 칩을 띄우는가 — 시각 없이 때 말만 있어 앱이 기본 시각('저녁' → 18:00)을
  /// 넣은 일정만. 누르면 시각(과 끝 시각)을 비운다.
  final bool allDay;

  /// 띄울 칩이 하나도 없는가.
  bool get isEmpty =>
      !moveDay && !recategorize && !clearEnd && suggestTime == null && !allDay;

  static QuickFix? from(
    List<AppliedRecord> applied,
    String text, {
    required DateTime today,
    String? removedTime,
    String? partOfDayTime,
  }) {
    if (applied.length != 1) return null;
    final r = applied.single;
    if (r.id == null) return null;
    final saidDay = countKoreanDateExprs(expandWeekdayShorthand(text)) > 0;
    final t = ymd(today);
    final bool moveDay;
    final bool recategorize;
    var clearEnd = false;
    var allDay = false;
    String? suggestTime;
    switch (r.kind) {
      case 'expense':
        final day = r.date ?? t;
        moveDay = !saidDay && (day == t || day == ymd(_shift(today, -1)));
        recategorize = !mentionsExpenseCategory(text, r.category);
      case 'calendar':
        if (r.repeat != null) return null; // 반복 일정은 회차가 펼쳐져 있다
        moveDay = !saidDay && (r.date == t || r.date == ymd(_shift(today, 1)));
        recategorize = false;
        clearEnd = r.usualMinutes != null && r.endTime != null;
        if (r.time == null &&
            removedTime != null &&
            RegExp(r'^\d{2}:\d{2}$').hasMatch(removedTime)) {
          suggestTime = removedTime;
        }
        allDay = partOfDayTime != null && r.time == partOfDayTime;
      default:
        return null;
    }
    final fix = QuickFix(
      record: r,
      moveDay: moveDay,
      recategorize: recategorize,
      clearEnd: clearEnd,
      suggestTime: suggestTime,
      allDay: allDay,
    );
    return fix.isEmpty ? null : fix;
  }

  /// 날짜 칩이 옮길 날 — 지출은 오늘↔어제, 일정은 오늘↔내일.
  String otherDay(DateTime today) {
    final t = ymd(today);
    final current = record.date ?? t;
    if (current != t) return t;
    return ymd(_shift(today, record.kind == 'expense' ? -1 : 1));
  }

  QuickFix withRecord(AppliedRecord r) => QuickFix(
    record: r,
    moveDay: moveDay,
    recategorize: recategorize,
    clearEnd: clearEnd && r.endTime != null,
    suggestTime: r.time == null ? suggestTime : null,
    allDay: allDay && r.time != null,
  );

  static DateTime _shift(DateTime d, int days) =>
      DateTime(d.year, d.month, d.day + days);
}

/// 문장에 분류 이름이 있는가('교통비 3000', '카페에서 5000') — 있으면 사용자가 말한 분류다.
bool mentionsExpenseCategory(String text, String? saved) =>
    {...knownExpenseCategories, ?saved}.any(text.contains);

/// 방금 저장한 지출·일정을 그 자리에서 고친다(새 행을 만들지 않는다).
class RecordCorrectionService {
  RecordCorrectionService({required this.calendar, required this.expenses});

  final CalendarRepository calendar;
  final ExpensesRepository expenses;

  /// 날짜를 옮긴다. 일정은 리포지토리가 알림도 새 날짜로 다시 맞춘다.
  Future<AppliedRecord> moveTo(AppliedRecord r, String day) async {
    UsabilityProbe.corrected(); // 사용성 측정: 저장 직후 고치기(아래 둘도 같다)
    ExhibitProbe.corrected('move', {
      'target': r.kind,
      'from': r.date,
      'to': day,
    });
    final id = r.id!;
    if (r.kind == 'expense') {
      await expenses.updateExpense(id, date: day);
      return r.copyWith(date: day, month: day.substring(0, 7));
    }
    await calendar.updateEvent(id, date: day);
    return r.copyWith(date: day);
  }

  /// 종일로 저장한 일정에 시각을 정한다('시각 정하기' 칩). 알림은 리포지토리가 새 시각으로 맞춘다.
  Future<AppliedRecord> setTime(AppliedRecord r, String time) async {
    UsabilityProbe.corrected();
    ExhibitProbe.corrected('set_time', {'target': r.kind, 'to': time});
    await calendar.updateEvent(r.id!, time: time);
    return r.copyWith(time: time);
  }

  /// 앱이 넣은 기본 시각을 비워 종일 일정으로 둔다('종일로' 칩). 끝 시각도 함께 비운다.
  Future<AppliedRecord> clearTime(AppliedRecord r) async {
    UsabilityProbe.corrected();
    ExhibitProbe.corrected('all_day', {'target': r.kind, 'from': r.time});
    await calendar.updateEvent(r.id!, clearTime: true);
    if (r.endTime != null) await calendar.setEndTime(r.id!, null);
    return r.copyWith(clearTime: true, clearEnd: true);
  }

  /// 평소 길이로 채운 끝 시각을 뺀다(시작 시각만 남는다).
  Future<AppliedRecord> clearEnd(AppliedRecord r) async {
    UsabilityProbe.corrected();
    ExhibitProbe.corrected('clear_end', const {});
    await calendar.setEndTime(r.id!, null);
    return r.copyWith(clearEnd: true);
  }

  /// 지출 분류를 바꾼다. null 이면 미분류(기타).
  Future<AppliedRecord> recategorize(AppliedRecord r, String? category) async {
    UsabilityProbe.corrected();
    ExhibitProbe.corrected('category', {'from': r.category, 'to': category});
    await expenses.updateExpense(
      r.id!,
      category: category,
      clearCategory: category == null,
    );
    return r.copyWith(category: category, clearCategory: category == null);
  }
}

/// 'HH:MM' → '오후 7:00' / '7:00 PM' — 칩·알림 문구용.
String clockLabel(String hhmm, {required bool korean}) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm);
  if (m == null) return hhmm;
  final h = int.parse(m.group(1)!);
  final h12 = h % 12 == 0 ? 12 : h % 12;
  if (korean) return '${h < 12 ? '오전' : '오후'} $h12:${m.group(2)}';
  return '$h12:${m.group(2)} ${h < 12 ? 'AM' : 'PM'}';
}
