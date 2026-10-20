// 정기 지출·수입 등록 — 실제 SQLite(인메모리)로 템플릿 전환·이번 달 중복 없음·되돌리기.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/recurrence/recurrence_service.dart';
import 'package:daily_app/features/recurrence/recurring_learning.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  final today = DateTime(2026, 10, 20);
  final learning = RecurringDetectLearning(
    clock: () => DateTime(2026, 10, 20, 12),
  );

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
  });

  Future<int> expense(
    String date,
    num amount, {
    String category = '구독',
    String? merchant = '넷플릭스',
    String? createdAt,
  }) async => (await DatabaseHelper.database).insert('expenses', {
    'amount': amount,
    'category': category,
    'merchant': merchant,
    'date': date,
    'source': 'manual',
    'is_recurring': 0,
    'created_at': createdAt ?? '${date}T09:00:00',
  });

  Future<List<Map<String, Object?>>> rows(
    String table, [
    String? where,
  ]) async => (await DatabaseHelper.database).query(
    table,
    where: where,
    orderBy: table == 'recurrence_log' ? null : 'date, id',
  );

  Future<void> expandAt(DateTime now) => RecurrenceService().run(now: now);

  test('이번 달 회차가 있으면 그 행이 템플릿이 되고, 이번 달 몫이 두 번 잡히지 않는다', () async {
    await expense('2026-08-15', 13500);
    await expense('2026-09-14', 13500);
    final oct = await expense('2026-10-15', 13500);

    final s = (await learning.detect(now: today)).single;
    expect(s.latestId, oct);
    expect(s.day, 15);
    final done = await learning.register(s, expand: () => expandAt(today));
    expect(done, isNotNull);

    final october = await rows('expenses', "date LIKE '2026-10%'");
    expect(october, hasLength(1), reason: '새 행을 만들지 않는다');
    expect(october.single['is_recurring'], 1);
    expect(october.single['recur_day'], 15);
    expect(await learning.detect(now: today), isEmpty, reason: '이미 반복');

    await expandAt(DateTime(2026, 11, 2));
    final november = await rows('expenses', "date LIKE '2026-11%'");
    expect(november.single['date'], '2026-11-15');
    expect(november.single['source'], 'recurring');
  });

  test('지난달까지의 반복은 등록하면 이번 달 회차가 생기고, 되돌리면 그 회차만 지우고 원래대로', () async {
    await expense('2026-07-15', 13500);
    await expense('2026-08-15', 13500);
    final sep = await expense('2026-09-15', 13500);
    // 다른 사용처지만 같은 날·분류·금액 — 펼치기는 이 행을 보고 원장만 채운다.
    final disney = await expense('2026-10-15', 13500, merchant: '디즈니');

    final s = (await learning.detect(now: today)).single;
    expect(s.latestId, sep);
    final done = (await learning.register(s, expand: () => expandAt(today)))!;
    expect(
      (await rows('expenses', "date = '2026-10-15'")).map((r) => r['id']),
      [disney],
      reason: '같은 날·분류·금액 행이 있으면 펼치기가 새로 넣지 않는다',
    );

    await learning.undo(done);
    expect(await rows('expenses'), hasLength(4), reason: '등록 전 행은 지우지 않는다');
    final template = (await rows('expenses', 'id = $sep')).single;
    expect(template['is_recurring'], 0);
    expect(template['recur_day'], isNull);
    expect(
      await rows('recurrence_log', 'template_id = $sep'),
      isEmpty,
      reason: '원장도 비워 다시 등록하면 처음처럼 펼친다',
    );
    expect(await learning.detect(now: today), hasLength(1), reason: '다시 묻는다');
  });

  test('되돌리기는 등록이 펼친 이번 달 회차를 지운다', () async {
    await expense('2026-07-15', 13500);
    await expense('2026-08-15', 13500);
    final sep = await expense('2026-09-15', 13500);

    final s = (await learning.detect(now: today)).single;
    final done = (await learning.register(s, expand: () => expandAt(today)))!;
    final made = await rows('expenses', "date = '2026-10-15'");
    expect(made.single['source'], 'recurring');

    await learning.undo(done);
    expect(await rows('expenses', "date = '2026-10-15'"), isEmpty);
    expect((await rows('expenses', 'id = $sep')).single['is_recurring'], 0);
  });

  test('월급은 두 달이면 묻고, 등록·되돌리기는 배분 대기 원장까지 정리한다', () async {
    final db = await DatabaseHelper.database;
    for (final d in ['2026-08-25', '2026-09-25']) {
      await db.insert('incomes', {
        'amount': 3000000,
        'category': '월급',
        'date': d,
        'is_recurring': 0,
        'created_at': '${d}T09:00:00',
      });
    }
    final s = (await learning.detect(now: today)).single;
    expect(s.income, isTrue);
    expect(s.day, 25);
    final done = (await learning.register(s, expand: () => expandAt(today)))!;
    expect(
      (await rows('incomes', "date = '2026-10-25'")).single['amount'],
      3000000,
    );
    expect(
      await rows('recurrence_log', "kind = 'income_alloc_pending'"),
      hasLength(1),
    );

    await learning.undo(done);
    expect(await rows('incomes', "date = '2026-10-25'"), isEmpty);
    expect(await rows('recurrence_log'), isEmpty);
  });

  test('정기 템플릿이 펼친 지출 회차는 반복의 근거로 보지 않는다(템플릿을 지운 뒤에도)', () async {
    final db = await DatabaseHelper.database;
    for (final d in ['2026-08-15', '2026-09-15', '2026-10-15']) {
      await db.insert('expenses', {
        'amount': 13500,
        'category': '구독',
        'merchant': '넷플릭스',
        'date': d,
        'source': 'recurring',
        'is_recurring': 0,
        'created_at': '${d}T09:00:00',
      });
    }
    expect(await learning.detect(now: today), isEmpty);
  });

  test('학습을 끄면 아무것도 묻지 않는다', () async {
    await expense('2026-08-15', 13500);
    await expense('2026-09-15', 13500);
    await expense('2026-10-15', 13500);
    await learning.setEnabled(false);
    expect(await learning.detect(now: today), isEmpty);
    await learning.setEnabled(true);
    expect(await learning.detect(now: today), hasLength(1));
  });

  test('초기화한 뒤에 넣은 기록만 보고, 초기화는 거절한 반복도 지운다', () async {
    await expense('2026-08-15', 13500, createdAt: '2026-08-15T09:00:00');
    await expense('2026-09-15', 13500, createdAt: '2026-09-15T09:00:00');
    await expense('2026-10-15', 13500, createdAt: '2026-10-15T09:00:00');
    await LearningPrefs.markReset(
      RecurringDetectLearning.sourceId,
      now: DateTime(2026, 9, 1),
    );
    expect(await learning.detect(now: today), isEmpty, reason: '8월 기록은 안 본다');
    await LearningPrefs.markReset(
      RecurringDetectLearning.sourceId,
      now: DateTime(2026, 8, 1),
    );
    final s = (await learning.detect(now: today)).single;

    await learning.dismiss(s);
    expect(await learning.detect(now: today), isEmpty);
    await learning.reset();
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getStringList('learning.recurring_detect.dismissed'), isNull);
  });

  test('배운 것: 등록한 반복과 물어보는 중인 반복', () async {
    await expense('2026-08-15', 13500);
    await expense('2026-09-15', 13500);
    await expense('2026-10-15', 13500);
    for (final d in ['2026-08-03', '2026-09-03', '2026-10-03']) {
      await expense(d, 55000, category: '통신', merchant: null);
    }
    final l = lookupAppLocalizations(const Locale('ko'));
    final found = await learning.detect(now: today);
    final netflix = found.firstWhere((s) => s.name == '넷플릭스');
    await learning.register(netflix, expand: () => expandAt(today));

    final facts = (await learning.facts(l)).map((f) => f.text).toList();
    expect(facts, contains('매달 15일 넷플릭스 13,500원 (등록함)'));
    expect(facts, contains('매달 3일쯤 통신 55,000원 (물어보는 중)'));
  });
}
