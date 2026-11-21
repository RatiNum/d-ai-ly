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
/// 문장에 날짜 말이나 분류 이름이 있었으면 그 값은 사용자가 말한 것이라 칩이 없다.
/// 한 번에 하나만 저장한 경우에만 띄운다(여럿이면 어느 것을 고치는지 칩이 말하지 못한다).
@immutable
class QuickFix {
  const QuickFix({
    required this.record,
    required this.moveDay,
    required this.recategorize,
    this.clearEnd = false,
  });

  final AppliedRecord record;

  /// 날짜 칩(지출 오늘↔어제, 일정 오늘↔내일)을 띄우는가.
  final bool moveDay;

  /// 분류 칩(지출만)을 띄우는가.
  final bool recategorize;

  /// '끝 시각 빼기' 칩(평소 길이로 끝을 채운 일정만)을 띄우는가.
  final bool clearEnd;

  /// 띄울 칩이 하나도 없는가.
  bool get isEmpty => !moveDay && !recategorize && !clearEnd;

  static QuickFix? from(
    List<AppliedRecord> applied,
    String text, {
    required DateTime today,
  }) {
    if (applied.length != 1) return null;
    final r = applied.single;
    if (r.id == null) return null;
    final saidDay = countKoreanDateExprs(expandWeekdayShorthand(text)) > 0;
    final t = ymd(today);
    final bool moveDay;
    final bool recategorize;
    var clearEnd = false;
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
      default:
        return null;
    }
    final fix = QuickFix(
      record: r,
      moveDay: moveDay,
      recategorize: recategorize,
      clearEnd: clearEnd,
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
