import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/thousands_input_formatter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/home_refresh.dart';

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

  /// 퀵칩: 현재 금액에 delta 가산 후 콤마 포맷 재적용(커서는 끝으로).
  void _bump(int delta) {
    final cur = int.tryParse(_amount.text.replaceAll(',', '').trim()) ?? 0;
    final text = ThousandsInputFormatter.format(cur + delta);
    _amount.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  Future<void> _save() async {
    // 콤마 포맷터가 붙어 있으므로 파싱 전에 구분자 제거.
    final amount = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context)!.invalidAmount)),
      );
      return;
    }
    await ref
        .read(expensesRepositoryProvider)
        .insertExpense(
          amount: amount,
          category: _category.text.trim().isEmpty
              ? null
              : _category.text.trim(),
          merchant: _merchant.text.trim().isEmpty
              ? null
              : _merchant.text.trim(),
          isRecurring: _recurring ? 1 : 0,
          recurDay: _recurring ? int.tryParse(_recurDay.text.trim()) : null,
        );
    ref.invalidate(expensesProvider(widget.month));
    notifyMoneyChanged();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        16 + MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            l.addExpenseTitle,
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _amount,
            keyboardType: TextInputType.number,
            inputFormatters: [ThousandsInputFormatter()],
            decoration: InputDecoration(labelText: l.amountRequired),
          ),
          // 만원 단위 퀵 가산 칩 — 큰 금액 입력 축약.
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 6,
              children: [
                ActionChip(
                  label: Text(l.quickAdd10k),
                  onPressed: () => _bump(10000),
                ),
                ActionChip(
                  label: Text(l.quickAdd50k),
                  onPressed: () => _bump(50000),
                ),
                ActionChip(
                  label: Text(l.quickAdd100k),
                  onPressed: () => _bump(100000),
                ),
              ],
            ),
          ),
          TextField(
            controller: _category,
            decoration: InputDecoration(labelText: l.categoryHintExpense),
          ),
          TextField(
            controller: _merchant,
            decoration: InputDecoration(labelText: l.merchantLabel),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(l.recurringMonthlyExpense),
            value: _recurring,
            onChanged: (v) => setState(() => _recurring = v),
          ),
          if (_recurring)
            TextField(
              controller: _recurDay,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(labelText: l.recurDayLabel),
            ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: FilledButton(onPressed: _save, child: Text(l.commonSave)),
          ),
        ],
      ),
    );
  }
}
