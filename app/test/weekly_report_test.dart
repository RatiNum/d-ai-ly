// 9주 주간 회고 — 기기 집계, 기본 문장, 생성·저장 흐름(서버 문장/게이트 거부/오프라인).
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/settings/app_prefs.dart';
import 'package:daily_app/features/insights/data/weekly_report.dart';
import 'package:daily_app/features/insights/data/weekly_stats.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Api extends InsightsApiService {
  _Api(this.result) : super(Dio());

  final Object? result; // record, null, 또는 던질 예외
  Map<String, dynamic>? sent;

  @override
  Future<({String summary, String? suggestion})?> report(
    Map<String, dynamic> stats,
  ) async {
    sent = stats;
    final r = result;
    if (r is Exception) throw r;
    return r as ({String summary, String? suggestion})?;
  }
}

final monday = DateTime(2026, 9, 28);

Future<void> _seed() async {
  final db = await DatabaseHelper.database;
  for (final (d, amt, cat) in [
    ('2026-09-23', 30000.0, '식비'), // 지난주
    ('2026-09-28', 12000.0, '식비'),
    ('2026-09-30', 4500.0, '카페'),
    ('2026-10-01', 20000.0, '식비'),
  ]) {
    await db.insert('expenses', {
      'amount': amt,
      'category': cat,
      'date': d,
      'created_at': '${d}T09:00:00',
    });
  }
  final gid = await db.insert('goals', {
    'title': '운동',
    'type': 'habit',
    'created_at': '2026-09-01',
  });
  for (final (d, done) in [
    ('2026-09-29', 1),
    ('2026-09-30', 0),
    ('2026-10-02', 0),
    ('2026-10-03', 0),
    ('2026-09-22', 1),
    ('2026-09-24', 1),
  ]) {
    await db.insert('tasks', {
      'goal_id': gid,
      'title': '헬스',
      'scheduled_date': d,
      'is_done': done,
    });
  }
  for (final (d, t) in [
    ('2026-09-30', '회의'),
    ('2026-09-30', '발표'),
    ('2026-09-30', '저녁'),
    ('2026-10-02', '치과'),
  ]) {
    await db.insert('calendar', {
      'title': t,
      'date': d,
      'created_at': '2026-09-01',
    });
  }
  for (final (at, level, note) in [
    ('2026-09-29T21:00:00', 4, null),
    ('2026-09-30T22:00:00', 2, '회의가 길어서 지쳤다'),
    ('2026-10-02T21:00:00', 4, null),
    ('2026-09-25T21:00:00', 5, null), // 지난주
  ]) {
    await db.insert('mood_log', {
      'mood_level': level,
      'recorded_at': at,
      'note': note,
    });
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
  });

  test('computeWeeklyStats — 이번 주와 지난주 비교값', () async {
    await _seed();
    final s = await computeWeeklyStats(await DatabaseHelper.database, monday);
    expect(s.expenseTotal, 36500);
    expect(s.expensePrev, 30000);
    expect(s.topCategories.first, ('식비', 32000.0));
    expect((s.tasksPlanned, s.tasksDone, s.completionPrev), (4, 1, 1.0));
    expect((s.eventsCount, s.busiestWeekday), (4, DateTime.wednesday));
    expect((s.moodAvg, s.moodCount, s.moodPrevAvg), (3.3, 3, 5.0));
    expect(s.lowMoodWeekday, DateTime.wednesday);
    expect(s.moodNotes, ['회의가 길어서 지쳤다']);
    expect(s.toJson()['week_end'], '2026-10-04');
  });

  test('computeWeeklyStats — 포기한 목표의 태스크는 계획한 일로 세지 않는다', () async {
    await _seed();
    final db = await DatabaseHelper.database;
    final dropped = await db.insert('goals', {
      'title': '독서',
      'type': 'habit',
      'status': 'abandoned',
      'created_at': '2026-09-01',
    });
    for (final d in ['2026-09-29', '2026-09-30', '2026-09-22']) {
      await db.insert('tasks', {
        'goal_id': dropped,
        'title': '책 읽기',
        'scheduled_date': d,
        'is_done': 0,
      });
    }
    final s = await computeWeeklyStats(db, monday);
    expect((s.tasksPlanned, s.tasksDone, s.completionPrev), (4, 1, 1.0));
  });

  test('templateReport — 바쁜 날과 기분 낮은 날이 같으면 그 요일을 제안', () async {
    await _seed();
    final s = await computeWeeklyStats(await DatabaseHelper.database, monday);
    final l = lookupAppLocalizations(const Locale('ko'));
    final r = templateReport(s, l);
    expect(r.summary, contains('36,500원'));
    expect(r.summary, contains('6,500원 더'));
    expect(r.summary, contains('4개 중 1개'));
    expect(r.summary, contains('수요일 기분이 가장 낮았어요'));
    expect(r.suggestion, '다음 주 수요일엔 일정을 하나 줄여 보세요.');
  });

  test('dueWeekStart — 일요일 18시 전엔 지난주, 이후엔 이번 주', () {
    expect(dueWeekStart(DateTime(2026, 10, 4, 17)), DateTime(2026, 9, 21));
    expect(dueWeekStart(DateTime(2026, 10, 4, 19)), monday);
    expect(dueWeekStart(DateTime(2026, 10, 6, 9)), monday);
  });

  test('runIfDue — 서버 문장 저장, 동의 없으면 메모는 빼고, 알림 1회, 두 번째는 건너뜀', () async {
    await _seed();
    final api = _Api((
      summary: '수요일에 일정이 몰린 날 기분도 낮았어요.',
      suggestion: '수요일을 가볍게.',
    ));
    final notes = <String>[];
    final svc = WeeklyReportService(
      api: api,
      notify: (m) async => notes.add(m),
    );
    final r = await svc.runIfDue(now: DateTime(2026, 10, 5, 9));
    expect(r!.source, 'llm');
    expect(r.isFinal, isTrue);
    expect(api.sent!['mood_notes'], isEmpty, reason: '서버 동기화 동의 기본 off');
    expect(api.sent!['tasks_done'], 1);
    expect(notes, hasLength(1));
    expect((await WeeklyReportStore().get(monday))!.summary, startsWith('수요일'));

    expect(await svc.runIfDue(now: DateTime(2026, 10, 6, 9)), isNull);
    expect(notes, hasLength(1));
  });

  test('주중에 지금까지 보기를 눌렀어도 주가 끝나면 완성 알림을 보낸다', () async {
    await _seed();
    final notes = <String>[];
    final svc = WeeklyReportService(
      api: _Api(null),
      notify: (m) async => notes.add(m),
    );
    // 일요일 낮 '이번 주 지금까지 보기' — 아직 끝나지 않은 주의 리포트가 저장된다.
    final partial = await svc.generate(monday, now: DateTime(2026, 10, 4, 12));
    expect(partial!.isFinal, isFalse);

    await svc.runIfDue(now: DateTime(2026, 10, 4, 19));
    expect(notes, hasLength(1));
    await svc.runIfDue(now: DateTime(2026, 10, 5, 9));
    expect(notes, hasLength(1));
  });

  test('동의하면 기분 메모도 같이 보낸다', () async {
    await _seed();
    await AppPrefs().setInsightsServerSync(true);
    final api = _Api(null);
    await WeeklyReportService(
      api: api,
      notify: (_) async {},
    ).generate(monday, now: DateTime(2026, 10, 5));
    expect(api.sent!['mood_notes'], ['회의가 길어서 지쳤다']);
  });

  test('게이트 거부(null)는 기본 문장으로 확정, 오프라인은 다음 점검에서 다시', () async {
    await _seed();
    final gated = await WeeklyReportService(
      api: _Api(null),
      notify: (_) async {},
    ).generate(monday, now: DateTime(2026, 10, 5));
    expect(
      (gated!.source, gated.summary, gated.isFinal),
      ('template', null, true),
    );

    final offline = await WeeklyReportService(
      api: _Api(DioException(requestOptions: RequestOptions())),
      notify: (_) async {},
    ).generate(monday, now: DateTime(2026, 10, 5));
    expect(offline!.isFinal, isFalse);
    expect(
      (await WeeklyReportStore().all()),
      hasLength(1),
      reason: '같은 주는 덮어쓴다',
    );
  });

  test('기록 없는 주는 만들지 않는다', () async {
    final r = await WeeklyReportService(
      api: _Api(null),
      notify: (_) async {},
    ).generate(monday, now: DateTime(2026, 10, 5));
    expect(r, isNull);
  });

  test('영어 설정이면 서버를 부르지 않는다', () async {
    await _seed();
    await AppPrefs().setLanguageChoice('en');
    final api = _Api(null);
    await WeeklyReportService(
      api: api,
      notify: (_) async {},
    ).generate(monday, now: DateTime(2026, 10, 5));
    expect(api.sent, isNull);
  });
}
