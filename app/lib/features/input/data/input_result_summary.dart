import '../../../core/services/notification_service.dart'
    show AlarmRepeatKind, parseAlarmRepeat;
import '../../../core/utils/date_keys.dart' show daysUntil;
import '../../../l10n/app_localizations.dart';
import '../../insights/patterns/event_duration.dart' show formatEventLength;
import 'applied_record.dart';

/// 저장한 것을 한 줄로 알린다 — "내일 오후 3:00 치과 일정을 넣었어요".
///
/// 예전 문구는 "처리했어요!"(서버는 "처리를 완료했습니다.")뿐이라 알람 시각처럼
/// 무엇이 저장됐는지 화면을 열어 봐야 알았다(10-06 리허설 관찰). 문구는 모델이 아니라
/// 실제로 저장된 값에서 만든다 — 모델의 말과 저장된 값이 다를 수 있기 때문이다.
/// 저장된 것이 없으면 null(호출부가 예전 문구를 쓴다).
String? summarizeApplied(
  List<AppliedRecord> records,
  AppLocalizations l, {
  required bool korean,
  DateTime? now,
}) {
  // 목표도 넣는다 — 확정 시트가 보여 줬어도, 결과 줄의 '되돌리기'가 무엇을 지우는지 알게.
  final shown = records;
  if (shown.isEmpty) return null;
  // '방금 거 취소'로 되돌린 것뿐이면 한 문장으로 — 무엇을 되돌렸는지는 앞 결과 줄에 있었다.
  if (shown.every((r) => r.kind == 'undo')) return l.resUndone;
  final f = _Fmt(l, korean: korean, now: now ?? DateTime.now());
  if (shown.length == 1) return _tidy(f.sentence(shown.first));
  final items = shown.take(3).map((r) => _tidy(f.short(r))).toList();
  var list = items.join(', ');
  if (shown.length > 3) list = '$list ${l.resMore(shown.length - 3)}';
  return _tidy(l.resMany(shown.length, list));
}

/// 알람 하나가 언제 울리는지('매일 오전 7:00', '10월 19일(월) 오후 8:00') — 맞춘 알람
/// 목록이 결과 문장과 같은 표기를 쓰게 한다.
String describeAlarmWhen(
  AppliedRecord alarm,
  AppLocalizations l, {
  required bool korean,
  DateTime? now,
}) => _tidy(
  _Fmt(l, korean: korean, now: now ?? DateTime.now())._alarmWhen(alarm),
);

/// 결과 문장과 같은 날짜 표기('내일', '11월 13일(금)') — 근거 보기가 같은 말을 쓴다.
/// [absolute] 면 오늘·내일 대신 늘 달력 날짜로('내일' → 11월 10일(화)).
String formatResultDay(
  String? ymd,
  AppLocalizations l, {
  required bool korean,
  DateTime? now,
  bool absolute = false,
}) => _Fmt(
  l,
  korean: korean,
  now: now ?? DateTime.now(),
)._day(ymd, absolute: absolute);

/// 결과 문장과 같은 시각 표기('오후 3:00' / '3:00 PM').
String formatResultTime(
  String? hhmm,
  AppLocalizations l, {
  required bool korean,
}) => _Fmt(l, korean: korean, now: DateTime.now())._time(hhmm);

/// 고치거나 지울 후보 한 줄('내일 오후 3:00 치과', '어제 김밥 9,000원', '오전 7:00 기상') —
/// 대상이 여럿일 때 고르는 시트가 결과 줄과 같은 표기로 보여 준다.
String describeRecordChoice(
  AppliedRecord r,
  AppLocalizations l, {
  required bool korean,
  DateTime? now,
}) {
  final f = _Fmt(l, korean: korean, now: now ?? DateTime.now());
  if (r.kind == 'alarm') {
    final when = f._alarmWhen(r);
    return _tidy(r.title == null ? when : '$when ${r.title}');
  }
  return _tidy(f.short(r));
}

/// 되돌린 뒤의 알림 — 저축 목표에 나눠 넣은 돈도 뺐으면 그 금액을 함께 알린다.
String undoneMessage(AppLocalizations l, List<AppliedRecord> records) {
  final saving = records.fold<double>(0, (s, r) => s + (r.saving?.total ?? 0));
  return saving > 0
      ? l.resUndoneWithSaving(l.amountWon(saving.round()))
      : l.resUndone;
}

/// 빈 자리(날짜 없음 등)가 남긴 겹친 공백을 하나로.
String _tidy(String s) => s.replaceAll(RegExp(r'\s{2,}'), ' ').trim();

class _Fmt {
  _Fmt(this.l, {required this.korean, required DateTime now})
    : today = DateTime(now.year, now.month, now.day);

  final AppLocalizations l;
  final bool korean;
  final DateTime today;

  static const _koWeek = ['월', '화', '수', '목', '금', '토', '일'];
  static const _enWeek = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  static const _enMonth = [
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String sentence(AppliedRecord r) {
    switch (r.kind) {
      case 'calendar':
        // 끝 시각을 평소 길이로 채웠으면 그렇게 넣었다고 밝힌다(문장에 없던 끝이다).
        final usual = r.usualMinutes;
        if (usual != null) {
          return l.resCalendarUsualLength(
            _eventWhen(r),
            r.title ?? '',
            formatEventLength(l, usual),
          );
        }
        return l.resCalendar(_eventWhen(r), r.title ?? '');
      case 'expense':
        // 오늘 쓴 돈은 날짜를 말하지 않는다(대부분이 오늘이다).
        // 사용처·분류가 없으면 '지출 4,000원 지출'이 되지 않게 이름 자리를 비운다.
        return l.resExpense(
          _isToday(r.date) ? '' : _day(r.date),
          r.title ?? '',
          l.amountWon(r.amount ?? 0),
        );
      case 'income':
        return l.resIncome(_incomeLabel(r, ''), l.amountWon(r.amount ?? 0));
      case 'alarm':
        final when = _alarmWhen(r);
        return r.title == null
            ? l.resAlarm(when)
            : l.resAlarmLabeled(when, r.title!);
      case 'mood':
        return l.resMood;
      case 'task':
        return l.resTask(r.title ?? '');
      case 'goal':
        return l.goalQuickCreated(r.title ?? '');
      case 'edit':
      case 'delete':
        return _changeSentence(r);
      case 'undo':
        return l.resUndone;
      default:
        return l.doneMsg;
    }
  }

  /// 여러 건일 때 목록에 들어갈 짧은 꼴.
  String short(AppliedRecord r) {
    switch (r.kind) {
      case 'calendar':
        final usual = r.usualMinutes;
        final event = '${_eventWhen(r)} ${r.title ?? ''}';
        return usual == null
            ? event
            : '$event (${l.resUsualLengthShort(formatEventLength(l, usual))})';
      case 'expense':
        // 오늘이 아닌 지출은 목록에서도 날짜를 붙인다('어제 지출 50,000원').
        final when = _isToday(r.date) ? '' : '${_day(r.date)} ';
        return '$when${r.title ?? l.expenseLabel} ${l.amountWon(r.amount ?? 0)}';
      case 'income':
        return '${_incomeLabel(r, l.incomeLabel)} ${l.amountWon(r.amount ?? 0)}';
      case 'alarm':
        return l.resAlarmShort(_alarmWhen(r));
      case 'mood':
        return l.resMoodShort;
      case 'task':
        return l.resTaskShort(r.title ?? '');
      case 'goal':
        return l.resGoalShort(r.title ?? '');
      case 'edit':
        return l.resEditedShort(_changeLabel(r));
      case 'delete':
        return l.resDeletedShort(_changeLabel(r));
      case 'undo':
        return l.resUndoneShort(_changeLabel(r));
      default:
        return '';
    }
  }

  /// 문장으로 고치거나 지운 기록 — 고친 것은 새 값을, 지운 것은 지운 값을 말한다.
  String _changeSentence(AppliedRecord r) {
    final edit = r.kind == 'edit';
    final amount = l.amountWon(r.amount ?? 0);
    final day = _isToday(r.date) ? '' : _day(r.date);
    switch (r.change?.kind) {
      case 'expense':
        final label = r.title ?? l.expenseLabel;
        return edit
            ? l.resEditedExpense(label, day, amount)
            : l.resDeletedExpense(day, label, amount);
      case 'income':
        final label = r.title ?? l.incomeLabel;
        return edit
            ? l.resEditedIncome(label, amount)
            : l.resDeletedIncome(label, amount);
      case 'alarm':
        final when = _alarmWhen(r);
        if (edit) {
          return r.title == null
              ? l.resEditedAlarm(when)
              : l.resEditedAlarmLabeled(r.title!, when);
        }
        return r.title == null
            ? l.resDeletedAlarm(when)
            : l.resDeletedAlarmLabeled(when, r.title!);
      default:
        return edit
            ? l.resEditedEvent(r.title ?? '', _eventWhen(r))
            : l.resDeletedEvent(_eventWhen(r), r.title ?? '');
    }
  }

  /// 목록 속 고친·지운 기록의 이름.
  String _changeLabel(AppliedRecord r) => switch (r.change?.kind) {
    'expense' => '${r.title ?? l.expenseLabel} ${l.amountWon(r.amount ?? 0)}',
    'income' => '${r.title ?? l.incomeLabel} ${l.amountWon(r.amount ?? 0)}',
    'alarm' => r.title ?? l.resAlarmShort(_alarmWhen(r)),
    _ => r.title ?? '',
  };

  /// 매달 들어오는 수입은 날을 함께 말한다(한 번 받은 돈과 구분되게).
  String _incomeLabel(AppliedRecord r, String fallback) {
    final label = r.title ?? fallback;
    final day = r.recurDay;
    if (day == null) return label;
    return korean ? '매달 $day일 $label' : '$label (monthly, day $day)';
  }

  String _eventWhen(AppliedRecord r) {
    final time = _time(r.time);
    final date = DateTime.tryParse(r.date ?? '');
    switch (r.repeat) {
      case 'daily':
        return '${korean ? '매일' : 'every day'} $time';
      case 'weekly':
        if (date == null) return time;
        final w = date.weekday - 1;
        return korean
            ? '매주 ${_koWeek[w]}요일 $time'
            : 'every ${_enWeek[w]} $time';
      case 'monthly':
        if (date == null) return time;
        return korean
            ? '매달 ${date.day}일 $time'
            : 'monthly on day ${date.day} $time';
      default:
        return '${_day(r.date)} $time';
    }
  }

  String _alarmWhen(AppliedRecord r) {
    final time = _time(r.time);
    final rule = parseAlarmRepeat(r.repeat, now: today);
    if (rule.kind == AlarmRepeatKind.daily) {
      return '${korean ? '매일' : 'every day'} $time';
    }
    if (rule.kind == AlarmRepeatKind.monthly) {
      return '${korean ? '매달' : 'monthly'} $time';
    }
    if (rule.kind == AlarmRepeatKind.weekly) {
      final days = rule.weekdays;
      if (days.length == 5 && days.every((d) => d <= 5)) {
        return '${korean ? '평일' : 'weekdays'} $time';
      }
      final names = days.map((d) => (korean ? _koWeek : _enWeek)[d - 1]);
      // 한 요일이면 일정 반복과 같은 꼴('매주 토요일').
      if (korean && days.length == 1) return '매주 ${names.first}요일 $time';
      return korean
          ? '매주 ${names.join('·')} $time'
          : 'every ${names.join('/')} $time';
    }
    if (r.date != null) return '${_day(r.date)} $time';
    return time;
  }

  bool _isToday(String? ymd) {
    if (ymd == null) return true;
    final d = DateTime.tryParse(ymd);
    return d == null || _daysFromToday(d) == 0;
  }

  /// 서머타임이 있는 시간대에서도 하루가 23시간으로 잘리지 않게 UTC 자정끼리 센다.
  int _daysFromToday(DateTime d) => daysUntil(d, from: today);

  /// 오늘·내일·모레·어제는 말로, 나머지는 '10월 14일(화)'.
  String _day(String? ymd, {bool absolute = false}) {
    final d = DateTime.tryParse(ymd ?? '');
    if (d == null) return '';
    switch (absolute ? null : _daysFromToday(d)) {
      case 0:
        return korean ? '오늘' : 'today';
      case 1:
        return korean ? '내일' : 'tomorrow';
      case 2:
        return korean ? '모레' : 'the day after tomorrow';
      case -1:
        return korean ? '어제' : 'yesterday';
    }
    final w = d.weekday - 1;
    final sameYear = d.year == today.year;
    if (korean) {
      final md = '${d.month}월 ${d.day}일(${_koWeek[w]})';
      return sameYear ? md : '${d.year}년 $md';
    }
    final md = '${_enMonth[d.month - 1]} ${d.day} (${_enWeek[w]})';
    return sameYear ? md : '$md, ${d.year}';
  }

  /// 'HH:MM' → '오후 3:00' / '3:00 PM'(Flutter 한국어 시각 형식 'a h:mm' 과 같은 순서).
  String _time(String? hhmm) {
    final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmm ?? '');
    if (m == null) return '';
    final h = int.parse(m.group(1)!);
    final mm = m.group(2)!;
    final h12 = h % 12 == 0 ? 12 : h % 12;
    if (korean) return '${h < 12 ? '오전' : '오후'} $h12:$mm';
    return '$h12:$mm ${h < 12 ? 'AM' : 'PM'}';
  }
}
