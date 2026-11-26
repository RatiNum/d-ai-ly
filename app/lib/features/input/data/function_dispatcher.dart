import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/korean_datetime.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/utils/category.dart';
import '../../../core/utils/date_keys.dart';
import '../../../providers/alarm_provider.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/coach_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/mood_provider.dart';
import '../../alarms/data/alarm_scheduler.dart';
import '../../goals/data/template_service.dart';
import '../../insights/patterns/event_duration.dart' show hhmmPlus;
import '../../recurrence/recurrence_service.dart';
import 'ampm_correction.dart';
import 'applied_record.dart';
import 'record_edits.dart';
import '../../goals/data/coach_models.dart';

// 알람 예약 함수 타입·날짜 시각 해석은 알람 간편 입력과 함께 쓰는 곳에 있다.
export '../../alarms/data/alarm_scheduler.dart'
    show AlarmScheduler, OneShotAlarmScheduler, alarmMoment;
export 'record_edits.dart'
    show
        EditNotice,
        EditNoticeKind,
        TargetChooser,
        TargetQuestion,
        editNoticeText;

/// 목표 제목 → 오프라인 템플릿 매칭(기본값 TemplateService).
typedef TemplateMatcher = Future<GoalTemplate?> Function(String title);

/// LLM 이 고른 함수 호출을 로컬 SQLite·알림·COACH 흐름에 분배한다.
///
/// 온라인 `/parse`, 오프라인 온디바이스 체인, OCR 이 모두 같은 모양의
/// `{name, arguments}` 를 만들어 내므로 실행 규칙은 한 곳에 있어야 한다. 위젯 안에
/// 두면 경로마다 복제되고, 무엇보다 **위젯을 띄우지 않고는 검증할 수 없다** —
/// 'LLM 이 0원을 넘기면 저장하지 않는다' 같은 불변식이 테스트되지 않은 채로 남는다.
///
/// UI 가 필요한 두 조각(알람 기본 라벨 문구·목표 분해 확정 시트)은 주입받는다.
class FunctionDispatcher {
  FunctionDispatcher(
    this._ref, {
    required this.alarmDefaultLabel,
    this.confirmTasks,
    this.askPlanConditions,
    this.expenseSource = 'manual',
    this.allowedFunctions,
    this.dateFromToday = false,
    this.ampmPreference = const {},
    this.skipExistingSeries = false,
    this.usualEventMinutes,
    AlarmScheduler? scheduleAlarm,
    OneShotAlarmScheduler? scheduleAlarmOnce,
    TemplateMatcher? matchTemplate,
    Future<void> Function()? expandRecurrence,
    this.chooseTarget,
    this.editClock,
  }) : _scheduleAlarm = scheduleAlarm ?? NotificationService.scheduleAlarm,
       _scheduleAlarmOnce =
           scheduleAlarmOnce ?? NotificationService.scheduleAlarmOnce,
       _matchTemplate = matchTemplate ?? TemplateService.instance.match,
       _expandRecurrence =
           expandRecurrence ?? (() => RecurrenceService().run());

  /// 사용자가 원탭 정정으로 가르친 오전/오후 선호(시 1~11 → 'am'|'pm').
  ///
  /// 온라인·온디바이스 어느 경로든 `ampm_inferred=1` 이 붙은 시각에만 적용한다 —
  /// 사용자가 명시한 시각은 절대 건드리지 않는다. 적용 지점이 디스패처인 이유:
  /// 두 경로가 여기서 합류하므로 한 곳에서 개인화된다.
  final Map<int, String> ampmPreference;

  /// 이번 applyAll 에서 오전/오후를 규칙(또는 선호)이 고른 레코드 — 결과 카드의
  /// 원탭 정정 대상. 명시 시각은 들어오지 않는다.
  final List<AmbiguousTime> ambiguousTimes = [];

  /// 이번 applyAll 에서 실제로 저장한 것 — 입력바의 결과 문구와 '되돌리기' 재료.
  final List<AppliedRecord> applied = [];

  /// 마지막 applyAll 이 받은 호출과, [applied] 각 항목이 그중 몇 번째에서 나왔는지(같은
  /// 길이) — 근거 보기가 저장한 값을 모델의 호출·보정 기록과 짝짓는다.
  List<Map<String, dynamic>> batchCalls = const [];
  final List<int> appliedFrom = [];

  /// 이번 applyAll 에서 맞추지 못한 알람 수(알림을 못 쓰는 기기·알림 꺼짐) — 입력바가
  /// '처리했어요' 대신 맞출 수 없다고 알린다.
  int unscheduledAlarms = 0;

  final WidgetRef _ref;

  /// set_alarm 이 label 을 빠뜨렸을 때 쓸 l10n 문구(호출부가 캡처해 넘긴다).
  final String alarmDefaultLabel;

  /// 지출 저장 시 남길 출처('manual' | 'ocr'). OCR 경로가 이 디스패처를 함께
  /// 쓰기 위한 유일한 차이가 출처 표기다 — 실행 규칙이 위젯에 복제되면
  /// 금액 문자열 파싱·무효화 범위가 경로마다 갈라진다(실제로 갈라졌었다).
  final String expenseSource;

  /// null 이면 전부 허용. OCR 경로처럼 서버가 함수 집합을 제한하는 곳은 클라이언트도
  /// 같은 제한을 건다 — 검증 없이 통과시키면 영수증 스캔이 create_goal 로
  /// /coach/decompose 를 부르거나 set_alarm 으로 알림을 예약하는 부작용이 난다.
  final Set<String>? allowedFunctions;

  /// true 면 add_expense 의 date 인자를 무시하고 오늘로 기록한다. 영수증에 찍힌
  /// 지난달 날짜로 저장되면 지금 보고 있는 달에는 아무것도 안 나타나는데
  /// "기록했어요"가 뜬다 — 영수증 날짜 귀속은 UI 가 그 달을 보여 줄 때 함께 결정할 문제다.
  final bool dateFromToday;

  /// create_goal 분해안 확정 시트. null 이면 시트 없이 상태만 채운다(테스트·백그라운드).
  final Future<void> Function()? confirmTasks;

  /// 목표를 나누기 전에 계획 조건(기간·하루 시간·요일 등)을 묻는다 — 문장에서 읽은 마감을
  /// 미리 채워 건넨다. null 을 돌려주면(시트를 닫으면) 목표를 만들지 않는다. 주입하지
  /// 않으면 묻지 않고 바로 나눈다(테스트·배치 경로).
  final Future<PlanConditions?> Function(String title, String? deadline)?
  askPlanConditions;

  /// true 면 같은 반복 일정(제목·요일·시작 시각·반복)이 이미 있을 때 넣지 않는다.
  /// 시간표 사진을 다시 찍으면 수업마다 매주 템플릿이 하나 더 생겨 회차가 두 줄씩
  /// 펼쳐졌다. 건너뛴 수는 [skippedExisting].
  final bool skipExistingSeries;

  /// 이번 applyAll 에서 [skipExistingSeries] 로 건너뛴 일정 수.
  int skippedExisting = 0;

  /// 일정 제목의 평소 길이(분) — 시작 시각만 있는 한 번짜리 일정의 끝 시각을 채운다.
  /// null 이거나 모르는 제목이면 채우지 않는다(입력바만 넘긴다).
  final int? Function(String title)? usualEventMinutes;

  /// 고치기·지우기 대상이 여럿일 때 고르게 하는 시트. null 이면 고르지 않고 알린다.
  final TargetChooser? chooseTarget;

  /// 고치기·지우기의 '오늘·지금'(기본값 DateTime.now) — 테스트에서 교체 가능.
  final DateTime Function()? editClock;

  /// 이번 applyAll 에서 고치기·지우기가 아무것도 바꾸지 않은 까닭(못 찾음·고르지 않음 등).
  final List<EditNotice> editNotices = [];

  late final RecordEdits _edits = RecordEdits(
    _ref,
    applied: applied,
    notices: editNotices,
    alarmDefaultLabel: alarmDefaultLabel,
    onAlarmFailed: () => unscheduledAlarms++,
    chooseTarget: chooseTarget,
    clock: editClock,
  );

  final AlarmScheduler _scheduleAlarm;
  final OneShotAlarmScheduler _scheduleAlarmOnce;
  final TemplateMatcher _matchTemplate;

  /// 반복 일정 펼치기(기본값 RecurrenceService.run) — 테스트에서 교체 가능.
  final Future<void> Function() _expandRecurrence;
  bool _batching = false;
  bool _expandPending = false;

  /// 호출 목록을 순서대로 반영한다(모델이 문장 순서대로 호출을 낸다).
  ///
  /// 반복 일정 펼치기는 모든 반복 템플릿을 훑는 일이라 묶음 끝에 한 번만 한다 —
  /// 호출마다 돌리면 시간표 15과목 저장에 15번 돌았다.
  Future<void> applyAll(Iterable<Map<String, dynamic>> calls) async {
    _batching = true;
    final list = calls.toList();
    batchCalls = list;
    try {
      for (var i = 0; i < list.length; i++) {
        final before = applied.length;
        await apply(
          list[i]['name'] as String,
          Map<String, dynamic>.from(list[i]['arguments'] as Map),
        );
        // 근거 보기 — 저장한 것마다 어느 호출에서 나왔는지 짝지어 둔다.
        for (var k = before; k < applied.length; k++) {
          appliedFrom.add(i);
        }
      }
    } finally {
      _batching = false;
      if (_expandPending) {
        _expandPending = false;
        await _expandRecurrence();
        invalidateCalendarRelated(_ref);
      }
    }
  }

  Future<void> apply(String name, Map<String, dynamic> args) async {
    if (allowedFunctions != null && !allowedFunctions!.contains(name)) return;
    switch (name) {
      case 'add_calendar':
        final calTime = _personalizedTime(args);
        final calTitle = (args['title'] as String?) ?? '';
        // 시간표 사진은 매주 반복으로 들어온다. 모르는 값은 반복 없음.
        final calRepeat = _calendarRepeats.contains(args['repeat'])
            ? args['repeat'] as String
            : 'none';
        final calDate = (args['date'] as String?) ?? todayYmd();
        // 시작 시각을 말했는데 끝을 말하지 않은 한 번짜리 일정은 평소 길이만큼 끝을 채운다.
        // 채우는 것은 끝뿐이다 — 시작 시각·날짜는 문장이 준 것만 쓴다.
        var calEnd = _validHhmm(args['end_time']);
        int? usualMinutes;
        if (calEnd == null && calTime != null && calRepeat == 'none') {
          final minutes = usualEventMinutes?.call(calTitle);
          final end = minutes == null ? null : hhmmPlus(calTime, minutes);
          if (end != null) {
            calEnd = end;
            usualMinutes = minutes;
          }
        }
        if (calRepeat != 'none' &&
            skipExistingSeries &&
            await _seriesExists(calTitle, calDate, calTime, calRepeat)) {
          skippedExisting++;
          break;
        }
        final calId = await _ref
            .read(calendarRepositoryProvider)
            .insertEvent(
              title: calTitle,
              date: calDate,
              time: calTime,
              alarmYn: asInt(args['alarm_yn']),
              memo: args['memo'] as String?,
              endTime: calEnd,
              repeat: calRepeat,
            );
        // 반복 일정('매주 월요일 9시 팀 회의')은 저장한 자리에서 다음 회차까지 펼친다 —
        // 앱 시작 때만 펼치면 다음 주가 비어 보인다(시간표 사진과 같은 이유).
        if (calRepeat != 'none') {
          if (_batching) {
            _expandPending = true;
          } else {
            await _expandRecurrence();
          }
        }
        applied.add(
          AppliedRecord(
            kind: 'calendar',
            id: calId,
            title: calTitle,
            date: calDate,
            time: calTime,
            endTime: calEnd,
            usualMinutes: usualMinutes,
            repeat: calRepeat == 'none' ? null : calRepeat,
            // 반복 일정은 저장 직후 회차가 펼쳐져 한 행만 지워서는 되돌릴 수 없다.
            undoable: calRepeat == 'none',
          ),
        );
        if (calTime != null && _isInferred(args)) {
          ambiguousTimes.add(
            AmbiguousTime(
              kind: 'calendar',
              id: calId,
              time: calTime,
              label: calTitle,
              endTime: calEnd,
            ),
          );
        }
        invalidateCalendarRelated(_ref); // 캘린더 탭 + 홈 '오늘 일정' 카운트
        break;

      case 'add_expense':
        final expenseAmount = asDouble(args['amount']);
        // LLM 출력은 무검증 신뢰 금지 — amount 를 빠뜨리면 asDouble(null)==0 이라
        // 0원 행이 저장돼 파이차트·예산이 오염된다(수동 폼·OCR 과 동일 불변식).
        if (expenseAmount <= 0) break;
        final expenseDate = dateFromToday ? null : args['date'] as String?;
        final expenseId = await _ref
            .read(expensesRepositoryProvider)
            .insertExpense(
              amount: expenseAmount,
              category: args['category'] as String?,
              merchant: args['merchant'] as String?,
              date: expenseDate,
              source: expenseSource,
            );
        applied.add(
          AppliedRecord(
            kind: 'expense',
            id: expenseId,
            title: _nonEmpty(args['merchant']) ?? _nonEmpty(args['category']),
            date: expenseDate,
            amount: expenseAmount.round(),
            month: monthOf(expenseDate),
            category: normalizeCategory(args['category'] as String?),
          ),
        );
        // 저장한 레코드의 월을 무효화한다 — 지금 기준으로 잡으면 월초에 '어제 5만원
        // 썼어' 를 넣었을 때 지난달 provider 가 갱신되지 않는다.
        invalidateMoneyRelated(
          _ref,
          month: monthOf(expenseDate),
          income: false,
        );
        break;

      case 'add_income':
        final incomeAmount = asDouble(args['amount']);
        // 지출과 동일 — LLM 이 amount 를 빠뜨린 0원 수입 행을 만들지 않는다.
        if (incomeAmount <= 0) break;
        // 날짜가 오면(대화에서 받은 돈) 그 날로, 없으면 리포지토리가 오늘로 기록한다.
        final incomeDate = dateFromToday ? null : args['date'] as String?;
        final incomeId = await _ref
            .read(expensesRepositoryProvider)
            .insertIncome(
              amount: incomeAmount,
              category: args['category'] as String?,
              date: incomeDate,
              isRecurring: asInt(args['is_recurring']),
              recurDay: args['recur_day'] == null
                  ? null
                  : asInt(args['recur_day']),
            );
        invalidateMoneyRelated(
          _ref,
          month: monthOf(incomeDate),
          expense: false,
        );
        // 저축 목표 자동 반영(단일/우선순위 설정 시). 목표 완료로 XP 도 변할 수 있음.
        final receipt = await _ref
            .read(savingServiceProvider)
            .allocateIncomeTracked(incomeAmount, incomeId: incomeId);
        if (receipt != null) invalidateTaskRelated(_ref);
        applied.add(
          AppliedRecord(
            kind: 'income',
            id: incomeId,
            // 저장한 이름으로 알린다(급여 → 월급). 미분류는 들은 말 그대로.
            title:
                normalizeIncomeCategory(args['category'] as String?) ??
                _nonEmpty(args['category']),
            amount: incomeAmount.round(),
            recurDay:
                asInt(args['is_recurring']) == 1 && args['recur_day'] != null
                ? asInt(args['recur_day'])
                : null,
            // 저축 목표에 배분된 돈은 되돌리기가 영수증대로 뺀다.
            saving: receipt,
          ),
        );
        break;

      case 'create_goal':
        final title = (args['title'] as String?) ?? '';
        final deadline = args['deadline'] as String?;
        final targetValue = args['target_value'] == null
            ? null
            : asDouble(args['target_value']);
        final ctrl = _ref.read(goalPlanControllerProvider.notifier);
        // 자격증 등 템플릿이 매칭되면 백엔드 없이 즉시 분해(오프라인 가능).
        final template = await _matchTemplate(title);
        final type = coerceGoalType(
          args['type'] as String?,
          title: title,
          hasTemplate: template != null,
        );
        // 조건을 먼저 받고 그에 맞춰 나눈다(11-26).
        final ask = askPlanConditions;
        PlanConditions? conditions;
        if (ask != null) {
          conditions = await ask(title, deadline);
          if (conditions == null) break;
        }
        await ctrl.plan(
          title: title,
          type: type,
          template: template,
          deadline: conditions != null ? conditions.deadline : deadline,
          targetValue: targetValue,
          preferences: conditions?.preferences,
        );
        final confirmedBefore = ctrl.confirmedCount;
        await confirmTasks?.call();
        // 시트를 닫아 만들지 않은 목표는 기록하지 않는다(같이 저장한 지출의 되돌리기를
        // 막지 않게). 만든 목표는 '되돌리기'가 태스크와 함께 지운다.
        if (ctrl.confirmedCount > confirmedBefore) {
          applied.add(
            AppliedRecord(
              kind: 'goal',
              id: ctrl.lastConfirmedGoalId,
              title: title,
            ),
          );
        }
        // 확정은 goals 와 tasks 를 함께 만든다 — activeGoals 만 무효화하면
        // 밀림 배너(overdue)·XP·홈 위젯이 스테일해진다.
        invalidateTaskRelated(_ref);
        break;

      case 'complete_task':
        final task = await _ref
            .read(tasksRepositoryProvider)
            .completeTaskByHint((args['task_hint'] as String?) ?? '');
        if (task != null) {
          invalidateTaskRelated(_ref, goalId: task['goal_id'] as int?);
          applied.add(
            AppliedRecord(
              kind: 'task',
              id: task['id'] as int?,
              title: task['title'] as String?,
              goalId: task['goal_id'] as int?,
            ),
          );
        }
        break;

      case 'record_mood':
        // 하루 한 줄 일기의 기분(1~5). 범위 밖이면 저장하지 않는다(무검증 신뢰 금지).
        final level = asInt(args['level']);
        if (level < 1 || level > 5) break;
        final note = (args['note'] as String?)?.trim();
        final moodId = await _ref
            .read(moodRepositoryProvider)
            .insertMood(
              level,
              note: (note == null || note.isEmpty) ? null : note,
            );
        _ref.invalidate(latestMoodProvider);
        _ref.invalidate(recentMoodsProvider);
        applied.add(AppliedRecord(kind: 'mood', id: moodId));
        break;

      case 'set_alarm':
        final alarmRepeat = args['repeat'] as String?;
        // 예약(날짜 있는 한 번 · 반복 · 지난 날짜)과 맞춘 알람 목록 기록은 알람 간편
        // 입력과 같은 길이다. 예약하지 못한 알람(알림을 못 쓰는 플랫폼·권한 거부)은
        // '맞췄어요'라고 말하지 않는다.
        final alarm = await setAlarm(
          store: _ref.read(alarmStoreProvider),
          label: (args['label'] as String?) ?? alarmDefaultLabel,
          time: _personalizedTime(args) ?? '08:00',
          repeat: alarmRepeat,
          date: args['date'],
          schedule: _scheduleAlarm,
          scheduleOnce: _scheduleAlarmOnce,
        );
        if (alarm == null) {
          unscheduledAlarms++;
          break;
        }
        applied.add(
          AppliedRecord(
            kind: 'alarm',
            id: alarm.id,
            title: alarmTitle(args['label'], alarmDefaultLabel),
            date: alarm.date,
            time: alarm.time,
            repeat: alarm.repeat,
          ),
        );
        if (_isInferred(args)) {
          ambiguousTimes.add(
            AmbiguousTime(
              kind: 'alarm',
              id: alarm.id,
              time: alarm.time,
              label: alarm.label,
              repeat: alarmRepeat,
              date: alarm.date,
            ),
          );
        }
        break;

      case 'edit_record':
      case 'delete_record':
        // 이미 저장한 기록 고치기·지우기 — 대상 찾기·새 값 계산은 앱이 한다(record_edits).
        await _edits.apply(name, args);
        break;

      // check_progress·reschedule_goal·request_clarification 은
      // 상단 메시지/목표 탭에서 처리한다(여기서는 무시).
    }
  }

  static const _calendarRepeats = {'none', 'daily', 'weekly', 'monthly'};

  /// 'HH:MM' 만 받는다 — 모델·해석기가 이상한 값을 주면 끝 시각 없이 저장.
  static String? _validHhmm(Object? v) =>
      v is String && RegExp(r'^([01]\d|2[0-3]):[0-5]\d$').hasMatch(v)
      ? v
      : null;

  /// 결과 문구용 알람 이름. 빈 값·기본 라벨·'알람/알림' 자체는 이름이 아니고(문구가
  /// "'알람' 알람"이 된다), '기상 알람'은 '기상'만 남긴다.
  static String? alarmTitle(Object? label, String defaultLabel) {
    var t = _nonEmpty(label);
    if (t == null) return null;
    t = t.replaceFirst(RegExp(r'\s*(알람|알림)$'), '').trim();
    final lower = t.toLowerCase();
    if (t.isEmpty ||
        lower == defaultLabel.toLowerCase() ||
        lower == 'alarm' ||
        lower == 'reminder') {
      return null;
    }
    return t;
  }

  static String? _nonEmpty(Object? v) =>
      v is String && v.trim().isNotEmpty ? v.trim() : null;

  static bool _isInferred(Map<String, dynamic> args) =>
      asInt(args['ampm_inferred']) == 1;

  /// 돈 목표의 단서 — 이것이 없는 제목은 저축 목표가 아니다.
  static final _moneyCue = RegExp(r'원|₩|저축|모으|모아|적금|예금|돈|자금|비상금');

  /// LLM 이 고른 목표 유형을 제목으로 검증한다.
  ///
  /// '12월까지 토익 800점 받기'를 모델이 saving(target_value=800)으로 내서 저축
  /// 목표(0원/800원)로 저장된 리허설 사례. 유형은 추적 방식이라 틀리면 화면 전체가
  /// 어긋나므로 코드가 한 번 더 본다. 템플릿(커리큘럼)이 매칭되면 project 이고,
  /// saving 은 제목에 돈 단서가 있을 때만 인정한다. 그 외는 모델 값을 따른다.
  static String coerceGoalType(
    String? type, {
    required String title,
    required bool hasTemplate,
  }) {
    if (hasTemplate) return 'project';
    final t = type ?? 'project';
    if (t == 'saving' && !_moneyCue.hasMatch(title)) return 'project';
    return t;
  }

  /// 제목·요일·시작 시각·반복이 같은 반복 일정 템플릿이 이미 있는가.
  Future<bool> _seriesExists(
    String title,
    String date,
    String? time,
    String repeat,
  ) async {
    final day = DateTime.tryParse(date);
    if (day == null) return false;
    final templates = await _ref
        .read(calendarRepositoryProvider)
        .getRecurringTemplates();
    return templates.any(
      (t) =>
          t['title'] == title &&
          t['repeat'] == repeat &&
          t['time'] == time &&
          DateTime.tryParse(t['date'] as String? ?? '')?.weekday == day.weekday,
    );
  }

  /// 추정 시각에 사용자 선호를 덮는다. 명시 시각(플래그 없음)은 그대로.
  String? _personalizedTime(Map<String, dynamic> args) {
    final t = args['time'] as String?;
    if (t == null || !_isInferred(args) || ampmPreference.isEmpty) return t;
    final hour = int.tryParse(t.split(':').first);
    if (hour == null) return t;
    final want = ampmPreference[hour % 12 == 0 ? 12 : hour % 12];
    if (want == null) return t;
    final isPm = hour >= 12;
    return (want == 'pm') == isPm ? t : flipAmPm(t);
  }

  /// LLM 이 숫자를 문자열('4500')로 흘리는 경우가 있어 캐스트가 아니라 파싱한다.
  /// 숫자가 아니면 0 — 위 금액 가드가 저장을 막는다(예외로 흐름이 끊기지 않게).
  static int asInt(Object? v) => asDouble(v).toInt();

  static double asDouble(Object? v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v.replaceAll(',', '')) ?? 0;
    return 0;
  }

  /// 'YYYY-MM-DD' → 'YYYY-MM'. 날짜가 없거나 형식이 깨졌으면 null(=이번 달).
  static String? monthOf(String? date) =>
      (date != null && date.length >= 7) ? date.substring(0, 7) : null;
}
