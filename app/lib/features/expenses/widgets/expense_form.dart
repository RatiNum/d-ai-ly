import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/expenses_provider.dart';

/// 수동 지출 입력(오프라인 폴백/직접 추가).
class ExpenseFormSheet extends ConsumerStatefulWidget {
  const ExpenseFormSheet({super.key, required this.month});

  final String month;

  static Future<void> show(BuildContext context, String month) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ExpenseFormSheet(month: month),
    );
  }

  @override
  ConsumerState<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends ConsumerState<ExpenseFormSheet> {
  final _amount = TextEditingController();
  final _category = TextEditingController();
  final _merchant = TextEditingController();
  final _recurDay = TextEditingController();
  bool _recurring = false;

  @override
  void dispose() {
    _amount.dispose();
    _category.dispose();
    _merchant.dispose();
    _recurDay.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final amount = double.tryParse(_amount.text.trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context)
          .showSnackBar(const SnackBar(content: Text('금액을 올바르게 입력해 주세요.')));
      return;
    }
    await ref.read(expensesRepositoryProvider).insertExpense(
          amount: amount,
          category: _category.text.trim().isEmpty ? null : _category.text.trim(),
          merchant: _merchant.text.trim().isEmpty ? null : _merchant.text.trim(),
          isRecurring: _recurring ? 1 : 0,
          recurDay: _recurring ? int.tryParse(_recurDay.text.trim()) : null,
        );
    ref.invalidate(expensesProvider(widget.month));
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 8, 16, 16 + MediaQuery.of(context).viewInsets.bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('지출 추가', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(labelText: '금액 (필수)'),
          ),
          TextField(
            controller: _category,
            decoration: const InputDecoration(labelText: '분류 (예: 식비)'),
          ),
          TextField(
            controller: _merchant,
            decoration: const InputDecoration(labelText: '사용처'),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('매월 정기 지출'),
            value: _recurring,
            onChanged: (v) => setState(() => _recurring = v),
          ),
          if (_recurring)
            TextField(
              controller: _recurDay,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(labelText: '매월 반복일 (1~31)'),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _save, child: const Text('저장')),
          ),
        ],
      ),
    );
  }
}
