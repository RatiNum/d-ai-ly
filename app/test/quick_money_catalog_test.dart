// 간편 입력의 바탕 — 분류 목록·금액 버튼, 보이는 분류 설정, 숫자판 계산, 자주 쓴 금액.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/settings/app_prefs.dart';
import 'package:daily_app/core/utils/category.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/quick_amount.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:daily_app/providers/quick_money_provider.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

QuickCategory _byName(QuickMoneyKind kind, String? name) =>
    catalogFor(kind).firstWhere((c) => c.name == name);

void main() {
  group('분류 목록', () {
    test('지출 기본 12개 — 한 줄 4칸에 맞는다', () {
      final names = [
        for (final c in resolveVisible(QuickMoneyKind.expense, null)) c.name,
      ];
      expect(names, [
        '식비',
        '카페',
        '간식',
        '배달',
        '편의점',
        '장보기',
        '교통',
        '쇼핑',
        '생활용품',
        '문화',
        '의료',
        null,
      ]);
    });

    test('수입 기본 12개 — 한 줄 4칸에 맞는다', () {
      final names = [
        for (final c in resolveVisible(QuickMoneyKind.income, null)) c.name,
      ];
      expect(names, [
        '월급',
        '상여금',
        '알바',
        '용돈',
        '부수입',
        '투자',
        '이자',
        '환급',
        '중고판매',
        '축하금',
        '장학금',
        null,
      ]);
    });

    test('분류마다 금액 버튼이 네 개이고 커지는 순서다', () {
      for (final c in [...expenseCatalog, ...incomeCatalog]) {
        expect(c.steps, hasLength(4), reason: c.id);
        for (var i = 1; i < 4; i++) {
          expect(c.steps[i], greaterThan(c.steps[i - 1]), reason: c.id);
        }
      }
    });

    test('분류에 맞는 금액 버튼', () {
      const k = QuickMoneyKind.expense;
      expect(_byName(k, '카페').steps, [100, 500, 1000, 5000]);
      expect(_byName(k, '식비').steps, [500, 1000, 5000, 10000]);
      expect(_byName(k, '택시').steps, [100, 1000, 5000, 10000]);
      expect(_byName(k, '공과금').steps, [1000, 10000, 50000, 100000]);
      expect(_byName(k, '쇼핑').steps, [10000, 50000, 100000, 500000]);
      expect(_byName(k, '월세').steps, [10000, 100000, 500000, 1000000]);
      expect(_byName(k, '구독').steps, [100, 1000, 5000, 10000]);
      expect(_byName(k, '경조사').steps, [10000, 50000, 100000, 500000]);
      const i = QuickMoneyKind.income;
      expect(_byName(i, '월급').steps, [10000, 100000, 500000, 1000000]);
      expect(_byName(i, '이자').steps, [10, 100, 1000, 10000]);
      expect(_byName(i, '알바').steps, [1000, 10000, 50000, 100000]);
      expect(_byName(i, '투자').steps, [100, 1000, 10000, 100000]);
    });

    test('저장 이름은 라벨 그대로, 기타만 NULL — 정규화해도 바뀌지 않는다', () {
      for (final kind in QuickMoneyKind.values) {
        final catalog = catalogFor(kind);
        expect(catalog.where((c) => c.isOther), hasLength(1));
        for (final c in catalog) {
          expect(normalizeCategory(c.name), c.name, reason: c.id);
        }
      }
      expect(
        normalizeIncomeCategory(_byName(QuickMoneyKind.income, '월급').name),
        '월급',
      );
    });

    test('열쇠와 이름은 겹치지 않는다', () {
      for (final kind in QuickMoneyKind.values) {
        final catalog = catalogFor(kind);
        expect(catalog.map((c) => c.id).toSet(), hasLength(catalog.length));
        expect(catalog.map((c) => c.name).toSet(), hasLength(catalog.length));
      }
    });

    test('저장된 열쇠 — 순서를 지키고, 모르는 열쇠·겹친 열쇠는 건너뛴다', () {
      final out = resolveVisible(QuickMoneyKind.expense, [
        'taxi',
        'future_category',
        'cafe',
        'taxi',
      ]);
      expect(out.map((c) => c.id), ['taxi', 'cafe']);
      // 남는 것이 없으면 기본 목록.
      expect(
        resolveVisible(QuickMoneyKind.expense, ['nope']).map((c) => c.id),
        defaultExpenseIds,
      );
      expect(
        resolveVisible(QuickMoneyKind.income, const []).map((c) => c.id),
        defaultIncomeIds,
      );
    });

    test('금액 버튼 글자 — 한국어는 천·만, 영어는 k·M', () {
      final ko = [
        for (final v in [10, 100, 500, 1000, 5000, 10000, 50000, 100000])
          quickStepLabel(v, korean: true),
        quickStepLabel(500000, korean: true),
        quickStepLabel(1000000, korean: true),
      ];
      expect(ko, [
        '+10',
        '+100',
        '+500',
        '+1천',
        '+5천',
        '+1만',
        '+5만',
        '+10만',
        '+50만',
        '+100만',
      ]);
      expect(quickStepLabel(5000, korean: false), '+5k');
      expect(quickStepLabel(1000000, korean: false), '+1M');
      expect(quickStepLabel(500, korean: false), '+500');
    });

    test('목록의 분류 이름으로 같은 아이콘을 찾는다', () {
      expect(
        quickIconForName('카페', kind: QuickMoneyKind.expense),
        _byName(QuickMoneyKind.expense, '카페').icon,
      );
      expect(quickIconForName('없는 분류', kind: QuickMoneyKind.expense), isNull);
      expect(quickIconForName(null, kind: QuickMoneyKind.income), isNull);
    });
  });

  group('숫자판 금액', () {
    test('숫자·00 은 끝에 붙고, 0 에서 0 을 눌러도 0', () {
      var a = 0;
      a = QuickAmount.type(a, '0');
      expect(a, 0);
      a = QuickAmount.type(a, '00');
      expect(a, 0);
      a = QuickAmount.type(a, '3');
      a = QuickAmount.type(a, '5');
      a = QuickAmount.type(a, '00');
      expect(a, 3500);
    });

    test('지우기는 끝자리 하나, 0 에서는 0', () {
      expect(QuickAmount.backspace(3500), 350);
      expect(QuickAmount.backspace(7), 0);
      expect(QuickAmount.backspace(0), 0);
    });

    test('금액 버튼은 더한다', () {
      expect(QuickAmount.add(0, 1000), 1000);
      expect(QuickAmount.add(3500, 500), 4000);
    });

    test('99억 9999만 9999원을 넘지 않는다', () {
      expect(QuickAmount.type(999999999, '9'), QuickAmount.max);
      expect(QuickAmount.type(QuickAmount.max, '0'), QuickAmount.max);
      expect(QuickAmount.type(999999999, '00'), 999999999);
      expect(QuickAmount.add(QuickAmount.max - 10, 1000000), QuickAmount.max);
    });
  });

  group('보이는 분류 설정', () {
    ProviderContainer make() {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      return c;
    }

    List<String> ids(ProviderContainer c, QuickMoneyKind k) => [
      for (final x in c.read(quickCategoriesProvider(k))) x.id,
    ];

    Future<List<String>?> saved(String kind) async =>
        (await SharedPreferences.getInstance()).getStringList(
          'quick_${kind}_categories',
        );

    test('저장한 적 없으면 기본 목록', () async {
      SharedPreferences.setMockInitialValues({});
      final c = make();
      c.read(quickCategoriesProvider(QuickMoneyKind.expense));
      await pumpEventQueue();
      expect(ids(c, QuickMoneyKind.expense), defaultExpenseIds);
      expect(ids(c, QuickMoneyKind.income), defaultIncomeIds);
    });

    test('저장된 순서를 읽고, 모르는 열쇠는 무시한다', () async {
      SharedPreferences.setMockInitialValues({
        'quick_expense_categories': ['taxi', 'v99_new', 'meal'],
      });
      final c = make();
      c.read(quickCategoriesProvider(QuickMoneyKind.expense));
      await pumpEventQueue();
      expect(ids(c, QuickMoneyKind.expense), ['taxi', 'meal']);
      // 수입은 따로 저장한다.
      expect(ids(c, QuickMoneyKind.income), defaultIncomeIds);
    });

    test('더하기는 끝에, 빼기·옮기기도 바로 저장한다', () async {
      SharedPreferences.setMockInitialValues({
        'quick_expense_categories': ['meal', 'cafe', 'snack'],
      });
      final c = make();
      final ctrl = c.read(
        quickCategoriesProvider(QuickMoneyKind.expense).notifier,
      );
      await pumpEventQueue();
      ctrl.add('pets');
      ctrl.add('meal'); // 이미 있으면 그대로
      expect(ids(c, QuickMoneyKind.expense), ['meal', 'cafe', 'snack', 'pets']);
      ctrl.remove('cafe');
      expect(ids(c, QuickMoneyKind.expense), ['meal', 'snack', 'pets']);
      // 옮긴 뒤의 자리로 받는다.
      ctrl.move(0, 2);
      expect(ids(c, QuickMoneyKind.expense), ['snack', 'pets', 'meal']);
      ctrl.move(2, 0);
      expect(ids(c, QuickMoneyKind.expense), ['meal', 'snack', 'pets']);
      await pumpEventQueue();
      expect(await saved('expense'), ['meal', 'snack', 'pets']);
    });

    test('마지막 하나는 뺄 수 없다', () async {
      SharedPreferences.setMockInitialValues({
        'quick_income_categories': ['salary', 'interest'],
      });
      final c = make();
      final ctrl = c.read(
        quickCategoriesProvider(QuickMoneyKind.income).notifier,
      );
      await pumpEventQueue();
      expect(ctrl.toggle('interest'), isTrue);
      expect(ctrl.remove('salary'), isFalse);
      expect(ctrl.toggle('salary'), isFalse);
      expect(ids(c, QuickMoneyKind.income), ['salary']);
    });

    test('기본으로 되돌리면 저장값을 지운다', () async {
      SharedPreferences.setMockInitialValues({
        'quick_expense_categories': ['pets'],
      });
      final c = make();
      final ctrl = c.read(
        quickCategoriesProvider(QuickMoneyKind.expense).notifier,
      );
      await pumpEventQueue();
      expect(ids(c, QuickMoneyKind.expense), ['pets']);
      await ctrl.reset();
      expect(ids(c, QuickMoneyKind.expense), defaultExpenseIds);
      expect(await saved('expense'), isNull);
    });

    test('AppPrefs — 종류별 열쇠에 순서 목록으로 저장한다', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = AppPrefs();
      expect(await prefs.quickCategories('income'), isNull);
      await prefs.setQuickCategories('income', ['refund', 'salary']);
      expect(await prefs.quickCategories('income'), ['refund', 'salary']);
      expect(await prefs.quickCategories('expense'), isNull);
      await prefs.clearQuickCategories('income');
      expect(await prefs.quickCategories('income'), isNull);
    });
  });

  group('자주 쓴 금액', () {
    final repo = ExpensesRepository();

    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });

    setUp(() async {
      await DatabaseHelper.resetForTest();
      appClock = () => DateTime(2026, 10, 18, 12);
    });

    tearDown(() => appClock = DateTime.now);

    Future<void> spend(int amount, String? category, String date) =>
        repo.insertExpense(
          amount: amount.toDouble(),
          category: category,
          date: date,
        );

    test('많이 쓴 순, 같으면 최근 순으로 세 개까지 — 분류·기간 밖은 세지 않는다', () async {
      await spend(4500, '카페', '2026-10-10');
      await spend(4500, '카페', '2026-10-01');
      await spend(5000, '카페', '2026-10-12');
      await spend(6100, '카페', '2026-10-15');
      await spend(6100, '카페', '2026-09-20');
      await spend(3000, '카페', '2026-10-16');
      await spend(9900, '카페', '2026-05-01'); // 120일보다 오래됨
      await spend(9000, '식비', '2026-10-15'); // 다른 분류
      final got = await repo.frequentAmounts(
        income: false,
        categories: const ['카페'],
        since: '2026-06-20',
      );
      // 4500·6100 은 두 번(6100 이 더 최근), 그다음은 가장 최근의 3000.
      expect(got, [6100, 4500, 3000]);
    });

    test('기타는 미분류(NULL) 행을 센다', () async {
      await spend(1200, null, '2026-10-10');
      await spend(1200, '기타', '2026-10-11');
      await spend(800, '카페', '2026-10-11');
      expect(
        await repo.frequentAmounts(
          income: false,
          categories: const [],
          since: '2026-06-20',
        ),
        [1200],
      );
    });

    test('프로바이더 — 오늘부터 120일, 월급은 옛 이름(급여)으로 저장된 수입도 센다', () async {
      final db = await DatabaseHelper.database;
      for (final (amount, category, date) in [
        (3200000, '급여', '2026-09-25'),
        (3200000, '월급', '2026-08-25'),
        (3000000, '월급', '2026-06-01'), // 120일 전(6/20)보다 오래됨
        (50000, '용돈', '2026-10-01'),
      ]) {
        await db.insert('incomes', {
          'amount': amount.toDouble(),
          'category': category,
          'date': date,
          'created_at': '${date}T09:00:00',
        });
      }
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final got = await c.read(
        quickFrequentAmountsProvider((
          kind: QuickMoneyKind.income,
          name: '월급',
        )).future,
      );
      expect(got, [3200000]);
      final none = await c.read(
        quickFrequentAmountsProvider((
          kind: QuickMoneyKind.expense,
          name: '카페',
        )).future,
      );
      expect(none, isEmpty);
    });
  });
}
