// 쓸수록 맞춰지는 간편 입력 — 기기 안 지출·수입 기록에서 배운 첫 줄 순서.
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/core/settings/app_prefs.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/quick_amount_steps.dart';
import 'package:daily_app/features/expenses/data/quick_learning.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/features/expenses/data/quick_order.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// quickHistory 만 흉내 내는 저장소 — 행은 DB 와 같은 모양(category·note·amount·date·created_at).
class _History extends ExpensesRepository {
  final expenses = <Map<String, Object?>>[];
  final incomes = <Map<String, Object?>>[];

  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async => [
    for (final r in income ? incomes : expenses)
      if ((r['date'] as String).compareTo(since) >= 0) r,
  ];
}

/// [at] 에 기록한 행. [date] 를 주지 않으면 기록한 날에 쓴 것.
Map<String, Object?> _row(
  String? category,
  int amount,
  DateTime at, {
  String? note,
  String? date,
}) => {
  'category': category,
  'note': note,
  'amount': amount.toDouble(),
  'date': date ?? ymd(at),
  'created_at': at.toIso8601String(),
};

/// 2026-10-19 은 월요일.
final _monday0810 = DateTime(2026, 10, 19, 8, 10);

/// [weeksAgo] 주 전 [weekday](월=1) [h]:[m].
DateTime _ago(int weeksAgo, int weekday, int h, [int m = 0]) =>
    DateTime(2026, 10, 19 - weeksAgo * 7 + (weekday - DateTime.monday), h, m);

List<QuickRecord> _records(List<Map<String, Object?>> rows) => [
  for (final r in rows) ?quickRecordFromRow(QuickMoneyKind.expense, r),
];

List<String> _names(List<QuickCategory> list) => [
  for (final c in list) c.name ?? 'other',
];

final _visible = resolveVisible(QuickMoneyKind.expense, null);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('분류 자동 정렬 — 점수와 첫 줄', () {
    test('지금 앞뒤 2시간·같은 종류의 날에 자주 적은 분류가 첫 줄 맨 앞에 온다', () {
      final scores = quickOrderScores(
        _records([
          _row('카페', 4500, _ago(1, 1, 7, 50)),
          _row('카페', 4500, _ago(2, 3, 8, 30)),
          _row('카페', 4800, _ago(3, 5, 9, 40)),
          // 점심 식비는 지금(8:10)과 멀다.
          for (var w = 1; w <= 5; w++) _row('식비', 9000, _ago(w, 2, 12, 30)),
          // 주말 아침 간식은 평일 아침에 세지 않는다.
          for (var w = 1; w <= 3; w++) _row('간식', 3000, _ago(w, 6, 8)),
        ]),
        _monday0810,
      );
      expect(scores.keys, ['cafe']);
      expect(scores['cafe'], closeTo(3 + 0.1 * 3, 1e-9));
      expect(_names(orderFirstRow(_visible, scores)).take(5), [
        '카페',
        '식비',
        '간식',
        '배달',
        '편의점',
      ]);
    });

    test('한 번뿐인 기록, 2시간 밖, 8주보다 오래된 기록, 몰아 적은 기록은 옮기지 않는다', () {
      final scores = quickOrderScores(
        _records([
          _row('배달', 9000, _ago(1, 1, 8)), // 한 번뿐
          _row('간식', 3000, _ago(1, 2, 10, 20)), // 2시간 10분 밖
          _row('간식', 3000, _ago(2, 2, 6, 0)), // 2시간 10분 밖
          _row('편의점', 2000, _ago(9, 1, 8)), // 9주 전
          _row('편의점', 2000, _ago(10, 2, 8)),
          // 전날 쓴 것을 다음 날 아침에 몰아 적었다 — 기록 시각에 뜻이 없다.
          for (var w = 1; w <= 2; w++)
            _row(
              '장보기',
              30000,
              _ago(w, 1, 8),
              date: ymd(_ago(w, 1, 0).subtract(const Duration(days: 1))),
            ),
        ]),
        _monday0810,
      );
      expect(scores, isEmpty);
      expect(orderFirstRow(_visible, scores), same(_visible));
    });

    test('자정을 넘어 잰다 — 23:30 에 열면 0:40 기록도 지금 시간쯤이다', () {
      final now = DateTime(2026, 10, 20, 23, 30); // 화요일 밤
      final scores = quickOrderScores(
        _records([
          _row('배달', 15000, DateTime(2026, 10, 14, 0, 40)), // 수 0:40
          _row('배달', 15000, DateTime(2026, 10, 15, 22, 0)), // 목 22:00
        ]),
        now,
      );
      expect(scores.keys, ['delivery']);
    });

    test('첫 줄 밖 분류는 끌어올리지 않고, 둘째 줄부터는 손으로 둔 순서 그대로다', () {
      final scores = quickOrderScores(
        _records([
          for (var w = 1; w <= 4; w++) _row('교통', 1550, _ago(w, 1, 8)),
          for (var w = 1; w <= 2; w++) _row('배달', 9000, _ago(w, 2, 8)),
        ]),
        _monday0810,
      );
      expect(scores.keys, unorderedEquals(['transit', 'delivery']));
      final ordered = _names(orderFirstRow(_visible, scores));
      expect(ordered.take(4), ['배달', '식비', '카페', '간식']);
      expect(ordered.skip(4), _names(_visible).skip(4));
    });

    test('점수가 같으면 손으로 둔 순서, 전체 빈도는 작은 무게로 더한다', () {
      List<String> firstRow(List<Map<String, Object?>> rows) => _names(
        orderFirstRow(_visible, quickOrderScores(_records(rows), _monday0810)),
      ).take(4).toList();

      // 간식·카페 모두 지금 시간쯤 2번 — 손으로 둔 순서(카페가 앞).
      final tie = [
        for (var w = 1; w <= 2; w++) _row('간식', 3000, _ago(w, 1, 8)),
        for (var w = 1; w <= 2; w++) _row('카페', 4500, _ago(w, 2, 8)),
      ];
      expect(firstRow(tie), ['카페', '간식', '식비', '배달']);

      // 지금 시간쯤은 카페 3번·간식 2번이어도, 간식을 다른 시간에 훨씬 자주 쓰면 간식이 앞.
      final often = [
        for (var w = 1; w <= 3; w++) _row('카페', 4500, _ago(w, 2, 8)),
        for (var w = 1; w <= 2; w++) _row('간식', 3000, _ago(w, 1, 8)),
        for (var d = 0; d < 18; d++)
          _row('간식', 3000, DateTime(2026, 10, 1 + d, 16)),
      ];
      expect(firstRow(often).take(2), ['간식', '카페']);
      // 다른 시간 기록이 적으면 지금 시간쯤 횟수가 이긴다.
      expect(firstRow(often.take(5).toList()).take(2), ['카페', '간식']);
    });
  });

  group('분류 자동 정렬 — 학습(quick_order)', () {
    late _History repo;
    late QuickOrderLearning learning;

    setUp(() {
      repo = _History();
      learning = QuickOrderLearning(repo, AppPrefs(), clock: () => _monday0810);
    });

    Future<Map<String, double>> scores() async => learning.scores(
      await loadQuickRecords(repo, QuickMoneyKind.expense, now: _monday0810),
      _monday0810,
    );

    test('끄면 점수가 없어 손으로 둔 순서 그대로다', () async {
      repo.expenses.addAll([
        for (var w = 1; w <= 3; w++) _row('카페', 4500, _ago(w, 1, 8)),
      ]);
      expect((await scores()).keys, ['cafe']);
      await learning.setEnabled(false);
      expect(await scores(), isEmpty);
      expect(await LearningPrefs.enabled('quick_order'), isFalse);
    });

    test('초기화한 뒤에 기록한 것만 센다', () async {
      repo.expenses.addAll([
        for (var w = 2; w <= 4; w++) _row('카페', 4500, _ago(w, 1, 8)),
        for (var w = 0; w <= 1; w++) _row('간식', 3000, _ago(w, 1, 8, 5)),
      ]);
      expect((await scores()).keys, unorderedEquals(['cafe', 'snack']));
      await LearningPrefs.markReset('quick_order', now: _ago(1, 1, 0));
      expect((await scores()).keys, ['snack']);
    });

    test('배운 것: 시간대마다 첫 줄 맨 앞 분류를 해요체로 보여 준다', () async {
      repo.expenses.addAll([
        for (var w = 1; w <= 3; w++) _row('카페', 4500, _ago(w, 2, 8)),
        for (var w = 1; w <= 3; w++) _row('식비', 9000, _ago(w, 3, 14)),
        for (var w = 1; w <= 2; w++) _row('배달', 18000, _ago(w, 6, 19)),
      ]);
      final ko = lookupAppLocalizations(const Locale('ko'));
      final facts = await learning.facts(ko);
      expect(
        [for (final f in facts) f.text],
        ['평일 아침에는 카페, 점심·오후에는 식비를 첫 줄 앞에 둬요', '주말 저녁에는 배달을 첫 줄 앞에 둬요'],
      );
      final en = lookupAppLocalizations(const Locale('en'));
      expect(
        (await learning.facts(en)).first.text,
        'On weekdays: 카페 in mornings, 식비 in lunchtime·afternoons first in '
        'the top row',
      );
      expect(learning.title(ko), '간편 입력 분류 순서');
    });

    test('배운 게 없으면 빈 목록', () async {
      expect(
        await learning.facts(lookupAppLocalizations(const Locale('ko'))),
        isEmpty,
      );
    });
  });

  group('금액 버튼 — 사다리 규칙', () {
    test('보통 금액보다 큰 첫 사다리 값이 가장 큰 버튼, 그 아래 세 칸을 잇는다', () {
      expect(stepsForMedian(4500), [100, 500, 1000, 5000]);
      expect(stepsForMedian(32000), [1000, 5000, 10000, 50000]);
      expect(stepsForMedian(9000), [500, 1000, 5000, 10000]);
      expect(stepsForMedian(1550), [100, 500, 1000, 5000]);
      expect(stepsForMedian(65000), [5000, 10000, 50000, 100000]);
      expect(stepsForMedian(700000), [50000, 100000, 500000, 1000000]);
      // 사다리 값과 같으면 그 값이 셋째 버튼(한 번에 맞춘다).
      expect(stepsForMedian(5000), [500, 1000, 5000, 10000]);
      expect(stepsForMedian(10000), [1000, 5000, 10000, 50000]);
    });

    test('아래 끝은 10원부터, 100만 이상은 만 원 단위까지 맞추는 버튼', () {
      expect(stepsForMedian(300), [10, 100, 500, 1000]);
      expect(stepsForMedian(10), [10, 100, 500, 1000]);
      expect(stepsForMedian(3200000), [10000, 100000, 500000, 1000000]);
      expect(stepsForMedian(1000000), [10000, 100000, 500000, 1000000]);
    });

    test('보통 금액은 셋째·넷째 버튼 사이, 가장 작은 버튼은 10% 이하', () {
      for (var m = 500; m < 1000000; m = (m * 1.07).ceil()) {
        final s = stepsForMedian(m);
        expect(s, hasLength(4));
        // 사다리에서 이어지는 네 칸.
        final i = quickStepLadder.indexOf(s.first);
        expect(s, quickStepLadder.sublist(i, i + 4), reason: '$m');
        expect(s[2] <= m && m < s[3], isTrue, reason: '$m → $s');
        expect(s[0] * 10 <= m, isTrue, reason: '$m → $s');
        // 셋째 버튼을 네 번 넘게 누르지 않는다.
        expect(m ~/ s[2], lessThanOrEqualTo(4), reason: '$m → $s');
      }
    });
  });

  group('금액 버튼 — 분류마다 배우기', () {
    List<QuickRecord> rows(String? category, List<int> amounts) => _records([
      for (var i = 0; i < amounts.length; i++)
        _row(category, amounts[i], DateTime(2026, 10, 1 + i, 9)),
    ]);

    test('기록 5건부터 분류마다 중앙값으로 버튼을 고른다', () {
      final learned = learnedSteps([
        ...rows('카페', [3000, 4500, 4500, 4800, 5200]),
        ...rows('식비', [12000, 28000, 30000, 32000, 35000, 41000]),
        ...rows('간식', [2000, 3000, 2500, 1800]), // 4건 — 배우지 않는다
        ...rows(null, [100000, 120000, 90000, 110000, 95000]), // 기타
      ]);
      expect(learned.keys, unorderedEquals(['cafe', 'meal', 'other']));
      expect(learned['cafe']!.median, 4500);
      expect(learned['cafe']!.steps, [100, 500, 1000, 5000]);
      // 짝수 개면 가운데 둘 중 작은 쪽 — 실제로 쓴 금액.
      expect(learned['meal']!.median, 30000);
      expect(learned['meal']!.steps, [1000, 5000, 10000, 50000]);
      expect(learned['other']!.steps, [10000, 50000, 100000, 500000]);
    });

    test('수입 월급은 옛 이름(급여)도 함께 배운다', () {
      final records = [
        for (final (i, name) in ['월급', '급여', '월급', '봉급', '월급'].indexed)
          ?quickRecordFromRow(
            QuickMoneyKind.income,
            _row(name, 3200000, DateTime(2026, 6 + i, 25, 9)),
          ),
      ];
      expect(learnedSteps(records)['salary']!.steps, [
        10000,
        100000,
        500000,
        1000000,
      ]);
    });

    late _History repo;
    late AmountStepsLearning learning;
    setUp(() {
      repo = _History();
      learning = AmountStepsLearning(repo, clock: () => _monday0810);
    });

    Future<Map<String, List<int>>> steps() async => learning.steps(
      await loadQuickRecords(repo, QuickMoneyKind.expense, now: _monday0810),
    );

    void meals() => repo.expenses.addAll([
      for (final (i, a) in [28000, 30000, 32000, 35000, 41000].indexed)
        _row('식비', a, DateTime(2026, 10, 5 + i, 19)),
    ]);

    test('끄면 기본 버튼(빈 값)', () async {
      meals();
      expect((await steps())['meal'], [1000, 5000, 10000, 50000]);
      await learning.setEnabled(false);
      expect(await steps(), isEmpty);
    });

    test('180일보다 오래된 기록과 초기화 전 기록은 세지 않는다', () async {
      meals();
      repo.expenses.add(_row('식비', 9000, DateTime(2026, 4, 1, 12)));
      // 180일 밖 1건을 빼면 5건 그대로.
      expect((await steps())['meal'], [1000, 5000, 10000, 50000]);
      await LearningPrefs.markReset('amount_steps', now: DateTime(2026, 10, 7));
      expect(await steps(), isEmpty);
    });

    test('배운 것: 분류마다 보통 금액과 버튼', () async {
      meals();
      repo.expenses.addAll([
        for (var i = 0; i < 6; i++)
          _row('카페', 4500, DateTime(2026, 10, 1 + i, 8)),
      ]);
      repo.incomes.addAll([
        for (var m = 5; m <= 9; m++)
          _row('월급', 3200000, DateTime(2026, m, 25, 9)),
      ]);
      final ko = lookupAppLocalizations(const Locale('ko'));
      expect(
        [for (final f in await learning.facts(ko)) f.text],
        [
          '카페는 보통 4,500원, 금액 버튼은 +100 · +500 · +1천 · +5천',
          '식비는 보통 32,000원, 금액 버튼은 +1천 · +5천 · +1만 · +5만',
          '월급은 보통 3,200,000원, 금액 버튼은 +1만 · +10만 · +50만 · +100만',
        ],
      );
      final en = lookupAppLocalizations(const Locale('en'));
      expect(
        (await learning.facts(en)).first.text,
        '카페: usually ₩4,500, buttons +100 · +500 · +1k · +5k',
      );
    });
  });

  test('조사는 받침을 보고 고른다', () {
    expect('카페${objectJosa('카페')}', '카페를');
    expect('교통${objectJosa('교통')}', '교통을');
    expect('월급${topicJosa('월급')}', '월급은');
    expect('식비${topicJosa('식비')}', '식비는');
  });
}
