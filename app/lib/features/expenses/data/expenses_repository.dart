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

  /// 분류는 [normalizeIncomeCategory] 로 저장한다(급여·봉급 → 월급) — 폼·간편 입력·
  /// 자연어 입력이 같은 이름으로 쌓이게.
  Future<int> insertIncome({
    required double amount,
    String? category,
    String? date,
    int isRecurring = 0,
    int? recurDay,
    String? memo,
  }) => _insertIncomeRow(
    amount: amount,
    category: normalizeIncomeCategory(category),
    date: date,
    isRecurring: isRecurring,
    recurDay: recurDay,
    memo: memo,
  );

  Future<int> _insertIncomeRow({
    required double amount,
    required String? category,
    String? date,
    int isRecurring = 0,
    int? recurDay,
    String? memo,
  }) async {
    final db = await DatabaseHelper.database;
    return db.insert('incomes', {
      'amount': amount,
      'category': category,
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

  /// [since]('YYYY-MM-DD') 이후 이 분류로 자주 저장한 금액 — 많이 쓴 순(같으면 최근에
  /// 쓴 순) 최대 [limit]개. [categories] 가 비어 있으면 미분류(NULL) 행을 센다.
  Future<List<int>> frequentAmounts({
    required bool income,
    required List<String> categories,
    required String since,
    int limit = 3,
  }) async {
    final db = await DatabaseHelper.database;
    final table = income ? 'incomes' : 'expenses';
    final byCategory = categories.isEmpty
        ? 'category IS NULL'
        : 'category IN (${List.filled(categories.length, '?').join(', ')})';
    final rows = await db.rawQuery(
      'SELECT CAST(ROUND(amount) AS INTEGER) AS won, COUNT(*) AS n, '
      'MAX(date) AS last FROM $table '
      'WHERE $byCategory AND date >= ? AND amount >= 1 '
      'GROUP BY won ORDER BY n DESC, last DESC, won ASC LIMIT ?',
      [...categories, since, limit],
    );
    return [for (final r in rows) (r['won'] as num).toInt()];
  }

  /// 간편 입력 학습 재료 — 쓴 날이 [since]('YYYY-MM-DD') 이후인 지출(또는 수입) 행의
  /// 분류·메모(지출은 사용처)·금액·날짜·기록 시각. 정기 템플릿과 앱이 만든 정기 회차
  /// (source='recurring')는 뺀다 — 사용자가 직접 기록한 것만 배운다.
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async {
    final db = await DatabaseHelper.database;
    return db.rawQuery(
      income
          ? 'SELECT category, memo AS note, amount, date, created_at '
                'FROM incomes WHERE date >= ? AND amount >= 1 '
                'AND IFNULL(is_recurring, 0) = 0'
          : 'SELECT category, merchant AS note, amount, date, created_at '
                'FROM expenses WHERE date >= ? AND amount >= 1 '
                "AND IFNULL(is_recurring, 0) = 0 AND IFNULL(source, '') != 'recurring'",
      [since],
    );
  }

  /// 이 사용처로 가장 자주 적은 분류(같으면 최근 것). 첫 낱말이 두 글자 이상이면 그
  /// 낱말로 시작하는 사용처('스타벅스 강남점' ↔ '스타벅스')도 센다. 없으면 null.
  Future<String?> topCategoryForMerchant(String merchant) async {
    final name = merchant.trim();
    if (name.isEmpty) return null;
    final db = await DatabaseHelper.database;
    final first = name.split(RegExp(r'\s+')).first;
    final byPrefix = first.length >= 2;
    final pattern =
        '${first.replaceAll('\\', '\\\\').replaceAll('%', '\\%').replaceAll('_', '\\_')}%';
    final rows = await db.rawQuery(
      'SELECT category, COUNT(*) AS n, MAX(date) AS last FROM expenses '
      'WHERE category IS NOT NULL AND (merchant = ?'
      "${byPrefix ? " OR merchant LIKE ? ESCAPE '\\'" : ''}) "
      'GROUP BY category ORDER BY n DESC, last DESC LIMIT 1',
      [name, if (byPrefix) pattern],
    );
    return rows.isEmpty ? null : rows.first['category'] as String?;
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
    String? memo,
    bool clearMemo = false,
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
    if (clearMemo) {
      values['memo'] = null;
    } else if (memo != null) {
      values['memo'] = memo;
    }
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
  /// 분류 이름도 그대로 둔다 — 옛 '급여' 정기 수입이 '월급'으로 바뀌면 이미 만든 회차를
  /// 못 알아보고 다시 만든다.
  Future<int> restoreIncome(Map<String, dynamic> row) => _insertIncomeRow(
    amount: (row['amount'] as num?)?.toDouble() ?? 0,
    category: normalizeCategory(row['category'] as String?),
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
  }) async =>
      await incomeIdByDateCategory(date, category, amount: amount) != null;

  /// [incomeExistsByDateCategory] 의 행 id(없으면 null) — 정기 수입 회차의 저축 배분을
  /// 그 회차에 묶을 때 쓴다.
  Future<int?> incomeIdByDateCategory(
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
      columns: ['id'],
      limit: 1,
    );
    return rows.isEmpty ? null : rows.first['id'] as int;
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
