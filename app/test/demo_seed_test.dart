// 시연용 시드 — 넣기·지우기가 사용자 데이터를 건드리지 않고, 두 번 넣어도 한 벌만 남는다.
// 기록한 시각이 그럴듯해서 'D-AI-LY가 배운 것'의 학습이 시드만으로 보인다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/frequent_money.dart';
import 'package:daily_app/features/expenses/data/routines.dart';
import 'package:daily_app/features/expenses/data/quick_amount_steps.dart';
import 'package:daily_app/features/expenses/data/quick_memo_suggest.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/life_context.dart';
import 'package:daily_app/features/input/data/input_suggestions.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/insights/data/weekly_stats.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';
import 'package:daily_app/features/recurrence/recurring_learning.dart';
import 'package:daily_app/features/settings/data/demo_seed_service.dart';
import 'package:daily_app/features/suggestions/data/favorites.dart';
import 'package:daily_app/features/suggestions/data/suggestion_records.dart';
import 'package:daily_app/features/suggestions/data/time_patterns.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' show Sqflite;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  const service = DemoSeedService();
  final now = DateTime(2026, 9, 29, 10); // 4주차 데모 주 화요일

  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
  });

  Future<int> count(String table, [String? where, List<Object?>? args]) async {
    final db = await DatabaseHelper.database;
    return Sqflite.firstIntValue(
      await db.rawQuery(
        'SELECT COUNT(*) FROM $table${where == null ? '' : ' WHERE $where'}',
        args,
      ),
    )!;
  }

  test('한 달치가 들어가고 요약 수와 DB 행 수가 같다', () async {
    final s = await service.seed(now: now);
    expect(await count('calendar'), s.events);
    expect(await count('expenses'), s.expenses);
    expect(await count('incomes'), s.incomes);
    expect(await count('goals'), s.goals);
    expect(await count('tasks'), s.tasks);
    expect(await count('budgets'), 3);
    expect(await count('mood_log'), s.moods);
    expect(await count('interaction_log'), s.inputs);
    expect(s.moods, 14);
    expect(s.goals, 3);
    expect(s.incomes, 3);
    expect(s.total, greaterThan(250));
    expect(await service.isSeeded(), isTrue);
  });

  test('기록한 시각은 그날의 현지 시각이고, 넣는 시점보다 늦은 기록은 없다', () async {
    await service.seed(now: now);
    final db = await DatabaseHelper.database;
    for (final table in ['expenses', 'incomes', 'calendar']) {
      for (final r in await db.query(table)) {
        final raw = r['created_at'] as String;
        expect(raw.endsWith('Z'), isFalse, reason: '$table: 현지 시각');
        expect(
          DateTime.parse(raw).isAfter(now),
          isFalse,
          reason: '$table $raw',
        );
      }
    }
    // 지출은 쓴 날 적었고, 오늘 쓴 돈은 없다(오늘 이미 적은 것으로 보이지 않게).
    for (final r in await db.query('expenses')) {
      expect(ymd(DateTime.parse(r['created_at'] as String)), r['date']);
    }
    expect(await count('expenses', 'date = ?', [ymd(now)]), 0);
    // 습관 지출은 8~12주를 덮는다(매달 나가는 것은 석 달).
    final first =
        (await db.rawQuery(
              "SELECT MIN(date) AS d FROM expenses "
              "WHERE category NOT IN ('구독', '통신비')",
            )).first['d']
            as String;
    expect(
      DateTime(
        now.year,
        now.month,
        now.day,
      ).difference(DateTime.parse(first)).inDays,
      inInclusiveRange(56, 84),
    );
    // 입력 기록은 어제까지(이어지는 사용자 입력이 시드 세션에 묶이지 않게).
    final last =
        (await db.rawQuery(
              'SELECT MAX(occurred_at) AS t FROM interaction_log',
            )).first['t']
            as String;
    expect(
      DateTime.parse(last).isBefore(DateTime(now.year, now.month, now.day)),
      isTrue,
    );
    // 수입 메모에는 표식이 보이지 않는다(수입 줄·메모 칩에 그대로 나온다).
    expect(await count('incomes', 'memo = ?', [DemoSeedService.marker]), 0);
  });

  test('데모 화면이 필요로 하는 모양 — 오늘 일정 2건, 밀린 태스크 1건, 진척 3/8', () async {
    await service.seed(now: now);
    expect(await count('calendar', 'date = ?', [ymd(now)]), 2);
    final overdue = await count('tasks', 'scheduled_date < ? AND is_done = 0', [
      ymd(now),
    ]);
    expect(overdue, 1);
    final goal = await GoalsRepository().findGoalByHint('자격증');
    final p = await GoalsRepository().getProgress(goal!['id'] as int);
    expect((p.total, p.done), (8, 3));
    // 습관 목표의 진척도 끝낸 회차 비율이다 — 0% 로 두면 첫 완료에 크게 뛴다.
    final habit = (await (await DatabaseHelper.database).query(
      'goals',
      where: 'title = ?',
      whereArgs: [DemoSeedService.habitTitle],
    )).single;
    final hp = await GoalsRepository().getProgress(habit['id'] as int);
    expect(habit['progress'], closeTo(hp.done / hp.total * 100, 0.01));
    expect(hp.done, greaterThan(0));
    // 지난 급여일: 9/29 기준 9/25.
    expect(
      await count('incomes', 'date = ? AND is_recurring = 1', ['2026-09-25']),
      1,
    );
    // 이번 달 지출이 있어야 가계부 차트가 0 이 아니다.
    expect(await count('expenses', "date LIKE '2026-09-%'"), greaterThan(10));
    // 예산은 한 달 내내 써도 넘치지 않는다(예산 바가 채워져 보이되 빨갛지 않게).
    final db = await DatabaseHelper.database;
    for (final (category, budget) in [
      (null, 1200000),
      ('식비', 450000),
      ('카페', 200000),
    ]) {
      final spent =
          (await db.rawQuery(
                'SELECT SUM(amount) AS s FROM expenses WHERE date LIKE ?'
                '${category == null ? '' : ' AND category = ?'}',
                ['2026-09-%', ?category],
              )).first['s']
              as num;
      expect(spent, lessThan(budget), reason: '$category');
    }
  });

  test('두 번 넣어도 한 벌, 지우면 시드만 사라지고 사용자 행은 남는다', () async {
    final db = await DatabaseHelper.database;
    await db.insert('calendar', {
      'title': '내 일정',
      'date': ymd(now),
      'created_at': now.toIso8601String(),
    });
    await db.insert('expenses', {
      'amount': 1000.0,
      'date': ymd(now),
      'created_at': now.toIso8601String(),
    });
    final myGoal = await GoalsRepository().insertGoal(
      title: '내 목표',
      type: 'habit',
    );

    final a = await service.seed(now: now);
    final b = await service.seed(now: now);
    expect(await count('calendar'), a.events + 1);
    expect(await count('tasks'), b.tasks);

    await service.clear();
    expect(await service.isSeeded(), isFalse);
    expect(await count('calendar'), 1);
    expect(await count('expenses'), 1);
    expect(await count('incomes'), 0);
    expect(await count('interaction_log'), 0);
    expect(await count('tasks'), 0);
    expect(await count('mood_log'), 0);
    expect(await count('goals'), 1);
    expect((await GoalsRepository().getGoal(myGoal))!['title'], '내 목표');
    // 예산은 표식이 없어 남긴다(문서화된 동작).
    expect(await count('budgets'), 3);
  });

  test('급여일 계산 — 25일 이전이면 지난달 25일', () async {
    await service.seed(now: DateTime(2026, 10, 3));
    expect(
      await count('incomes', 'date = ? AND is_recurring = 1', ['2026-09-25']),
      1,
    );
  });

  test('전시 항목 재료 — 바쁜 요일 월·화·목, 선호 요일 토, 지난주 기분이 지지난 주보다 좋다', () async {
    await service.seed(now: now);
    final ctx = await loadLifeContext(now: now);
    expect(ctx.busyWeekdays, containsAll([1, 2, 4]));
    expect(ctx.preferredWeekdays, contains(DateTime.saturday));
    expect(ctx.preferredWeekdays, isNot(contains(DateTime.monday)));

    final db = await DatabaseHelper.database;
    final monday = DateTime(2026, 9, 28); // now(9/29 화)의 이번 주 월요일
    final last = await computeWeeklyStats(
      db,
      monday.subtract(const Duration(days: 7)),
    );
    expect(last.moodCount, 7);
    expect(last.moodAvg!, greaterThan(last.moodPrevAvg!));
    expect(last.lowMoodWeekday, DateTime.monday);
    expect(last.expenseTotal, greaterThan(0));

    // 일기 시연의 '헬스 다녀왔다' 가 끝낼 습관 태스크가 남아 있다.
    expect(
      await count('tasks', "title = '헬스 가기' AND is_done = 0"),
      greaterThan(0),
    );
    // 시드 일정은 알림을 걸지 않는다(시연 도중 알림 방지).
    expect(await count('calendar', 'alarm_yn = 1'), 0);
  });

  test('반복 일정·월급이 펼쳐진 회차도 시드를 지우면 같이 사라진다', () async {
    final today = DateTime.now();
    await service.seed(now: today);
    final before = await count('calendar');
    await RecurrenceService().run();
    expect(await count('calendar'), greaterThan(before), reason: '앞으로의 회차를 펼침');
    expect(
      await count('calendar', 'memo IS NULL OR memo != ?', [
        DemoSeedService.marker,
      ]),
      0,
      reason: '펼친 회차도 시드 표식을 물려받는다',
    );
    // 이번 주 지난 요일에도 회차가 있다 — 주 뷰의 월요일 팀 회의(리허설 결함 4).
    final monday = today.subtract(Duration(days: today.weekday - 1));
    expect(
      await count('calendar', 'title = ? AND date = ?', [
        '팀 주간 회의',
        ymd(monday),
      ]),
      1,
    );
    // 월급 회차를 펼쳐도 저축 목표를 채우지 않는다(리허설 결함 2). 25일 전이면 이번 달
    // 월급이 예정 수입으로 생기고 배분은 미뤄진다(정기 수입 10-06 결정).
    expect(await count('incomes'), inInclusiveRange(3, 4));
    expect(await count('goals', "type = 'saving' AND status = 'active'"), 1);
    await service.clear();
    expect(await count('calendar'), 0);
    expect(await count('expenses'), 0);
    expect(await count('incomes'), 0);
    expect(await count('recurrence_log'), 0);
  });

  test('통신비 템플릿이 펼친 회차도 시드를 지우면 같이 사라진다', () async {
    final at = DateTime(2026, 10, 2, 10); // 3일 전 — 템플릿은 9/3, 10/3 회차를 펼친다
    await service.seed(now: at);
    await RecurrenceService().run(now: at);
    expect(
      await count('expenses', 'date = ? AND category = ?', [
        '2026-10-03',
        '통신비',
      ]),
      1,
    );
    expect(await count('recurrence_log', "kind = 'expense'"), 1);
    await service.clear();
    expect(await count('expenses'), 0);
    expect(await count('recurrence_log'), 0);
  });

  test('지우기는 입력 기록도 시드 것만 지운다', () async {
    final mine = InteractionRepository();
    await mine.logInteraction(
      inputText: '택시 12000',
      functions: const [],
      at: now.subtract(const Duration(days: 40)),
    );
    await service.seed(now: now);
    expect(await count('interaction_log'), greaterThan(1));
    await service.clear();
    expect(await count('interaction_log'), 1);
  });

  group('배운 것이 시드만으로 보인다', () {
    final ko = lookupAppLocalizations(const Locale('ko'));

    /// 평일·주말·공휴일 아침부터 저녁까지 5분마다 — 시간대 제안이 하나는 있다.
    for (final (label, at, from, to) in [
      ('평일(화)', DateTime(2026, 9, 29), 8 * 60 + 30, 19 * 60),
      ('금요일', DateTime(2026, 10, 16), 8 * 60 + 30, 19 * 60),
      ('토요일', DateTime(2026, 10, 17), 10 * 60, 18 * 60 + 30),
      ('공휴일(한글날)', DateTime(2026, 10, 9), 10 * 60, 18 * 60 + 30),
    ]) {
      test('$label 낮 시간 어느 때든 시간대 제안이 뜬다', () async {
        await service.seed(now: at.add(const Duration(hours: 7)));
        final empty = <String>[];
        for (var m = from; m <= to; m += 5) {
          final t = at.add(Duration(minutes: m));
          final found = await TimePatternLearning(
            records: const SuggestionRecords(),
            clock: () => t,
          ).suggestions();
          if (found.isEmpty) empty.add('${t.hour}:${t.minute}');
        }
        expect(empty, isEmpty);
      });
    }

    test('평일 점심에는 점심 식비 9,000원을 묻는다', () async {
      final at = DateTime(2026, 9, 29, 12, 30);
      await service.seed(now: at.subtract(const Duration(hours: 4)));
      final found = await TimePatternLearning(
        records: const SuggestionRecords(),
        clock: () => at,
      ).suggestions();
      expect(found.first.category, '식비');
      expect(found.first.merchant, isNull);
      expect(found.first.amount, 9000);
      expect(
        ko.timePatternPrompt(
          slotLabel(ko, found.first.slot),
          patternWhat(ko, found.first),
          ko.amountWon(found.first.amount),
        ),
        '평소 이 시간쯤 — 점심 식비 9,000원 기록할까요?',
      );
    });

    test('넷플릭스만 반복 등록을 묻는다(통신비·월급은 이미 반복)', () async {
      for (final at in [
        DateTime(2026, 9, 29, 10),
        DateTime(2026, 10, 2, 10),
        DateTime(2026, 10, 15, 10),
      ]) {
        await service.seed(now: at);
        await RecurrenceService().run(now: at);
        final found = await const RecurringDetectLearning().detect(now: at);
        expect(
          [for (final s in found) (s.name, s.amount, s.day)],
          [('넷플릭스', 13500, 15)],
          reason: '$at',
        );
      }
    });

    test('일정 길이 — 팀 회의 1시간, 헬스 1시간 30분', () async {
      await service.seed(now: now);
      final lengths = await const EventDurationLearning().learned();
      expect(lengths.minutesFor('팀 회의'), 60);
      expect(lengths.minutesFor('헬스'), 90);
      expect(lengths.minutesFor('주간 회의'), 60, reason: "'회의' 로 찾는다");
    });

    test("'커피 4500'은 최근 입력 맨 앞이고, 한 번 더 보내면 즐겨찾기를 묻는다", () async {
      await service.seed(now: now);
      final rows = await InteractionRepository().recent(limit: 300);
      final ranked = rankSuggestions(rows, now: now);
      expect(ranked.first.text, '커피 4500');
      expect(textFavoriteCandidate(rows, '커피 4500', now: now)?.text, '커피 4500');
    });

    test('간편 입력 — 카페 금액 버튼과 자주 쓰는 메모', () async {
      await service.seed(now: now);
      final steps = await AmountStepsLearning(
        ExpensesRepository(),
        clock: () => now,
      ).facts(ko);
      expect(
        steps.map((f) => f.text),
        contains('카페는 보통 4,500원, 금액 버튼은 +100 · +500 · +1천 · +5천'),
      );
      final memos = await MemoSuggestLearning(
        ExpensesRepository(),
        clock: () => now,
      ).facts(ko);
      expect(
        memos.map((f) => f.text),
        contains('자주 쓰는 카페: 스타벅스 · 메가커피 · 투썸플레이스'),
      );
    });
  });

  test('관람객 사이 정리처럼 다시 넣고 바로 펼쳐도 이번 주 월요일 팀 회의가 한 번 보인다', () async {
    // 설정의 넣기는 시드 뒤 바로 RecurrenceService().run() 을 부른다(10-28 맥 확인).
    final today = DateTime.now();
    final monday = today.subtract(Duration(days: today.weekday - 1));
    for (var i = 0; i < 2; i++) {
      await service.seed(now: today);
      await RecurrenceService().run();
      expect(
        await count('calendar', 'title = ? AND date = ?', [
          '팀 주간 회의',
          ymd(monday),
        ]),
        1,
        reason: '${i + 1}번째 넣기',
      );
    }
  });

  // 전시(11/26 목·11/27 금) 시간에 넣어도 누르기 입력의 재료가 시드만으로 보인다.
  for (final at in [DateTime(2026, 11, 26, 10), DateTime(2026, 11, 27, 14)]) {
    test('전시 날 $at — 자주 쓰는 기록 타일, 묶음 제안, 일정 제목 칩', () async {
      await service.seed(now: at);
      final tiles = await FrequentMoneyLearning(
        ExpensesRepository(),
      ).combos(now: at);
      expect(
        tiles.any(
          (c) => c.category == '카페' && c.note == '스타벅스' && c.amount == 4500,
        ),
        isTrue,
      );
      final bundles = await RoutinesLearning(
        ExpensesRepository(),
        clock: () => at,
      ).candidates(today: at);
      expect(bundles, isNotEmpty);
      expect(await const EventTitlesLearning().learned(), contains('팀 회의'));
    });
  }
}
