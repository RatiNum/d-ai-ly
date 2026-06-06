import '../../../core/database/database_helper.dart';

class ExpensesRepository {
  Future<int> insertExpense({
    required double amount,
    String? category,
    String? merchant,
    String? date,
    String? memo,
    String source = 'manual',
  }) async {
    final db = await DatabaseHelper.database;
    return db.insert('expenses', {
      'amount': amount,
      'category': category ?? '기타',
      'merchant': merchant,
      'date': date ?? _today(),
      'memo': memo,
      'source': source,
      'created_at': DateTime.now().toIso8601String(),
    });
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
      'category': category ?? '기타',
      'date': date ?? _today(),
      'is_recurring': isRecurring,
      'recur_day': recurDay,
      'memo': memo,
      'created_at': DateTime.now().toIso8601String(),
    });
  }

  /// month 형식: 'YYYY-MM'
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async {
    final db = await DatabaseHelper.database;
    return db.query('expenses',
        where: "date LIKE ?", whereArgs: ['$month%'], orderBy: 'date DESC');
  }

  Future<List<Map<String, dynamic>>> getIncomesByMonth(String month) async {
    final db = await DatabaseHelper.database;
    return db.query('incomes',
        where: "date LIKE ?", whereArgs: ['$month%'], orderBy: 'date DESC');
  }

  static String _today() => DateTime.now().toIso8601String().substring(0, 10);
}
