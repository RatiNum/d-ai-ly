import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../../core/database/database_helper.dart';
import '../../../core/utils/date_keys.dart';

/// 시연용 시드 데이터 — 일정·지출·수입·예산·목표·기분 1개월분.
///
/// 전시(11월) 항목에 맞춘 모양(10-05 보강):
/// - 맥락 인식 분해: 월(팀 주간 회의)·화·목(전공 수업)이 매주 반복 일정이라 바쁜 요일이고,
///   자격증 목표의 태스크는 토요일에 끝낸 기록이라 토요일이 선호 요일이다. 새 목표를
///   분해하면 태스크가 월·화·목을 피해 토요일 쪽에 놓인다.
/// - 주간 회고: 지난 2주 기분 기록(지지난 주보다 지난주가 좋아지고, 월요일이 낮다).
/// - 한 줄 일기: 습관 목표 '주 3회 헬스 가기'의 이번 주 태스크가 남아 있어 "헬스
///   다녀왔다"가 그 태스크를 끝낸다.
/// - 일정 알림은 끈다(시연 도중 시드 일정 알림이 뜨지 않게). 알림은 대본의 입력으로 보인다.
///
/// 빈 앱으로는 데모에서 보여 줄 것이 없다(홈 카드가 비고, 가계부 차트가 0, 넛지가
/// 뜰 목표도 없다). 시연 직전에 한 번 넣고, 끝나면 지운다. 모든 행에 [marker] 를
/// 남겨(memo / template_key) 사용자가 직접 넣은 데이터와 섞여도 시드만 골라 지운다.
///
/// 날짜는 호출 시점 기준 상대값이라 어느 날 시연해도 "지난달 지출·오늘 일정·밀린
/// 태스크"가 같은 모양으로 나온다. 예산은 upsert 라 표식이 없어 [clear] 가 건드리지
/// 않는다(사용자 예산을 지울 수 없어서) — 시연 기기에서는 무해하다.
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

  /// 이미 넣었으면 지우고 다시 넣는다(중복 없이 항상 같은 모양).
  Future<DemoSeedSummary> seed({DateTime? now}) async {
    final today = now ?? DateTime.now();
    await clear();
    final db = await DatabaseHelper.database;
    final createdAt = today.toIso8601String();
    String day(int offset) => ymd(today.add(Duration(days: offset)));

    final batch = db.batch();

    // 일정 — 지난 2주 + 앞 2주. 오늘 2건(홈 '오늘 일정' 카드). 알림은 끈다.
    for (final e in _events) {
      batch.insert('calendar', {
        'title': e.$2,
        'date': day(e.$1),
        'time': e.$3,
        'alarm_yn': 0,
        'memo': marker,
        'repeat': 'none',
        'created_at': createdAt,
      });
    }
    // 매주 반복 — 요일을 고정해 바쁜 요일(월·화·목)이 날짜와 무관하게 같게 한다.
    // 시작일은 4주 전 그 요일. 앞으로의 회차는 앱 시작 때 펼쳐진다(표식을 물려받음).
    for (final w in _weekly) {
      batch.insert('calendar', {
        'title': w.$2,
        'date': ymd(
          _onOrBefore(today, w.$1).subtract(const Duration(days: 28)),
        ),
        'time': w.$3,
        'alarm_yn': 0,
        'memo': marker,
        'repeat': 'weekly',
        'created_at': createdAt,
      });
    }

    // 지출 — 30일치. OCR 출처 2건은 영수증 시나리오 뒤 "이미 스캔한 것"으로 보인다.
    for (final x in _expenses) {
      batch.insert('expenses', {
        'amount': x.$2.toDouble(),
        'category': x.$3,
        'merchant': x.$4,
        'date': day(x.$1),
        'memo': marker,
        'source': x.$5,
        'is_recurring': 0,
        'created_at': createdAt,
      });
    }

    // 수입 — 지난 급여일(25일) 월급(고정) + 용돈 1건.
    final salaryDay = _lastPayday(today);
    batch.insert('incomes', {
      'amount': 2600000.0,
      'category': '월급',
      'date': ymd(salaryDay),
      'is_recurring': 1,
      'recur_day': 25,
      'memo': marker,
      'created_at': createdAt,
    });
    batch.insert('incomes', {
      'amount': 100000.0,
      'category': '용돈',
      'date': day(-10),
      'is_recurring': 0,
      'memo': marker,
      'created_at': createdAt,
    });
    await batch.commit(noResult: true);

    // 월급의 이번 달 회차(25일)가 이미 지났으면 원장에 '이미 만듦'으로 적는다. 앱 시작 때
    // 지난 회차는 만들자마자 저축에 배분하는데, 260만원이 시드의 저축 목표(남은 90만원)를
    // 채워 달성 처리돼 목표 칸에서 사라졌다(10-06 리허설 결함 2). 25일 전이면 그대로 둔다 —
    // 앞으로의 월급이 '예정 수입'으로 보이고, 배분은 그날이 된 뒤에 한다(10-06 결정).
    final salaryId = Sqflite.firstIntValue(
      await db.rawQuery(
        "SELECT id FROM incomes WHERE memo = ? AND is_recurring = 1",
        [marker],
      ),
    );
    final dim = DateTime(today.year, today.month + 1, 0).day;
    final thisPayday = DateTime(today.year, today.month, 25 <= dim ? 25 : dim);
    final thisMonthIsTemplate =
        salaryDay.year == today.year && salaryDay.month == today.month;
    if (salaryId != null &&
        !thisMonthIsTemplate &&
        !thisPayday.isAfter(DateTime(today.year, today.month, today.day))) {
      await db.insert('recurrence_log', {
        'kind': 'income',
        'template_id': salaryId,
        'occ_date': ymd(thisPayday),
      }, conflictAlgorithm: ConflictAlgorithm.ignore);
    }

    // 예산 — 전체 + 카테고리 2개(가계부 예산 바가 채워져 보이도록).
    await _upsertBudget(db, null, 900000);
    await _upsertBudget(db, '식비', 350000);
    await _upsertBudget(db, '카페', 80000);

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
    var habitCount = 0;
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
      }
    }
    await habitTasks.commit(noResult: true);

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
    final prefs = await SharedPreferences.getInstance();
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
      events: _events.length + _weekly.length,
      expenses: _expenses.length,
      incomes: 2,
      goals: 3,
      tasks: _tasks.length + habitCount,
      moods: moodIds.length,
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
    // 반복 템플릿의 펼침 원장도 지운다(템플릿이 사라지면 쓸모없는 행이다).
    for (final (kind, table, where) in const [
      ('calendar', 'calendar', "repeat IS NOT NULL AND repeat != 'none'"),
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
    final moodIds = (prefs.getStringList(_moodIdsKey) ?? const [])
        .map(int.tryParse)
        .whereType<int>()
        .toList();
    if (moodIds.isNotEmpty) {
      final marks = List.filled(moodIds.length, '?').join(',');
      batch.delete('mood_log', where: 'id IN ($marks)', whereArgs: moodIds);
    }
    await batch.commit(noResult: true);
    await prefs.remove(_moodIdsKey);
  }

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

  // (오늘 기준 일수, 금액, 카테고리, 가맹점, 출처)
  static const List<(int, int, String, String, String)> _expenses = [
    (-29, 4500, '카페', '스타벅스', 'manual'),
    (-28, 12000, '식비', '김밥천국', 'manual'),
    (-27, 1550, '교통', '지하철', 'manual'),
    (-26, 38000, '쇼핑', '무신사', 'manual'),
    (-25, 9000, '식비', '맘스터치', 'manual'),
    (-24, 5200, '카페', '메가커피', 'manual'),
    (-22, 15000, '문화', 'CGV', 'manual'),
    (-21, 21400, '식비', '이마트', 'ocr'),
    (-20, 1550, '교통', '지하철', 'manual'),
    (-19, 6800, '식비', '편의점', 'manual'),
    (-18, 4500, '카페', '스타벅스', 'manual'),
    (-16, 33000, '생활', '올리브영', 'manual'),
    (-15, 11000, '식비', '서브웨이', 'manual'),
    (-14, 1550, '교통', '지하철', 'manual'),
    (-13, 8900, '식비', '배달의민족', 'manual'),
    (-12, 3000, '카페', '이디야', 'manual'),
    (-11, 27500, '식비', '홈플러스', 'ocr'),
    (-10, 15900, '문화', '교보문고', 'manual'),
    (-9, 1550, '교통', '지하철', 'manual'),
    (-8, 7000, '식비', '분식집', 'manual'),
    (-7, 4500, '카페', '스타벅스', 'manual'),
    (-6, 49000, '쇼핑', '쿠팡', 'manual'),
    (-5, 32000, '식비', '친구 생일 저녁', 'manual'),
    (-4, 1550, '교통', '지하철', 'manual'),
    (-3, 6500, '식비', '편의점', 'manual'),
    (-2, 5200, '카페', '메가커피', 'manual'),
    (-1, 13000, '식비', '한솥', 'manual'),
    (-1, 1550, '교통', '지하철', 'manual'),
  ];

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
  });

  final int events;
  final int expenses;
  final int incomes;
  final int goals;
  final int tasks;
  final int moods;

  int get total => events + expenses + incomes + goals + tasks + moods;
}
