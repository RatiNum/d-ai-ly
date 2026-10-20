// 시간대 예측 — 평소 이 시간쯤 기록하던 지출을 그 시간에 먼저 묻는 규칙.
//
// 같은 분류·사용처를 같은 종류의 날 지금 ±45분 안에 서로 다른 날 세 번 기록했으면
// 패턴이다. 오늘 이미 적었거나, 오늘 숨겼거나, 연달아 세 번 숨겨 쉬는 중이면 묻지 않는다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/suggestions/data/suggestion_records.dart';
import 'package:daily_app/features/suggestions/data/time_patterns.dart';
import 'package:daily_app/l10n/app_localizations_en.dart';
import 'package:daily_app/l10n/app_localizations_ko.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// 2026-10-20 화요일 12:30.
final _now = DateTime(2026, 10, 20, 12, 30);

PatternRecord _rec(
  DateTime at, {
  String? category = '식비',
  String? merchant,
  int amount = 9000,
  String? date,
}) => PatternRecord(
  category: category,
  merchant: merchant,
  amount: amount,
  date:
      date ??
      '${at.year}-${at.month.toString().padLeft(2, '0')}-'
          '${at.day.toString().padLeft(2, '0')}',
  createdAt: at,
);

/// [day]일 [h]:[m] 의 10월 기록.
DateTime _oct(int day, int h, int m) => DateTime(2026, 10, day, h, m);

class _Records extends SuggestionRecords {
  _Records(this.rows);

  final List<PatternRecord> rows;

  @override
  Future<List<PatternRecord>> expensesCreatedSince(DateTime from) async => [
    for (final r in rows)
      if (!r.createdAt.isBefore(from)) r,
  ];
}

void main() {
  final ko = AppLocalizationsKo();

  group('패턴 찾기', () {
    test('평일 점심 ±45분 안에 서로 다른 날 세 번이면 패턴 — 금액은 가장 자주 쓴 것', () {
      final rows = [
        _rec(_oct(13, 12, 10), amount: 9000),
        _rec(_oct(14, 12, 40), amount: 8000),
        _rec(_oct(15, 13, 05), amount: 9000),
      ];
      final out = suggestTimePatterns(rows, now: _now);
      expect(out, hasLength(1));
      expect(out.single.category, '식비');
      expect(out.single.amount, 9000);
      expect(out.single.days, 3);
      expect(out.single.dayKind, DayKind.weekday);
      expect(out.single.slot, DaySlot.lunch);
      expect(minuteGap(out.single.minute, 12 * 60 + 40), lessThanOrEqualTo(5));
    });

    test('두 날뿐이거나 같은 날 세 번이면 패턴이 아니다', () {
      expect(
        suggestTimePatterns([
          _rec(_oct(13, 12, 30)),
          _rec(_oct(14, 12, 30)),
        ], now: _now),
        isEmpty,
      );
      expect(
        suggestTimePatterns([
          _rec(_oct(13, 12, 0)),
          _rec(_oct(13, 12, 30)),
          _rec(_oct(13, 13, 0)),
        ], now: _now),
        isEmpty,
      );
    });

    test('지금 ±45분 밖의 기록은 세지 않는다', () {
      final rows = [
        _rec(_oct(13, 12, 30)),
        _rec(_oct(14, 12, 30)),
        _rec(_oct(15, 13, 20)), // 50분 뒤
      ];
      expect(suggestTimePatterns(rows, now: _now), isEmpty);
      expect(
        suggestTimePatterns(rows, now: _oct(20, 12, 40)),
        hasLength(1),
        reason: '12:40 에는 세 날 모두 ±45분 안',
      );
    });

    test('주말 기록은 평일 패턴이 아니고, 공휴일(한글날)은 주말과 같은 날로 센다', () {
      final weekend = [
        _rec(_oct(10, 12, 30)), // 토
        _rec(_oct(11, 12, 30)), // 일
        _rec(_oct(9, 12, 30)), // 금 · 한글날
      ];
      expect(suggestTimePatterns(weekend, now: _now), isEmpty);
      final sunday = _oct(18, 12, 30);
      final out = suggestTimePatterns(weekend, now: sunday);
      expect(out.single.dayKind, DayKind.weekend);
      expect(out.single.days, 3);
    });

    test('사용처가 다르면 다른 패턴, 사용처가 없으면 없는 것끼리', () {
      final rows = [
        _rec(_oct(13, 12, 30), merchant: '김밥천국'),
        _rec(_oct(14, 12, 30), merchant: '김밥 천국'),
        _rec(_oct(15, 12, 30), merchant: '김밥천국'),
        _rec(_oct(13, 12, 35)),
        _rec(_oct(16, 12, 35), merchant: '서브웨이'),
      ];
      final out = suggestTimePatterns(rows, now: _now);
      expect(out.single.merchant, '김밥천국', reason: '띄어쓰기만 다른 사용처는 하나');
    });

    test('4주 전보다 오래된 기록, 초기화 전 기록, 밀린 기록은 세지 않는다', () {
      final old = [
        _rec(_oct(13, 12, 30)),
        _rec(_oct(14, 12, 30)),
        _rec(DateTime(2026, 9, 21, 12, 30)), // 29일 전
      ];
      expect(suggestTimePatterns(old, now: _now), isEmpty);

      final rows = [
        _rec(_oct(13, 12, 30)),
        _rec(_oct(14, 12, 30)),
        _rec(_oct(15, 12, 30)),
      ];
      expect(
        suggestTimePatterns(rows, now: _now, since: _oct(14, 0, 0)),
        isEmpty,
      );

      final late = [
        _rec(_oct(13, 12, 30)),
        _rec(_oct(14, 12, 30)),
        _rec(_oct(15, 12, 30), date: '2026-10-14'), // 어제 쓴 것을 오늘 적음
      ];
      expect(suggestTimePatterns(late, now: _now), isEmpty);
    });

    test('자정을 넘는 시간대도 고리로 잰다', () {
      final rows = [
        _rec(_oct(13, 23, 50), category: '편의점'),
        _rec(_oct(15, 0, 10), category: '편의점'),
        _rec(_oct(16, 0, 20), category: '편의점'),
      ];
      final out = suggestTimePatterns(rows, now: _oct(20, 0, 5));
      expect(out.single.category, '편의점');
      expect(out.single.slot, DaySlot.night);
    });

    test('보통 금액 — 두 번 이상 쓴 금액 중 가장 많이(같으면 최근), 없으면 가운데 값', () {
      expect(typicalAmount([9000, 8000, 9000]), 9000);
      expect(typicalAmount([8000, 9000, 9000, 8000]), 8000);
      expect(typicalAmount([4500, 5000, 4800]), 4800);
      expect(typicalAmount([4500, 5000, 4800, 6000]), 4800);
    });

    test('최대 두 개, 같은 분류는 하나만', () {
      final rows = [
        for (final d in [13, 14, 15, 16]) _rec(_oct(d, 12, 30)),
        for (final d in [13, 14, 15]) _rec(_oct(d, 12, 20), category: '카페'),
        for (final d in [13, 14, 15]) _rec(_oct(d, 12, 40), category: '간식'),
        for (final d in [13, 14, 15]) _rec(_oct(d, 12, 30), merchant: '서브웨이'),
      ];
      final out = suggestTimePatterns(rows, now: _now);
      expect(out, hasLength(2));
      expect(out.first.category, '식비');
      expect(out.first.merchant, isNull, reason: '네 날 > 세 날');
      expect(out.map((p) => p.category).toSet(), hasLength(2));
    });
  });

  group('오늘 이미 적었으면 묻지 않는다', () {
    final history = [
      _rec(_oct(13, 12, 30)),
      _rec(_oct(14, 12, 30)),
      _rec(_oct(15, 12, 30)),
    ];

    test('오늘 이 시간대에 같은 분류를 적었으면 사용처가 달라도 내려간다', () {
      final out = suggestTimePatterns([
        ...history,
        _rec(_oct(20, 11, 50), merchant: '서브웨이', amount: 7000),
      ], now: _now);
      expect(out, isEmpty);
    });

    test('12시에 적고 12시 50분에 다시 묻지 않는다(지금 ±90분)', () {
      expect(
        suggestTimePatterns([
          ...history,
          _rec(_oct(20, 12, 0)),
        ], now: _oct(20, 12, 50)),
        isEmpty,
      );
    });

    test('다른 분류, 아침에 적은 같은 분류, 어제 몫을 오늘 적은 것은 막지 않는다', () {
      for (final r in [
        _rec(_oct(20, 12, 20), category: '카페'),
        _rec(_oct(20, 9, 0)),
        _rec(_oct(20, 12, 20), date: '2026-10-19'),
      ]) {
        expect(
          suggestTimePatterns([...history, r], now: _now),
          hasLength(1),
          reason: '$r',
        );
      }
    });
  });

  group('오늘은 아니에요', () {
    final key = TimePattern(
      category: '식비',
      merchant: null,
      amount: 9000,
      dayKind: DayKind.weekday,
      minute: 750,
      days: 3,
      count: 3,
    ).key;
    final history = [
      _rec(_oct(13, 12, 30)),
      _rec(_oct(14, 12, 30)),
      _rec(_oct(15, 12, 30)),
    ];

    setUp(() => SharedPreferences.setMockInitialValues({}));

    test('오늘만 숨기고 내일은 다시 묻는다', () async {
      const store = TimePatternStore();
      expect(await store.dismiss(key, DateTime(2026, 10, 20)), isFalse);
      final d = await store.dismissals();
      expect(suggestTimePatterns(history, now: _now, dismissals: d), isEmpty);
      final tomorrow = DateTime(2026, 10, 21, 12, 30);
      expect(
        suggestTimePatterns(history, now: tomorrow, dismissals: d),
        hasLength(1),
      );
    });

    test('연달아 세 번 숨기면 14일 쉬고, 그 뒤 다시 묻는다', () async {
      const store = TimePatternStore();
      expect(await store.dismiss(key, DateTime(2026, 10, 20)), isFalse);
      expect(await store.dismiss(key, DateTime(2026, 10, 21)), isFalse);
      expect(await store.dismiss(key, DateTime(2026, 10, 22)), isTrue);
      final d = await store.dismissals();
      expect(d[key]!.suppresses('2026-11-04'), isTrue);
      expect(d[key]!.suppresses('2026-11-05'), isFalse);
    });

    test('[기록]하면 연달아 센 것이 처음부터다', () async {
      const store = TimePatternStore();
      await store.dismiss(key, DateTime(2026, 10, 20));
      await store.dismiss(key, DateTime(2026, 10, 21));
      await store.accepted(key);
      expect(await store.dismiss(key, DateTime(2026, 10, 22)), isFalse);
      expect((await store.dismissals())[key]!.streak, 1);
    });
  });

  group('학습(LearningSource time_patterns)', () {
    final rows = [
      for (final d in [13, 14, 15]) _rec(_oct(d, 12, 30)),
      for (final d in [13, 14, 15, 16])
        _rec(_oct(d, 8, 25), category: '카페', merchant: '스타벅스', amount: 4500),
      for (final d in [10, 11, 18])
        _rec(_oct(d, 19, 0), category: '배달', amount: 23000),
    ];

    setUp(() => SharedPreferences.setMockInitialValues({}));

    TimePatternLearning learning({List<PatternRecord>? data}) =>
        TimePatternLearning(records: _Records(data ?? rows), clock: () => _now);

    test('배운 것은 평일·주말의 하루 전체에서, 진짜 숫자로 보여 준다', () async {
      final facts = await learning().facts(ko);
      expect(facts.map((f) => f.text), [
        '평일 오전 8시 반쯤 카페 · 스타벅스 4,500원',
        '평일 12시 반쯤 식비 9,000원',
        '주말 오후 7시쯤 배달 23,000원',
      ]);
      final en = await learning().facts(AppLocalizationsEn());
      expect(en.first.text, 'Weekdays around 8:30 AM: 카페 · 스타벅스 ₩4,500');
    });

    test('날마다 조금씩 다른 시각은 한 줄로, 줄 수가 넘치면 뚜렷한 것부터', () async {
      // 평일 커피를 8시 20분~9시 55분에 흩어 적었다(두 무리로 보이는 시각).
      final coffee = [
        for (final (d, h, m) in [
          (5, 8, 20),
          (6, 8, 35),
          (7, 8, 40),
          (8, 9, 40),
          (9, 9, 55),
          (12, 9, 50),
        ])
          _rec(_oct(d, h, m), category: '카페', merchant: '스타벅스', amount: 4500),
      ];
      var facts = await learning(data: coffee).facts(ko);
      expect(facts, hasLength(1));

      // 평일 분류 열한 가지(한 시간씩 떨어진) + 주말 하나 — 주말이 가장 뚜렷하면
      // 순서(평일 먼저) 때문에 잘리지 않는다.
      final many = [
        for (var i = 0; i <= TimePatternRules.maxFacts; i++)
          for (final d in [13, 14, 15])
            _rec(_oct(d, 6 + i, 0), category: '분류$i', amount: 1000),
        for (final d in [10, 11, 17, 18])
          _rec(_oct(d, 15, 0), category: '배달', amount: 23000),
      ];
      facts = await learning(data: many).facts(ko);
      expect(facts, hasLength(TimePatternRules.maxFacts));
      expect(facts.last.text, '주말 오후 3시쯤 배달 23,000원');
    });

    test('끄면 제안이 없고, 켜면 돌아온다', () async {
      final s = learning();
      expect(await s.suggestions(), hasLength(1));
      await s.setEnabled(false);
      expect(await s.suggestions(), isEmpty);
      await s.setEnabled(true);
      expect(await s.suggestions(), hasLength(1));
    });

    test('초기화는 그 시각부터 다시 배우고 숨기기·쉬기도 지운다', () async {
      final s = learning();
      final key = (await s.suggestions()).single.key;
      await s.store.dismiss(key, DateTime(2026, 10, 1));
      var changed = 0;
      final watched = TimePatternLearning(
        records: _Records(rows),
        clock: () => _now,
        onChanged: () => changed++,
      );
      await watched.reset();
      expect(await s.store.dismissals(), isEmpty);
      expect(
        await LearningPrefs.since(TimePatternLearning.sourceId),
        isNotNull,
      );
      expect(await watched.facts(ko), isEmpty, reason: '초기화 뒤 기록이 없다');
      expect(changed, 1);
    });
  });

  test('시각 문구 — 10분 단위, 반·정오·자정', () {
    expect(patternTimeLabel(ko, 12 * 60 + 28), '12시 반');
    expect(patternTimeLabel(ko, 8 * 60), '오전 8시');
    expect(patternTimeLabel(ko, 19 * 60 + 12), '오후 7시 10분');
    expect(patternTimeLabel(ko, 3), '밤 12시');
  });

  group('기기 기록 읽기', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });
    setUp(() => DatabaseHelper.resetForTest());

    test('정기 지출과 기록 시각이 없는 행은 빼고, 기기 시간으로 읽는다', () async {
      final db = await DatabaseHelper.database;
      Future<void> add(Map<String, Object?> row) => db.insert('expenses', {
        'amount': 9000,
        'category': '식비',
        'date': '2026-10-13',
        ...row,
      });
      await add({
        'merchant': ' 김밥천국 ',
        'created_at': '2026-10-13T12:30:00.000',
      });
      await add({'created_at': '2026-10-13T12:31:00.000', 'is_recurring': 1});
      await add({
        'created_at': '2026-10-13T12:32:00.000',
        'source': 'recurring',
      });
      await add({'created_at': null});
      await add({'created_at': '2026-09-01T12:30:00.000'});
      final rows = await const SuggestionRecords().expensesCreatedSince(
        DateTime(2026, 9, 22),
      );
      expect(rows, hasLength(1));
      expect(rows.single.merchant, '김밥천국');
      expect(rows.single.createdAt, DateTime(2026, 10, 13, 12, 30));
    });
  });
}
