import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/ocr_api_service.dart';
import '../../../core/services/ocr_capture_service.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../widgets/category_pie.dart';
import '../widgets/expense_form.dart';
import '../widgets/income_form.dart';

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key});

  Future<void> _scanReceipt(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      messenger.showSnackBar(
        const SnackBar(content: Text('영수증 스캔은 모바일(Android/iOS)에서 지원돼요.')),
      );
      return;
    }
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
            final inc = (args['amount'] as num?)?.toDouble() ?? 0;
            await ref.read(expensesRepositoryProvider).insertIncome(
                  amount: inc,
                  category: args['category'] as String?,
                );
            if (await ref.read(savingServiceProvider).allocateIncome(inc)) {
              ref.invalidate(activeGoalsProvider);
            }
          }
        }
        final month = DateTime.now().toIso8601String().substring(0, 7);
        ref.invalidate(expensesProvider(month));
        ref.invalidate(incomesProvider(month)); // add_income 결과도 반영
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
            icon: const Icon(Icons.remove),
            tooltip: '지출 추가',
            onPressed: () => ExpenseFormSheet.show(context, month),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '수입 추가',
            onPressed: () => IncomeFormSheet.show(context, month),
          ),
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
              for (final e in expList) _ExpenseTile(expense: e, month: month),
            ],
          );
        },
      ),
    );
  }
}

class _ExpenseTile extends ConsumerWidget {
  const _ExpenseTile({required this.expense, required this.month});

  final Map<String, dynamic> expense;
  final String month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = expense['id'] as int;
    // Dismissible+비동기 provider 갱신 조합은 'still part of the tree' 예외를 유발해
    // 캘린더와 동일한 팝업 메뉴 방식으로 통일.
    return ListTile(
      dense: true,
      title: Text(expense['merchant'] as String? ?? expense['category'] as String? ?? '지출'),
      subtitle: Text(expense['date'] as String? ?? ''),
      onTap: () => _editDialog(context, ref),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('-${(expense['amount'] as num?)?.round() ?? 0}원'),
          PopupMenuButton<String>(
            onSelected: (value) async {
              if (value == 'delete') {
                await ref.read(expensesRepositoryProvider).deleteExpense(id);
                ref.invalidate(expensesProvider(month));
              } else if (value == 'edit') {
                await _editDialog(context, ref);
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(value: 'edit', child: Text('수정')),
              PopupMenuItem(value: 'delete', child: Text('삭제')),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _editDialog(BuildContext context, WidgetRef ref) async {
    final amountCtrl =
        TextEditingController(text: '${(expense['amount'] as num?)?.round() ?? 0}');
    final merchantCtrl =
        TextEditingController(text: expense['merchant'] as String? ?? '');
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('지출 수정'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '금액'),
            ),
            TextField(
              controller: merchantCtrl,
              decoration: const InputDecoration(labelText: '사용처'),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('저장')),
        ],
      ),
    );
    if (saved == true) {
      await ref.read(expensesRepositoryProvider).updateExpense(
            expense['id'] as int,
            amount: double.tryParse(amountCtrl.text.trim()),
            merchant: merchantCtrl.text.trim(),
          );
      ref.invalidate(expensesProvider(month));
    }
    amountCtrl.dispose();
    merchantCtrl.dispose();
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
