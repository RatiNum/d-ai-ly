import '../../../core/database/database_helper.dart';
import '../../../core/utils/category.dart';
import '../../../core/utils/date_keys.dart';

class ExpensesRepository {
  Future<int> insertExpense({
    required double amount,
    String? category,
    String? merchant,
    String? date,
    String? memo,
    String source = 'manual',
    int isRecurring = 0,
    int? recurDay,
  }) async {
    final db = await DatabaseHelper.database;
    return db.insert('expenses', {
      'amount': amount,
      'category': normalizeCategory(category),
      'merchant': merchant,
      'date': date ?? todayYmd(),
      'memo': memo,
      'source': source,
      'is_recurring': isRecurring,
      'recur_day': recurDay,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  Future<List<Map<String, dynamic>>> getRecurringExpenses() async {
    final db = await DatabaseHelper.database;
    return db.query(
      'expenses',
      where: 'is_recurring = 1 AND recur_day IS NOT NULL',
    );
  }

  Future<bool> expenseExistsByDateCategory(
    String date,
    String? category, {
    double? amount,
  }) async {
    final db = await DatabaseHelper.database;
    final rows = await db.query(
      'expenses',
      where:
          "date = ? AND IFNULL(category, '') = IFNULL(?, '')"
          "${amount != null ? ' AND amount = ?' : ''}",
      whereArgs: [date, category, ?amount],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  Future<int> insertIncome({
    required double amount,
    String? category,
    String? date,
    int isRecurring = 0,
    int? recurDay,
    String? memo,
  }) async {
    final db = await DatabaseHelper.database;
    return db.insert('incomes', {
      'amount': amount,
      'category': normalizeCategory(category),
      'date': date ?? todayYmd(),
      'is_recurring': isRecurring,
      'recur_day': recurDay,
      'memo': memo,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// month 형식: 'YYYY-MM'
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async {
    final db = await DatabaseHelper.database;
    return db.query(
      'expenses',
      where: "date LIKE ?",
      whereArgs: ['$month%'],
      orderBy: 'date DESC',
    );
  }

  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async {
    final db = await DatabaseHelper.database;
    return db.query(
      'incomes',
      where: "date LIKE ?",
      whereArgs: ['$month%'],
      orderBy: 'date DESC',
    );
  }

  /// null 인 인자는 건드리지 않는다. 분류·사용처를 비우려면 [clearCategory]·[clearMerchant].
  Future<void> updateExpense(
    int id, {
    double? amount,
    String? category,
    bool clearCategory = false,
    String? merchant,
    bool clearMerchant = false,
    String? date,
  }) async {
    final db = await DatabaseHelper.database;
    final values = <String, Object?>{};
    if (amount != null) values['amount'] = amount;
    if (clearCategory) {
      values['category'] = null;
    } else if (category != null) {
      values['category'] = normalizeCategory(category);
    }
    if (clearMerchant) {
      values['merchant'] = null;
    } else if (merchant != null) {
      values['merchant'] = merchant;
    }
    if (date != null) values['date'] = date;
    if (values.isEmpty) return;
    await db.update('expenses', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> updateIncome(
    int id, {
    double? amount,
    String? category,
    bool clearCategory = false,
    String? date,
  }) async {
    final db = await DatabaseHelper.database;
    final values = <String, Object?>{};
    if (amount != null) values['amount'] = amount;
    if (clearCategory) {
      values['category'] = null;
    } else if (category != null) {
      values['category'] = normalizeCategory(category);
    }
    if (date != null) values['date'] = date;
    if (values.isEmpty) return;
    await db.update('incomes', values, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteExpense(int id) async {
    final db = await DatabaseHelper.database;
    await db.delete('expenses', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> deleteIncome(int id) async {
    final db = await DatabaseHelper.database;
    await db.delete('incomes', where: 'id = ?', whereArgs: [id]);
  }

  /// 지운 지출을 같은 내용으로 되살린다(삭제 되돌리기). id 는 새로 난다.
  Future<int> restoreExpense(Map<String, dynamic> row) => insertExpense(
    amount: (row['amount'] as num?)?.toDouble() ?? 0,
    category: row['category'] as String?,
    merchant: row['merchant'] as String?,
    date: row['date'] as String?,
    memo: row['memo'] as String?,
    source: row['source'] as String? ?? 'manual',
    isRecurring: row['is_recurring'] == 1 ? 1 : 0,
    recurDay: row['recur_day'] as int?,
  );

  /// 지운 수입을 같은 내용으로 되살린다(삭제 되돌리기). id 는 새로 난다.
  Future<int> restoreIncome(Map<String, dynamic> row) => insertIncome(
    amount: (row['amount'] as num?)?.toDouble() ?? 0,
    category: row['category'] as String?,
    date: row['date'] as String?,
    isRecurring: row['is_recurring'] == 1 ? 1 : 0,
    recurDay: row['recur_day'] as int?,
    memo: row['memo'] as String?,
  );

  /// 정기 수입 템플릿(is_recurring=1, recur_day 보유).
  Future<List<Map<String, dynamic>>> getRecurringIncomes() async {
    final db = await DatabaseHelper.database;
    return db.query(
      'incomes',
      where: 'is_recurring = 1 AND recur_day IS NOT NULL',
    );
  }

  Future<bool> incomeExistsByDateCategory(
    String date,
    String? category, {
    double? amount,
  }) async {
    final db = await DatabaseHelper.database;
    // NOTE: SQLite 문자열 리터럴은 작은따옴표(큰따옴표는 식별자로 해석돼 DQS off 빌드에서 실패)
    final rows = await db.query(
      'incomes',
      where:
          "date = ? AND IFNULL(category, '') = IFNULL(?, '')"
          "${amount != null ? ' AND amount = ?' : ''}",
      whereArgs: [date, category, ?amount],
      limit: 1,
    );
    return rows.isNotEmpty;
  }

  // ── 월 예산 ──────────────────────────────────────────────
  // category IS NULL 행이 '전체 월 예산' 단일 행, 나머지는 카테고리별 행.

  Future<List<Map<String, dynamic>>> getBudgets() async {
    final db = await DatabaseHelper.database;
    return db.query('budgets');
  }

  /// 전체 월 예산 upsert — UNIQUE 제약 없이 단일 행을 보장하기 위해
  /// update 시도 후 미존재 시 insert 하는 2단계 방식.
  Future<void> upsertOverallBudget(double amount) async {
    final db = await DatabaseHelper.database;
    final updated = await db.update('budgets', {
      'amount': amount,
    }, where: 'category IS NULL');
    if (updated == 0) {
      await db.insert('budgets', {'category': null, 'amount': amount});
    }
  }

  Future<void> deleteOverallBudget() async {
    final db = await DatabaseHelper.database;
    await db.delete('budgets', where: 'category IS NULL');
  }

  Future<void> upsertCategoryBudget(String category, double amount) async {
    final db = await DatabaseHelper.database;
    final updated = await db.update(
      'budgets',
      {'amount': amount},
      where: 'category = ?',
      whereArgs: [category],
    );
    if (updated == 0) {
      await db.insert('budgets', {'category': category, 'amount': amount});
    }
  }

  Future<void> deleteCategoryBudget(String category) async {
    final db = await DatabaseHelper.database;
    await db.delete('budgets', where: 'category = ?', whereArgs: [category]);
  }
}
