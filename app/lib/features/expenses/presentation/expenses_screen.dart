import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/ocr_api_service.dart';
import '../../../core/services/ocr_capture_service.dart';
import '../../../providers/expenses_provider.dart';
import '../widgets/category_pie.dart';

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key});

  Future<void> _scanReceipt(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final text = await OcrCaptureService().captureAndRecognize();
      if (text == null || text.trim().isEmpty) return;
      final result = await OcrApiService().parseReceipt(text);
      if (result['success'] == true) {
        final funcs = (result['functions_called'] as List?) ?? const [];
        for (final f in funcs) {
          final args = Map<String, dynamic>.from(f['arguments'] as Map);
          if (f['name'] == 'add_expense') {
            await ref.read(expensesRepositoryProvider).insertExpense(
                  amount: (args['amount'] as num?)?.toDouble() ?? 0,
                  category: args['category'] as String?,
                  merchant: args['merchant'] as String?,
                  source: 'ocr',
                );
          } else if (f['name'] == 'add_income') {
            await ref.read(expensesRepositoryProvider).insertIncome(
                  amount: (args['amount'] as num?)?.toDouble() ?? 0,
                  category: args['category'] as String?,
                );
          }
        }
        ref.invalidate(expensesProvider(DateTime.now().toIso8601String().substring(0, 7)));
      }
      messenger.showSnackBar(
        SnackBar(content: Text((result['message'] as String?) ?? '영수증을 처리했어요.')),
      );
    } catch (e) {
      messenger.showSnackBar(const SnackBar(content: Text('영수증 인식에 실패했어요.')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = DateTime.now().toIso8601String().substring(0, 7);
    final expenses = ref.watch(expensesProvider(month));
    final incomes = ref.watch(incomesProvider(month));

    return Scaffold(
      appBar: AppBar(
        title: Text('가계부 · $month'),
        actions: [
          IconButton(
            icon: const Icon(Icons.document_scanner),
            tooltip: '영수증 스캔',
            onPressed: () => _scanReceipt(context, ref),
          ),
        ],
      ),
      body: expenses.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (expList) {
          final incList = incomes.asData?.value ?? const [];
          final expSum = expList.fold<double>(
              0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
          final incSum = incList.fold<double>(
              0, (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0));
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _Stat(label: '수입', value: incSum, color: Colors.green),
                      _Stat(label: '지출', value: expSum, color: Colors.red),
                      _Stat(label: '잔액', value: incSum - expSum),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              CategoryPie(expenses: expList),
              const SizedBox(height: 8),
              Text('지출 내역', style: Theme.of(context).textTheme.titleMedium),
              if (expList.isEmpty) const ListTile(title: Text('이번 달 지출이 없어요.')),
              for (final e in expList)
                ListTile(
                  dense: true,
                  title: Text(e['merchant'] as String? ?? e['category'] as String? ?? '지출'),
                  subtitle: Text(e['date'] as String? ?? ''),
                  trailing: Text('-${((e['amount'] as num?)?.round() ?? 0)}원'),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value, this.color});

  final String label;
  final double value;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Text(label, style: Theme.of(context).textTheme.bodySmall),
        const SizedBox(height: 4),
        Text('${value.round()}원',
            style: TextStyle(fontWeight: FontWeight.bold, color: color)),
      ],
    );
  }
}
