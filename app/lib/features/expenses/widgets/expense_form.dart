import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/date_keys.dart';
import '../../../core/utils/thousands_input_formatter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/widgets/day_chips.dart';
import '../../usability/data/usability_probe.dart';
import '../data/quick_money_catalog.dart';
import 'category_chips.dart';
import 'money_actions.dart';

/// 지출 폼 시트 — 새 지출 추가와 기존 지출 수정을 한 화면으로 처리한다.
///
/// 수정 모드([expense] 있음)는 금액·분류·사용처·날짜를 채워 보여 주고 하단에 삭제
/// 버튼을 둔다. 분류는 간편 입력의 분류 칩으로 고르고(다른 이름은 '직접 입력'), 날짜는
/// 버튼 옆 '오늘·어제·그제' 칩으로 바로 고른다. 삭제는 여기서 실행하지 않고 [MoneyFormResult.delete] 로 돌려줘 호출한
/// 타일이 확인·되돌리기 흐름을 맡는다(시트가 닫힌 뒤의 스낵바는 시트 컨텍스트로 못 띄운다).
class ExpenseFormSheet extends ConsumerStatefulWidget {
  const ExpenseFormSheet({super.key, required this.month, this.expense});

  final String month;

  /// 수정할 지출 행(expenses 테이블). null 이면 추가 모드.
  final Map<String, dynamic>? expense;

  static Future<MoneyFormResult?> show(
    BuildContext context,
    String month, {
    Map<String, dynamic>? expense,
  }) {
    return showModalBottomSheet<MoneyFormResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ExpenseFormSheet(month: month, expense: expense),
    );
  }

  @override
  ConsumerState<ExpenseFormSheet> createState() => _ExpenseFormSheetState();
}

class _ExpenseFormSheetState extends ConsumerState<ExpenseFormSheet> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.expense == null
        ? ''
        : ThousandsInputFormatter.format(
            (widget.expense!['amount'] as num?)?.round() ?? 0,
          ),
  );
  late final CategoryChoice _category = CategoryChoice(
    QuickMoneyKind.expense,
    widget.expense?['category'] as String?,
    editing: _editing,
  );
  late final TextEditingController _merchant = TextEditingController(
    text: widget.expense?['merchant'] as String? ?? '',
  );
  final _recurDay = TextEditingController();
  bool _recurring = false;
  late DateTime _date = _initialDate();

  bool get _editing => widget.expense != null;

  DateTime _initialDate() {
    final raw = widget.expense?['date'] as String?;
    final parsed = raw == null ? null : DateTime.tryParse(raw);
    return parsed ?? ref.read(currentDayProvider);
  }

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

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _date,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _date = picked);
  }

  /// 입력 검증 오류는 칸 아래에 바로 보인다. 시트 안에는 Scaffold 가 없어 스낵바가
  /// 시트 뒤(앱 화면)에 떠서 보이지 않았다.
  String? _error;
  String? _recurError;

  Future<void> _save() async {
    // 콤마 포맷터가 붙어 있으므로 파싱 전에 구분자 제거.
    final amount = double.tryParse(_amount.text.replaceAll(',', '').trim());
    if (amount == null || amount <= 0) {
      setState(() => _error = AppLocalizations.of(context)!.invalidAmount);
      return;
    }
    final recurDay = _recurring ? parseRecurDay(_recurDay.text) : null;
    if (_recurring && recurDay == null) {
      setState(
        () => _recurError = AppLocalizations.of(context)!.invalidRecurDay,
      );
      return;
    }
    final category = _category.value ?? '';
    final merchant = _merchant.text.trim();
    final repo = ref.read(expensesRepositoryProvider);
    final date = ymd(_date);
    if (_editing) {
      await repo.updateExpense(
        widget.expense!['id'] as int,
        amount: amount,
        category: category.isEmpty ? null : category,
        clearCategory: category.isEmpty,
        merchant: merchant.isEmpty ? null : merchant,
        clearMerchant: merchant.isEmpty,
        date: date,
      );
      // 날짜를 다른 달로 옮겼으면 두 달 다 갱신해야 한다.
      final oldMonth = (widget.expense!['date'] as String?)?.substring(0, 7);
      if (oldMonth != null && oldMonth != date.substring(0, 7)) {
        invalidateMoneyRelated(ref, month: oldMonth, income: false);
      }
    } else {
      await repo.insertExpense(
        amount: amount,
        category: category.isEmpty ? null : category,
        merchant: merchant.isEmpty ? null : merchant,
        date: date,
        isRecurring: _recurring ? 1 : 0,
        recurDay: recurDay,
      );
    }
    invalidateMoneyRelated(ref, month: date.substring(0, 7), income: false);
    // 사용성 측정: 폼으로 새로 적은 것은 '기타' 저장, 고친 것은 정정.
    if (_editing) {
      UsabilityProbe.corrected();
    } else {
      UsabilityProbe.saved(UsabilityMethod.other, const ['expense']);
    }
    if (mounted) Navigator.of(context).pop(MoneyFormResult.saved);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toString();
    // 키보드만큼 비우고, 남은 높이에 안 들어가면 굴린다 — 저장 버튼이 키보드 뒤로
    // 밀려 닿을 수 없었다.
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _editing ? l.editExpense : l.addExpenseTitle,
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _amount,
              autofocus: !_editing,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsInputFormatter()],
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                errorText: _error,
                labelText: l.amountRequired,
                prefixIcon: const Icon(Icons.payments_outlined),
                suffixText: l.wonSuffix,
              ),
            ),
            // 만원 단위 퀵 가산 칩 — 큰 금액 입력 축약.
            Padding(
              padding: const EdgeInsets.only(top: 8, bottom: 4),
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
            const SizedBox(height: 8),
            // 분류는 칩으로 고르므로 사용처에서 Enter 면 바로 저장한다.
            TextField(
              controller: _merchant,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                labelText: l.merchantLabel,
                prefixIcon: const Icon(Icons.storefront_outlined),
              ),
            ),
            const SizedBox(height: 12),
            CategoryChipField(choice: _category, onSubmitted: (_) => _save()),
            const SizedBox(height: 12),
            DayChips(
              today: ref.watch(currentDayProvider),
              offsets: const [0, -1, -2],
              value: _date,
              onSelected: (d) => setState(() => _date = d),
              leading: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 18),
                // '2026-10-01' 대신 '10월 1일 (목)'.
                label: Text(DateFormat.MMMEd(locale).format(_date)),
                onPressed: _pickDate,
              ),
            ),
            if (!_editing) ...[
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(l.recurringMonthlyExpense),
                value: _recurring,
                onChanged: (v) => setState(() => _recurring = v),
              ),
              if (_recurring)
                TextField(
                  controller: _recurDay,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  onChanged: (_) {
                    if (_recurError != null) setState(() => _recurError = null);
                  },
                  decoration: InputDecoration(
                    labelText: l.recurDayLabel,
                    errorText: _recurError,
                  ),
                ),
            ],
            const SizedBox(height: 16),
            Row(
              children: [
                if (_editing) ...[
                  TextButton.icon(
                    style: TextButton.styleFrom(foregroundColor: scheme.error),
                    icon: const Icon(Icons.delete_outline, size: 18),
                    label: Text(l.commonDelete),
                    onPressed: () =>
                        Navigator.of(context).pop(MoneyFormResult.delete),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: Text(l.commonCancel),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    icon: const Icon(Icons.check, size: 18),
                    label: Text(l.commonSave),
                    onPressed: _save,
                  ),
                ] else
                  Expanded(
                    child: FilledButton(
                      onPressed: _save,
                      child: Text(l.commonSave),
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
