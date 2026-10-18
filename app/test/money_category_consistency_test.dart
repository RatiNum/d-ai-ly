// 자연어 입력과 간편 입력이 같은 분류 이름으로 쌓인다 — 월급은 하나의 이름, 문장 속 낱말은
// 간편 입력의 분류(간식·배달·편의점…)로. 원래 분류가 고르던 문장은 그대로다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/services/expense_category.dart';
import 'package:daily_app/core/services/rule_based_offline_llm.dart';
import 'package:daily_app/core/utils/category.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  group('문장으로 지출 분류 고르기', () {
    test('간편 입력 분류 — 낱말이 분명할 때', () {
      final cases = {
        '과자 2천원': '간식',
        '아이스크림 1500원': '간식',
        '배민 2만 3천원': '배달',
        '배달의민족으로 18000원': '배달',
        '쿠팡이츠 15000원': '배달',
        '요기요 22000원': '배달',
        'GS25 3200원': '편의점',
        'CU에서 4천원': '편의점',
        '세븐일레븐 2500원': '편의점',
        '이마트24 3000원': '편의점',
        '이마트 54000원': '장보기',
        '홈플러스 장보기 6만원': '장보기',
        '장 봤어 3만원': '장보기',
        '맥주 만원': '술·유흥',
        '술값 4만원': '술·유흥',
        '노래방 2만원': '술·유흥',
        '이번 달 통신비 55000원': '통신비',
        '넷플릭스 13500원': '구독',
        '유튜브 프리미엄 14900원': '구독',
        '헬스장 등록 9만원': '운동',
        'PT 10회 50만원': '운동',
        '필라테스 12만원': '운동',
        '요가 수업 3만원': '운동',
      };
      for (final MapEntry(key: text, value: category) in cases.entries) {
        expect(guessExpenseCategory(text), category, reason: text);
      }
    });

    test('비슷한 글자만 있는 문장은 고르지 않는다', () {
      expect(guessExpenseCategory('스마트워치 30만원'), isNull);
      expect(guessExpenseCategory('기술 강의 5만원'), isNull);
      expect(guessExpenseCategory('수술비 50만원'), isNull);
      expect(guessExpenseCategory('PPT 템플릿 9900원'), isNull);
      expect(guessExpenseCategory('필요가 없었는데 5천원'), isNull);
    });

    test('원래 분류가 고르던 문장은 그대로 — 카페·교통·의료·문화·쇼핑·식비', () {
      final cases = {
        '아메리카노랑 케이크 6천원': '카페',
        '편의점 커피 2천원': '카페',
        '어제 택시 만 2천원': '교통',
        '주유 5만원': '교통',
        '약국 8천원': '의료',
        'CGV 팝콘 9천원': '문화',
        '운동화 7만원': '쇼핑',
        '쿠팡 3만원': '쇼핑',
        '점심값 9천원 썼어': '식비',
        '치킨이랑 맥주 3만원': '식비',
        '편의점 도시락 5천원': '식비',
        '마트에서 라면 5천원': '식비',
      };
      for (final MapEntry(key: text, value: category) in cases.entries) {
        expect(guessExpenseCategory(text), category, reason: text);
      }
    });

    test("'배달'은 이제 배달 분류 — 간편 입력에 같은 이름이 있다", () {
      expect(guessExpenseCategory('치킨 배달 2만원'), '배달');
    });

    test('고르는 이름은 모두 간편 입력 지출 분류에 있다', () {
      final names = {for (final c in expenseCatalog) c.name};
      for (final n in knownExpenseCategories) {
        expect(names, contains(n), reason: n);
      }
    });
  });

  group('월급은 한 이름', () {
    test('규칙 파서는 월급으로 낸다', () async {
      final r = await RuleBasedOfflineLlm().parse('월급 320만원 들어왔어');
      expect(r.single['name'], 'add_income');
      expect(r.single['arguments']['category'], '월급');
    });

    test('수입 분류 정규화 — 급여·봉급은 월급, 나머지는 그대로', () {
      expect(normalizeIncomeCategory('급여'), '월급');
      expect(normalizeIncomeCategory(' 봉급 '), '월급');
      expect(normalizeIncomeCategory('월급'), '월급');
      expect(normalizeIncomeCategory('용돈'), '용돈');
      expect(normalizeIncomeCategory('기타'), isNull);
      expect(normalizeIncomeCategory(null), isNull);
      expect(incomeCategoryNames('월급'), containsAll(['월급', '급여', '봉급']));
      expect(incomeCategoryNames('용돈'), ['용돈']);
    });

    group('저장', () {
      final repo = ExpensesRepository();

      setUpAll(() {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
      });

      setUp(() => DatabaseHelper.resetForTest());

      test('새 수입의 급여는 월급으로 저장한다', () async {
        await repo.insertIncome(
          amount: 3200000,
          category: '급여',
          date: '2026-10-25',
        );
        final row = (await repo.getIncomesByMonth('2026-10')).single;
        expect(row['category'], '월급');
      });

      test('지운 옛 행을 되살리면 이름도 그대로 — 급여 정기 수입이 다시 생기지 않게', () async {
        final db = await DatabaseHelper.database;
        await db.insert('incomes', {
          'amount': 3200000.0,
          'category': '급여',
          'date': '2026-09-25',
          'is_recurring': 1,
          'recur_day': 25,
          'created_at': '2026-09-25T09:00:00',
        });
        final before = (await repo.getIncomesByMonth('2026-09')).single;
        await repo.deleteIncome(before['id'] as int);
        await repo.restoreIncome(before);
        final after = (await repo.getIncomesByMonth('2026-09')).single;
        expect(after['category'], '급여');
      });

      test('수정은 옛 이름을 바꾸지 않는다', () async {
        final db = await DatabaseHelper.database;
        final id = await db.insert('incomes', {
          'amount': 100.0,
          'category': '급여',
          'date': '2026-09-25',
          'created_at': '2026-09-25T09:00:00',
        });
        await repo.updateIncome(id, amount: 200, category: '급여');
        final row = (await repo.getIncomesByMonth('2026-09')).single;
        expect(row['category'], '급여');
        expect(row['amount'], 200);
      });
    });
  });
}
