import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/expenses/data/expenses_repository.dart';

final expensesRepositoryProvider = Provider((ref) => ExpensesRepository());

/// month: 'YYYY-MM'
final expensesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((
      ref,
      month,
    ) async {
      return ref.watch(expensesRepositoryProvider).getExpensesByMonth(month);
    });

final incomesProvider =
    FutureProvider.family<List<Map<String, dynamic>>, String>((
      ref,
      month,
    ) async {
      return ref.watch(expensesRepositoryProvider).getIncomesByMonth(month);
    });
