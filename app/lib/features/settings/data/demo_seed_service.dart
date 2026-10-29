import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/database/database_helper.dart';
import '../../../core/utils/date_keys.dart';

/// 시연용 시드 데이터 — 일정·지출·수입·예산·목표·기분과 입력 기록.
///
/// 전시(11월) 항목에 맞춘 모양(10-05 보강):
/// - 맥락 인식 분해: 월(팀 주간 회의)·화·목(전공 수업)이 매주 반복 일정이라 바쁜 요일이고,
///   자격증 목표의 태스크는 토요일에 끝낸 기록이라 토요일이 선호 요일이다. 새 목표를
///   분해하면 태스크가 월·화·목을 피해 토요일 쪽에 놓인다.
/// - 주간 회고: 지난 2주 기분 기록(지지난 주보다 지난주가 좋아지고, 월요일이 낮다).
/// - 한 줄 일기: 습관 목표 '주 3회 헬스 가기'의 이번 주 태스크가 남아 있어 "헬스
///   다녀왔다"가 그 태스크를 끝낸다.
/// - 일정 알림은 끈다(시연 도중 시드 일정 알림이 뜨지 않게). 알림은 대본의 입력으로 보인다.
/// - 쓸수록 맞춰지는 기능('D-AI-LY가 배운 것'): 지난 8주 습관 지출(평일 아침 카페·점심
///   식비·오후 간식·퇴근길 교통·수·금요일 배달, 주말 다섯 때)이 그날 그 시각에 적은 것으로
///   들어가(created_at) 낮 시간 어느 때 시연해도 홈에 시간대 제안이 뜬다. 넷플릭스는 석
///   달째 15일에 나가지만 반복으로 등록하지 않아 가계부 맨 위에 반복 등록 제안이 뜨고,
///   통신비·월급은 반복으로 등록돼 있다. '팀 회의'(1시간)·'헬스'(1시간 30분)는 끝 시각이
///   있어 일정 길이를 배우고, 입력 기록의 '커피 4500'은 자주 써서 다시 보내면 즐겨찾기를
///   묻는다.
///
/// 빈 앱으로는 데모에서 보여 줄 것이 없다(홈 카드가 비고, 가계부 차트가 0, 넛지가
/// 뜰 목표도 없다). 시연 직전에 한 번 넣고, 끝나면 지운다. 행마다 [marker] 를
/// 남겨(memo / template_key / 입력 기록의 session_id) 사용자가 직접 넣은 데이터와 섞여도
/// 시드만 골라 지운다. 수입은 메모가 화면(수입 줄·간편 입력 메모 칩)에 보여서 표식 대신
/// 넣은 행 id 를 설정 저장소에 둔다(기분 기록과 같다).
///
/// 날짜는 호출 시점 기준 상대값이라 어느 날 시연해도 "지난달 지출·오늘 일정·밀린
/// 태스크"가 같은 모양으로 나온다. 기록한 시각(created_at, 기기 현지 시각)도 그날의
/// 그럴듯한 시각이고, 넣는 시점보다 늦은 기록은 없다(오늘 쓴 돈은 넣지 않는다 — 오늘
/// 이미 적은 것으로 보여 시간대 제안이 숨지 않게). 예산은 upsert 라 표식이 없어
/// [clear] 가 건드리지 않는다(사용자 예산을 지울 수 없어서) — 시연 기기에서는 무해하다.
class DemoSeedService {
  const DemoSeedService();

  /// 시드 행을 식별하는 표식(memo 또는 template_key).
  static const String marker = 'demo_seed';

  /// 시드 목표 제목 — 대본의 "진척 확인"·넛지 시나리오가 이 이름을 부른다.
  static const String goalTitle = '자격증 시험 합격';

  /// 습관 목표 제목 — 일기 시연("헬스 다녀왔다")이 이 목표의 태스크를 끝낸다.
  static const String habitTitle = '주 3회 헬스 가기';

  /// 기분 기록에는 표식 칸이 없어 넣은 행 id 를 설정 저장소에 둔다.
  static const String _moodIdsKey = 'demo_seed_mood_ids';

  /// 수입도 넣은 행 id 로 지운다(메모는 화면에 보이는 칸이라 표식을 쓰지 않는다).
  static const String _incomeIdsKey = 'demo_seed_income_ids';

  /// 습관 지출을 넣는 기간(오늘은 빼고).
  static const int habitDays = 56;

  /// 이미 넣었으면 지우고 다시 넣는다(중복 없이 항상 같은 모양).
  Future<DemoSeedSummary> seed({DateTime? now}) async {
    final today = now ?? DateTime.now();
    await clear();
    final db = await DatabaseHelper.database;
    final midnight = DateTime(today.year, today.month, today.day);
    DateTime date(int offset) =>
        DateTime(today.year, today.month, today.day + offset);
    String day(int offset) => ymd(date(offset));
    // 그날 그 시각에 적은 것으로(넣는 시점보다 늦지 않게).
    String stamp(DateTime d, int minute) {
      final at = DateTime(d.year, d.month, d.day, minute ~/ 60, minute % 60);
      return (at.isAfter(today) ? today : at).toIso8601String();
    }

    final batch = db.batch();

    // 일정 — 지난 2주 + 앞 2주. 오늘 2건(홈 '오늘 일정' 카드). 알림은 끈다. 이틀 전 밤에
    // 적어 둔 것으로 친다.
    for (final e in _events) {
      batch.insert('calendar', {
        'title': e.$2,
        'date': day(e.$1),
        'time': e.$3,
        'alarm_yn': 0,
        'memo': marker,
        'repeat': 'none',
        'created_at': stamp(date(e.$1 - 2), 21 * 60),
      });
    }
    // 매주 반복 — 요일을 고정해 바쁜 요일(월·화·목)이 날짜와 무관하게 같게 한다.
    // 시작일은 4주 전 그 요일. 앞으로의 회차는 앱 시작 때 펼쳐진다(표식을 물려받음).
    for (final w in _weekly) {
      final start = _onOrBefore(today, w.$1).subtract(const Duration(days: 28));
      batch.insert('calendar', {
        'title': w.$2,
        'date': ymd(start),
        'time': w.$3,
        'alarm_yn': 0,
        'memo': marker,
        'repeat': 'weekly',
        'created_at': stamp(start.subtract(const Duration(days: 1)), 20 * 60),
      });
    }
    // 끝 시각이 있는 지난 일정 — 일정 길이 배우기가 평소 길이를 배운다. 이미 바쁜 요일
    // (월·목)에만 두어 맥락 인식 분해의 바쁜 요일이 바뀌지 않게 한다. 오늘은 넣지 않는다.
    var timedEvents = 0;
    for (final t in _timedPast) {
      final last = _onOrBefore(
        midnight.subtract(const Duration(days: 1)),
        t.$1,
      );
      for (var w = 0; w < 4; w++) {
        final d = last.subtract(Duration(days: 7 * w));
        batch.insert('calendar', {
          'title': t.$2,
          'date': ymd(d),
          'time': t.$3,
          'end_time': t.$4,
          'alarm_yn': 0,
          'memo': marker,
          'repeat': 'none',
          'created_at': stamp(d.subtract(const Duration(days: 2)), 21 * 60),
        });
        timedEvents++;
      }
    }

    // 지출 — 습관(지난 8주) + 그때그때 쓴 것(30일) + 매달 나가는 것. 기록한 시각 순으로
    // 넣는다(id 가 시간 순이 되게).
    final spends = [
      ..._habitSpends(today),
      for (final x in _expenses)
        _Spend(date(x.$1), x.$6, x.$2, x.$3, x.$4, source: x.$5),
      ..._monthlySpends(today),
    ]..sort((a, b) => a.at.compareTo(b.at));
    for (final x in spends) {
      batch.insert('expenses', {
        'amount': x.amount.toDouble(),
        'category': x.category,
        'merchant': x.merchant,
        'date': ymd(x.day),
        'memo': marker,
        'source': x.source,
        'is_recurring': x.recurDay == null ? 0 : 1,
        'recur_day': x.recurDay,
        'created_at': stamp(x.day, x.minute),
      });
    }
    await batch.commit(noResult: true);

    // 수입 — 지난 급여일(25일) 월급(반복) + 그 전 달 월급 + 용돈 1건. 메모는 화면에 보이는
    // 칸이라 표식 대신 행 id 를 남긴다.
    // 월급 템플릿은 가장 최근 급여일에 둔다. 그래서 이번 달 회차는 템플릿 행 자신(25일
    // 이후)이거나 아직 오지 않은 25일이라, 앱 시작 때 260만원이 시드의 저축 목표를 채워
    // 목표 칸에서 사라지는 일(10-06 리허설 결함 2)이 없다. 앞으로의 월급은 '예정 수입'으로
    // 보이고, 배분은 그날이 된 뒤에 한다(10-06 결정).
    final salaryDay = _lastPayday(today);
    final prevPayday = DateTime(salaryDay.year, salaryDay.month - 1, 25);
    final incomeIds = <String>[];
    for (final row in [
      {
        'amount': 2600000.0,
        'category': '월급',
        'date': ymd(prevPayday),
        'is_recurring': 0,
        'created_at': stamp(prevPayday, 9 * 60 + 5),
      },
      {
        'amount': 100000.0,
        'category': '용돈',
        'date': day(-10),
        'is_recurring': 0,
        'memo': '부모님',
        'created_at': stamp(date(-10), 18 * 60),
      },
      {
        'amount': 2600000.0,
        'category': '월급',
        'date': ymd(salaryDay),
        'is_recurring': 1,
        'recur_day': 25,
        'created_at': stamp(salaryDay, 9 * 60 + 5),
      },
    ]) {
      incomeIds.add('${await db.insert('incomes', row)}');
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_incomeIdsKey, incomeIds);

    // 입력 기록 — 입력바에서 저장까지 간 문장. '커피 4500'은 자주 써서 최근 입력 칩 맨
    // 앞에 오고, 한 번 더 보내면 즐겨찾기로 둘지 묻는다. 그 지출을 적은 시각에 둔다.
    final inputs = _inputLog(spends);
    final logs = db.batch();
    for (final (text, x) in inputs) {
      logs.insert('interaction_log', {
        'session_id': marker,
        'occurred_at': x.at.toUtc().toIso8601String(),
        'input_text': text,
        'context_tab': 'home',
        'source': 'backend',
        'functions_json': jsonEncode([
          {
            'name': 'add_expense',
            'arguments': {'amount': x.amount, 'category': x.category},
          },
        ]),
        'sync_state': 'local_only',
      });
    }
    await logs.commit(noResult: true);

    // 예산 — 전체 + 카테고리 2개(가계부 예산 바가 채워져 보이도록). 매일 커피·점심이
    // 들어가므로 한 달을 다 채워도 넘치지 않을 만큼.
    await _upsertBudget(db, null, 1200000);
    await _upsertBudget(db, '식비', 450000);
    await _upsertBudget(db, '카페', 200000);

    // 목표 — 4주 전 시작, 8주 계획(주차 태스크는 각 주 목요일쯤). 1~3주차 완료,
    // 4주차는 사흘 밀림(넛지·밀림 배너), 5주차가 다음 태스크. 진척률 37.5%.
    final goalId = await db.insert('goals', {
      'title': goalTitle,
      'type': 'project',
      'status': 'active',
      'deadline': day(35),
      'progress': 3 / 8 * 100,
      'current_value': 0,
      'template_key': marker,
      'created_at': today.subtract(const Duration(days: 28)).toIso8601String(),
    });
    final tasks = db.batch();
    for (var i = 0; i < _tasks.length; i++) {
      final offset = -28 + i * 7 + 4; // -24, -17, -10, -3(밀림), +4, …
      final done = i < 3;
      // 끝낸 날은 그 주 토요일(오늘을 넘지 않게) — 토요일이 선호 요일이 된다.
      final doneAt = _onOrBefore(
        today.add(Duration(days: offset + 6)),
        DateTime.saturday,
      );
      tasks.insert('tasks', {
        'goal_id': goalId,
        'title': _tasks[i],
        'scheduled_date': day(offset),
        'is_done': done ? 1 : 0,
        'week_number': i + 1,
        'source': 'ai_recommended',
        'is_rescheduled': 0,
        'completed_at': done
            ? DateTime(
                doneAt.year,
                doneAt.month,
                doneAt.day,
                15,
              ).toIso8601String()
            : null,
      });
    }
    await tasks.commit(noResult: true);

    // 습관 — 주 3회(월·수·금) 헬스. 지난 2주는 대부분 했고(지난주 수요일은 빠짐), 이번 주
    // 남은 회차는 아직이다. 이번 주 회차가 모두 지났으면 다음 주 첫 회차가 남는다.
    final habitId = await db.insert('goals', {
      'title': habitTitle,
      'type': 'habit',
      'status': 'active',
      'deadline': day(56),
      'progress': 0,
      'current_value': 0,
      'template_key': marker,
      'created_at': today.subtract(const Duration(days: 21)).toIso8601String(),
    });
    final habitTasks = db.batch();
    var habitCount = 0, habitDone = 0;
    final startMonday = _onOrBefore(
      today,
      DateTime.monday,
    ).subtract(const Duration(days: 14));
    for (var w = 0; w < 4; w++) {
      for (final wd in const [0, 2, 4]) {
        final d = startMonday.add(Duration(days: w * 7 + wd));
        // 지난주 수요일은 빠진 날 — 행을 두지 않는다(밀린 태스크로 남기지 않으려고).
        if (w == 1 && wd == 2) continue;
        final done = d.isBefore(DateTime(today.year, today.month, today.day));
        habitTasks.insert('tasks', {
          'goal_id': habitId,
          'title': '헬스 가기',
          'scheduled_date': ymd(d),
          'is_done': done ? 1 : 0,
          'week_number': w + 1,
          'source': 'user',
          'is_rescheduled': 0,
          'completed_at': done
              ? DateTime(d.year, d.month, d.day, 20).toIso8601String()
              : null,
        });
        habitCount++;
        if (done) habitDone++;
      }
    }
    await habitTasks.commit(noResult: true);
    // 진척은 끝낸 회차 비율 — 0 으로 두면 시드 직후 0% 였다가 일기로 한 회차를 끝내면
    // 73% 로 뛰었다(10-29 리허설). 태스크를 끝낼 때 다시 계산하는 값과 같은 식이다.
    await db.update(
      'goals',
      {'progress': habitDone / habitCount * 100},
      where: 'id = ?',
      whereArgs: [habitId],
    );

    // 기분 — 지난 14일 하루 한 번(밤 9시 반). 지지난 주보다 지난주가 좋고 월요일이 낮다.
    final moodIds = <String>[];
    for (var i = 14; i >= 1; i--) {
      final d = today.subtract(Duration(days: i));
      final recent = i <= 7;
      var level = recent ? 4 : 3;
      if (d.weekday == DateTime.monday) level = 2;
      if (d.weekday == DateTime.saturday) level = recent ? 5 : 4;
      final id = await db.insert('mood_log', {
        'mood_level': level,
        'recorded_at': DateTime(
          d.year,
          d.month,
          d.day,
          21,
          30,
        ).toIso8601String(),
        'note': _moodNotes[d.weekday],
      });
      moodIds.add('$id');
    }
    await prefs.setStringList(_moodIdsKey, moodIds);

    // 저축 목표 — 수입 등록 시 자동 배분(allocateIncome) 시나리오의 대상.
    await db.insert('goals', {
      'title': '노트북 바꾸기',
      'type': 'saving',
      'status': 'active',
      'deadline': day(90),
      'progress': 40,
      'target_value': 1500000.0,
      'current_value': 600000.0,
      'template_key': marker,
      'priority': 1,
      'created_at': today.subtract(const Duration(days: 30)).toIso8601String(),
    });

    return DemoSeedSummary(
      events: _events.length + _weekly.length + timedEvents,
      expenses: spends.length,
      incomes: incomeIds.length,
      goals: 3,
      tasks: _tasks.length + habitCount,
      moods: moodIds.length,
      inputs: inputs.length,
    );
  }

  /// 시드 행만 지운다. 예산은 남긴다.
  Future<void> clear() async {
    final db = await DatabaseHelper.database;
    final goalIds = (await db.query(
      'goals',
      columns: ['id'],
      where: 'template_key = ?',
      whereArgs: [marker],
    )).map((r) => r['id'] as int).toList();
    final batch = db.batch();
    if (goalIds.isNotEmpty) {
      final marks = List.filled(goalIds.length, '?').join(',');
      batch.delete('tasks', where: 'goal_id IN ($marks)', whereArgs: goalIds);
      batch.delete(
        'nudge_log',
        where: 'goal_id IN ($marks)',
        whereArgs: goalIds,
      );
      batch.delete('goals', where: 'template_key = ?', whereArgs: [marker]);
    }
    // 반복 템플릿의 펼침 원장도 지운다(템플릿이 사라지면 쓸모없는 행이다). 수입은 예전
    // 시드(메모에 표식)가 남았을 때만 여기서 걸린다.
    for (final (kind, table, where) in const [
      ('calendar', 'calendar', "repeat IS NOT NULL AND repeat != 'none'"),
      ('expense', 'expenses', 'is_recurring = 1'),
      ('income', 'incomes', 'is_recurring = 1'),
      // 미리 만든 월급 회차의 배분 대기(recurrence_service.dart).
      ('income_alloc_pending', 'incomes', 'is_recurring = 1'),
    ]) {
      final ids = (await db.query(
        table,
        columns: ['id'],
        where: '$where AND memo = ?',
        whereArgs: [marker],
      )).map((r) => r['id'] as int).toList();
      if (ids.isEmpty) continue;
      final marks = List.filled(ids.length, '?').join(',');
      batch.delete(
        'recurrence_log',
        where: 'kind = ? AND template_id IN ($marks)',
        whereArgs: [kind, ...ids],
      );
    }
    batch.delete('calendar', where: 'memo = ?', whereArgs: [marker]);
    batch.delete('expenses', where: 'memo = ?', whereArgs: [marker]);
    batch.delete('incomes', where: 'memo = ?', whereArgs: [marker]);
    final prefs = await SharedPreferences.getInstance();
    // 수입 — 넣은 행과, 월급 템플릿이 펼친 회차(원장의 날짜·같은 분류·같은 금액, 템플릿보다
    // 나중에 생긴 행). 회차는 메모를 물려받을 뿐이라 표식이 없다.
    final incomeIds = _ids(prefs, _incomeIdsKey);
    if (incomeIds.isNotEmpty) {
      final marks = List.filled(incomeIds.length, '?').join(',');
      final templates = await db.query(
        'incomes',
        where: 'id IN ($marks) AND is_recurring = 1',
        whereArgs: incomeIds,
      );
      for (final t in templates) {
        final logged = await db.query(
          'recurrence_log',
          columns: ['occ_date'],
          where: "kind = 'income' AND template_id = ?",
          whereArgs: [t['id']],
        );
        for (final o in logged) {
          batch.delete(
            'incomes',
            where:
                "date = ? AND IFNULL(category, '') = IFNULL(?, '') "
                'AND amount = ? AND IFNULL(is_recurring, 0) = 0 AND id > ?',
            whereArgs: [o['occ_date'], t['category'], t['amount'], t['id']],
          );
        }
        batch.delete(
          'recurrence_log',
          where:
              "kind IN ('income', 'income_alloc_pending') AND template_id = ?",
          whereArgs: [t['id']],
        );
      }
      batch.delete('incomes', where: 'id IN ($marks)', whereArgs: incomeIds);
    }
    // 입력 기록과 그 메타데이터.
    batch.delete(
      'interaction_meta',
      where:
          'interaction_id IN (SELECT id FROM interaction_log WHERE session_id = ?)',
      whereArgs: [marker],
    );
    batch.delete(
      'interaction_log',
      where: 'session_id = ?',
      whereArgs: [marker],
    );
    final moodIds = _ids(prefs, _moodIdsKey);
    if (moodIds.isNotEmpty) {
      final marks = List.filled(moodIds.length, '?').join(',');
      batch.delete('mood_log', where: 'id IN ($marks)', whereArgs: moodIds);
    }
    await batch.commit(noResult: true);
    await prefs.remove(_moodIdsKey);
    await prefs.remove(_incomeIdsKey);
  }

  static List<int> _ids(SharedPreferences prefs, String key) =>
      (prefs.getStringList(key) ?? const [])
          .map(int.tryParse)
          .whereType<int>()
          .toList();

  /// 시드가 들어 있는가(설정 화면 부제·버튼 상태용).
  Future<bool> isSeeded() async {
    final db = await DatabaseHelper.database;
    final n = Sqflite.firstIntValue(
      await db.rawQuery('SELECT COUNT(*) FROM goals WHERE template_key = ?', [
        marker,
      ]),
    );
    return (n ?? 0) > 0;
  }

  static Future<void> _upsertBudget(
    Database db,
    String? category,
    double amount,
  ) async {
    final updated = category == null
        ? await db.update('budgets', {
            'amount': amount,
          }, where: 'category IS NULL')
        : await db.update(
            'budgets',
            {'amount': amount},
            where: 'category = ?',
            whereArgs: [category],
          );
    if (updated == 0) {
      await db.insert('budgets', {'category': category, 'amount': amount});
    }
  }

  /// [d] 와 같은 날이거나 그 전의 가장 가까운 [weekday] 요일(시각은 버린다).
  static DateTime _onOrBefore(DateTime d, int weekday) {
    final day = DateTime(d.year, d.month, d.day);
    return day.subtract(Duration(days: (day.weekday - weekday) % 7));
  }

  /// 오늘 이전의 가장 가까운 25일.
  static DateTime _lastPayday(DateTime today) {
    if (today.day >= 25) return DateTime(today.year, today.month, 25);
    return DateTime(today.year, today.month - 1, 25);
  }

  // (오늘 기준 일수, 제목, 시각)
  static const List<(int, String, String?)> _events = [
    (-12, '치과 정기검진', '11:00'),
    (-5, '친구 생일 저녁', '19:00'),
    (0, '캡스톤 스터디', '14:00'),
    (0, '팀 미팅', '10:30'),
    (1, '병원 예약', '15:00'),
    (3, '부모님 저녁 식사', '18:30'),
    (5, 'AI 세미나', '16:00'),
    (8, '프로젝트 중간 제출', null),
    (12, '영화 보기', '20:00'),
    (14, '동창 모임', '19:00'),
  ];

  // 매주 반복(요일, 제목, 시각) — 바쁜 요일 월·화·목.
  static const List<(int, String, String)> _weekly = [
    (DateTime.monday, '팀 주간 회의', '10:00'),
    (DateTime.tuesday, '데이터베이스 수업', '13:00'),
    (DateTime.thursday, '데이터베이스 수업', '13:00'),
  ];

  // 요일별 기분 메모(서버 동기화에 동의했을 때만 회고 문장 재료로 쓰인다).
  static const Map<int, String> _moodNotes = {
    DateTime.monday: '회의가 길어져서 지침',
    DateTime.tuesday: '수업 과제 마감',
    DateTime.wednesday: '헬스 다녀와서 개운',
    DateTime.thursday: '스터디 진도 잘 나감',
    DateTime.friday: '한 주 마무리',
    DateTime.saturday: '모의고사 끝내서 뿌듯',
    DateTime.sunday: '푹 쉼',
  };

  // 끝 시각이 있는 지난 일정(요일, 제목, 시작, 끝) — 최근 네 번.
  static const List<(int, String, String, String)> _timedPast = [
    (DateTime.thursday, '팀 회의', '15:00', '16:00'),
    (DateTime.monday, '헬스', '19:00', '20:30'),
  ];

  // 그때그때 쓴 것(오늘 기준 일수, 금액, 카테고리, 가맹점, 출처, 기록한 시각(분)). OCR
  // 출처 2건은 영수증 시나리오 뒤 "이미 스캔한 것"으로 보인다. 날마다 되풀이하는 커피·점심
  // 등은 [_habitSpends] 가 만든다.
  static const List<(int, int, String, String, String, int)> _expenses = [
    (-26, 38000, '쇼핑', '무신사', 'manual', 22 * 60 + 10),
    (-22, 15000, '문화', 'CGV', 'manual', 19 * 60 + 40),
    (-21, 21400, '식비', '이마트', 'ocr', 18 * 60 + 20),
    (-16, 33000, '생활', '올리브영', 'manual', 18 * 60 + 50),
    (-11, 27500, '식비', '홈플러스', 'ocr', 17 * 60 + 40),
    (-10, 15900, '문화', '교보문고', 'manual', 20 * 60 + 10),
    (-6, 49000, '쇼핑', '쿠팡', 'manual', 23 * 60 + 5),
    (-5, 32000, '식비', '친구 생일 저녁', 'manual', 21 * 60 + 30),
  ];

  /// 친구 생일 저녁(5일 전) — 그날 저녁 습관 지출(배달·편의점)은 거른다.
  static const int _dinnerOut = -5;

  /// 습관처럼 되풀이한 지출 — 지난 [habitDays]일(오늘은 빼고). 평일과 쉬는 날(주말·
  /// 공휴일)을 따로 세어(k) 시각·금액을 돌려 가며 고른다.
  ///
  /// 시각은 기준 시각에서 조금씩 흩어 두었다. 시간대 예측은 지금 ±45분 안에 같은 지출을
  /// 기록한 날이 지난 4주에 사흘 이상이면 묻는데, 흩어 둔 시각이 이웃한 습관과 겹쳐 평일
  /// 8시 반~19시, 주말 10시~18시 반 어느 때든 한 가지는 뜬다(demo_seed_test 가 확인).
  /// 이른 점심(11시 10분·35분)은 김밥천국이다 — 그 묶음이 오전 늦게를 덮고, 사용처 없는
  /// 점심은 가운데가 12시 반이라 배운 것에 '평일 12시 반쯤 식비 9,000원'으로 보인다.
  static List<_Spend> _habitSpends(DateTime today) {
    final out = <_Spend>[];
    var weekday = 0, weekend = 0;
    for (var back = 1; back <= habitDays; back++) {
      final d = DateTime(today.year, today.month, today.day - back);
      final rest =
          d.weekday >= DateTime.saturday || holidayName(ymd(d)) != null;
      final k = rest ? weekend++ : weekday++;
      final dinnerOut = back == -_dinnerOut;
      void add(
        int base,
        List<int> offsets,
        int amount,
        String category,
        String? merchant,
      ) {
        out.add(
          _Spend(
            d,
            base + offsets[k % offsets.length],
            amount,
            category,
            merchant,
          ),
        );
      }

      if (rest) {
        add(10 * 60 + 30, const [-15, 15], 2000, '카페', '메가커피');
        add(
          12 * 60 + 30,
          const [-15, 15],
          const [8900, 8900, 10400][k % 3],
          '식비',
          '맘스터치',
        );
        add(
          14 * 60 + 30,
          const [-15, 15],
          const [3000, 4000][k % 2],
          '간식',
          null,
        );
        add(
          16 * 60 + 30,
          const [-15, 15],
          const [6200, 6200, 6800][k % 3],
          '카페',
          '투썸플레이스',
        );
        if (!dinnerOut) {
          add(
            18 * 60 + 30,
            const [-15, 15],
            const [3800, 4500, 3800, 2900][k % 4],
            '편의점',
            'GS25',
          );
        }
        continue;
      }
      if (k % 7 != 3) {
        add(8 * 60 + 40, const [-20, -5, 10, 30, 60, 75], 4500, '카페', '스타벅스');
      }
      if (k % 9 != 4) {
        add(
          12 * 60 + 30,
          const [-80, -55, -25, 0, 15, 35, 55],
          k % 10 == 7 ? 9500 : 9000,
          '식비',
          k % 7 < 2 ? '김밥천국' : null,
        );
      }
      if (k % 5 != 2) {
        add(
          15 * 60 + 30,
          const [-70, -35, 0, 30, 70],
          const [3000, 2500, 3000, 2000, 3500, 3000][k % 6],
          '간식',
          null,
        );
      }
      if (d.weekday != DateTime.friday) {
        add(18 * 60 + 15, const [-55, -30, -10, 15, 45], 1550, '교통', '지하철');
      }
      // 저녁 배달은 수·금요일(금요일은 퇴근길 지하철 없이 바로 집).
      if ((d.weekday == DateTime.wednesday || d.weekday == DateTime.friday) &&
          !dinnerOut) {
        add(
          19 * 60 + 30,
          const [-20, -5, 10, 25],
          const [18000, 18000, 21000, 18000, 16500][k % 5],
          '배달',
          '배달의민족',
        );
      }
    }
    return out;
  }

  /// 매달 나가는 것 — 오늘 전의 최근 석 달. 넷플릭스(15일)는 반복으로 등록하지 않아
  /// 가계부 맨 위에 반복 등록 제안이 뜬다. 통신비(3일)는 가장 최근 회차가 반복
  /// 템플릿이라 제안하지 않는다(앞으로의 회차는 앱 시작 때 펼쳐진다).
  static List<_Spend> _monthlySpends(DateTime today) {
    List<DateTime> lastThree(int dayOfMonth) {
      final out = <DateTime>[];
      var m = DateTime(today.year, today.month, dayOfMonth);
      if (!m.isBefore(DateTime(today.year, today.month, today.day))) {
        m = DateTime(today.year, today.month - 1, dayOfMonth);
      }
      for (var i = 0; i < 3; i++) {
        out.add(DateTime(m.year, m.month - i, dayOfMonth));
      }
      return out;
    }

    final phone = lastThree(3);
    return [
      for (final d in lastThree(15))
        _Spend(d, 21 * 60 + 10, 13500, '구독', '넷플릭스'),
      for (final d in phone)
        _Spend(
          d,
          9 * 60 + 30,
          55000,
          '통신비',
          '휴대폰 요금',
          recurDay: d == phone.first ? 3 : null,
        ),
    ];
  }

  /// 입력바로 적은 지출 — (문장, 그 지출). 지난 4주의 아침 커피 일곱 번은 '커피 4500',
  /// 사용처 없는 점심 세 번은 '점심 9000', 3,000원 간식 두 번은 '간식 3000'.
  static List<(String, _Spend)> _inputLog(List<_Spend> spends) {
    final recent = [...spends]..sort((a, b) => b.at.compareTo(a.at));
    final from = recent.isEmpty
        ? DateTime(0)
        : recent.first.at.subtract(const Duration(days: 28));
    List<(String, _Spend)> pick(
      String text,
      int count,
      bool Function(_Spend) match, {
      int every = 1,
    }) {
      final hits = [
        for (final x in recent)
          if (x.at.isAfter(from) && match(x)) x,
      ];
      return [
        for (var i = 0; i < hits.length && i ~/ every < count; i += every)
          (text, hits[i]),
      ];
    }

    return [
      ...pick('커피 4500', 7, (x) => x.merchant == '스타벅스', every: 2),
      ...pick(
        '점심 9000',
        3,
        (x) => x.category == '식비' && x.merchant == null && x.amount == 9000,
        every: 3,
      ),
      ...pick(
        '간식 3000',
        2,
        (x) => x.category == '간식' && x.amount == 3000,
        every: 2,
      ),
    ]..sort((a, b) => a.$2.at.compareTo(b.$2.at));
  }

  // 특정 자격증 이름을 쓰지 않는다 — 보고서·화면 예시와 같은 일반형("자격증 따기").
  static const List<String> _tasks = [
    '기출 5개년 유형 정리',
    '1과목 핵심 정리와 문제 풀이',
    '2과목 핵심 정리와 문제 풀이',
    '모의고사 1회 풀고 오답 정리',
    '3과목 핵심 정리와 문제 풀이',
    '모의고사 2회 풀고 오답 정리',
    '취약 과목 집중 복습',
    '최종 모의고사와 시험장 준비',
  ];
}

/// [DemoSeedService.seed] 결과 요약(안내 문구용).
class DemoSeedSummary {
  const DemoSeedSummary({
    required this.events,
    required this.expenses,
    required this.incomes,
    required this.goals,
    required this.tasks,
    this.moods = 0,
    this.inputs = 0,
  });

  final int events;
  final int expenses;
  final int incomes;
  final int goals;
  final int tasks;
  final int moods;

  /// 입력 기록(최근 입력 제안·즐겨찾기 재료). 화면에 보이는 기록이 아니라 [total] 에 넣지
  /// 않는다.
  final int inputs;

  int get total => events + expenses + incomes + goals + tasks + moods;
}

/// 지출 한 건 — 쓴 날, 기록한 시각(분), 금액, 분류, 사용처.
class _Spend {
  const _Spend(
    this.day,
    this.minute,
    this.amount,
    this.category,
    this.merchant, {
    this.source = 'manual',
    this.recurDay,
  });

  final DateTime day;
  final int minute;
  final int amount;
  final String category;
  final String? merchant;
  final String source;

  /// 매달 반복 템플릿이면 그 날(1~31).
  final int? recurDay;

  DateTime get at =>
      DateTime(day.year, day.month, day.day, minute ~/ 60, minute % 60);
}
