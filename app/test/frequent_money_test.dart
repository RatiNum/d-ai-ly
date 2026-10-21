// 자주 쓰는 기록 — 최근 60일 동안 두 번 이상 적은 (종류·분류·사용처·금액) 묶음을 많이 쓴 순
// (같으면 최근 순)으로 최대 6개. 숨긴 것은 빠지고, 끄면 비고, 초기화하면 숨긴 것을 지우고
// 그 뒤 기록만 센다.
import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/frequent_money.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [created] 가 false 면 기록 시각이 없는 옛 행.
Map<String, Object?> _row(
  String? category,
  String? note,
  int amount,
  String date, {
  bool created = true,
}) => {
  'category': category,
  'note': note,
  'amount': amount,
  'date': date,
  'created_at': created ? '${date}T09:00:00' : null,
};

class _Repo extends ExpensesRepository {
  _Repo({this.expenses = const [], this.incomes = const []});

  final List<Map<String, Object?>> expenses;
  final List<Map<String, Object?>> incomes;
  final sinceAsked = <String>[];

  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async {
    sinceAsked.add(since);
    return income ? incomes : expenses;
  }
}

Future<AppLocalizations> _ko() =>
    AppLocalizations.delegate.load(const Locale('ko'));

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  group('고르기(순수)', () {
    test('두 번 이상 적은 묶음만, 많이 쓴 순 — 같으면 최근에 쓴 순', () {
      final combos = rankFrequentCombos(
        expenses: [
          _row('카페', '스타벅스', 4500, '2026-10-01'),
          _row('카페', '스타벅스', 4500, '2026-10-03'),
          _row('카페', '스타벅스', 4500, '2026-10-05'),
          _row('식비', '점심', 9000, '2026-10-02'),
          _row('식비', '점심', 9000, '2026-10-04'),
          _row('교통', null, 1400, '2026-10-02'),
          _row('교통', null, 1400, '2026-10-06'),
          _row('쇼핑', '무신사', 59000, '2026-10-06'),
        ],
        incomes: [
          _row('월급', null, 3000000, '2026-09-25'),
          _row('월급', null, 3000000, '2026-10-25'),
        ],
      );
      expect(
        [for (final c in combos) (c.kind.name, c.label2, c.amount, c.count)],
        [
          ('expense', '스타벅스', 4500, 3),
          ('income', '월급', 3000000, 2),
          ('expense', '교통', 1400, 2),
          ('expense', '점심', 9000, 2),
        ],
        reason: '한 번뿐인 무신사는 빠진다',
      );
      expect(combos.first.lastDate, '2026-10-05');
      expect(combos.first.toRow(), {
        'amount': 4500,
        'category': '카페',
        'merchant': '스타벅스',
      });
      expect(combos[1].toRow(), {
        'amount': 3000000,
        'category': '월급',
        'memo': null,
      });
    });

    test('금액이 다르면 다른 묶음이고, 0원·날짜 없는 행은 세지 않는다', () {
      final combos = rankFrequentCombos(
        expenses: [
          _row('카페', '스타벅스', 4500, '2026-10-01'),
          _row('카페', '스타벅스', 5000, '2026-10-02'),
          _row('카페', '스타벅스', 4500, '2026-10-03'),
          {'category': '카페', 'note': '스타벅스', 'amount': 0, 'date': '2026-10-04'},
          {'category': '카페', 'note': '스타벅스', 'amount': 5000, 'date': null},
        ],
        incomes: const [],
      );
      expect(combos, hasLength(1));
      expect(combos.single.amount, 4500);
      expect(combos.single.count, 2);
    });

    test('최대 6개, 숨긴 묶음은 뺀다', () {
      final rows = [
        for (var i = 0; i < 8; i++)
          for (var n = 0; n <= i; n++)
            _row('식비', '가게$i', 1000 * (i + 1), '2026-10-0${n + 1}'),
      ];
      expect(
        rankFrequentCombos(expenses: rows, incomes: const []),
        hasLength(6),
      );
      final hidden = rankFrequentCombos(
        expenses: rows,
        incomes: const [],
        hidden: {
          frequentComboKey(
            QuickMoneyKind.expense,
            category: '식비',
            note: '가게7',
            amount: 8000,
          ),
        },
      );
      expect(hidden.map((c) => c.note), isNot(contains('가게7')));
      expect(hidden, hasLength(6));
    });
  });

  group('학습', () {
    final now = DateTime(2026, 10, 21);
    late _Repo repo;
    late FrequentMoneyLearning learning;

    setUp(() {
      repo = _Repo(
        expenses: [
          _row('카페', '스타벅스', 4500, '2026-10-01'),
          _row('카페', '스타벅스', 4500, '2026-10-10'),
          _row('카페', '스타벅스', 4500, '2026-10-20'),
          _row('식비', null, 9000, '2026-10-02', created: false),
          _row('식비', null, 9000, '2026-10-12', created: false),
        ],
        incomes: [
          _row('월급', null, 3000000, '2026-09-25'),
          _row('월급', null, 3000000, '2026-10-20'),
        ],
      );
      learning = FrequentMoneyLearning(repo);
    });

    test('최근 60일을 묻고, 배운 것을 문장으로 보여 준다', () async {
      final combos = await learning.combos(now: now);
      expect(repo.sinceAsked, ['2026-08-22', '2026-08-22']);
      expect(combos.map((c) => c.count), [3, 2, 2]);
      final facts = await learning.facts(await _ko());
      expect(facts.map((f) => f.text), [
        '스타벅스 4,500원 · 3번',
        '월급 3,000,000원 · 2번',
        '식비 9,000원 · 2번',
      ]);
    });

    test('끄면 비고, 숨기면 그 묶음만 빠지고, 초기화하면 숨긴 것이 돌아오며 그 뒤 기록만 센다', () async {
      await learning.setEnabled(false);
      expect(await learning.combos(now: now), isEmpty);
      await learning.setEnabled(true);

      final combos = await learning.combos(now: now);
      await learning.hide(combos.first);
      expect((await learning.combos(now: now)).map((c) => c.label2), [
        '월급',
        '식비',
      ]);

      await LearningPrefs.markReset(
        FrequentMoneyLearning.sourceId,
        now: DateTime(2026, 10, 5),
      );
      expect(
        await learning.combos(now: now),
        isEmpty,
        reason: '스타벅스는 숨겼고, 식비는 기록 시각이 없어 빠지고, 월급은 그 뒤 한 번뿐',
      );

      await learning.reset();
      expect(await learning.hidden(), isEmpty, reason: '숨긴 것은 지운다');
      expect(
        (await LearningPrefs.since(
          FrequentMoneyLearning.sourceId,
        ))!.isAfter(DateTime(2026, 10, 5)),
        isTrue,
        reason: '지금부터 다시 센다',
      );
      // 초기화 시각을 10-05 로 두면 — 숨겼던 스타벅스가 그 뒤 두 번이라 다시 보인다.
      await LearningPrefs.markReset(
        FrequentMoneyLearning.sourceId,
        now: DateTime(2026, 10, 5),
      );
      expect(
        (await learning.combos(now: now)).map((c) => (c.label2, c.count)),
        [('스타벅스', 2)],
      );
    });
  });
}

extension on FrequentCombo {
  /// 테스트용 이름 — 사용처(메모), 없으면 분류.
  String? get label2 => note ?? category;
}
