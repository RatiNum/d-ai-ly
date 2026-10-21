import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/date_keys.dart';
import '../../../core/utils/thousands_input_formatter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/day_chips.dart';
import '../../goals/data/saving_service.dart';
import '../data/quick_money_catalog.dart';
import 'category_chips.dart';
import 'money_actions.dart';

/// 수입 폼 시트 — 새 수입 추가(정기 수입·저축 자동 배분 연동)와 기존 수입 수정.
///
/// 수정 모드([income] 있음)는 금액·분류·메모·날짜를 채워 보여 주고 하단에 삭제 버튼을 둔다.
/// 분류는 간편 입력의 분류 칩으로 고르고(다른 이름은 '직접 입력'), 날짜는 버튼 옆
/// '오늘·어제·그제' 칩으로 바로 고른다.
/// 금액을 고치면 그 수입이 저축 목표에 넣은 돈을 빼고 새 금액으로 다시 나눈다(배분
/// 기록이 있는 수입만 — [SavingService.reallocateIncome]).
class IncomeFormSheet extends ConsumerStatefulWidget {
  const IncomeFormSheet({super.key, required this.month, this.income});

  final String month;

  /// 수정할 수입 행(incomes 테이블). null 이면 추가 모드.
  final Map<String, dynamic>? income;

  static Future<MoneyFormResult?> show(
    BuildContext context,
    String month, {
    Map<String, dynamic>? income,
  }) {
    return showModalBottomSheet<MoneyFormResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => IncomeFormSheet(month: month, income: income),
    );
  }

  @override
  ConsumerState<IncomeFormSheet> createState() => _IncomeFormSheetState();
}

class _IncomeFormSheetState extends ConsumerState<IncomeFormSheet> {
  late final TextEditingController _amount = TextEditingController(
    text: widget.income == null
        ? ''
        : ThousandsInputFormatter.format(
            (widget.income!['amount'] as num?)?.round() ?? 0,
          ),
  );
  late final CategoryChoice _category = CategoryChoice(
    QuickMoneyKind.income,
    widget.income?['category'] as String?,
    editing: _editing,
  );

  /// 간편 입력이 남긴 메모('10월 월급')도 여기서 보고 고친다.
  late final TextEditingController _memo = TextEditingController(
    text: widget.income?['memo'] as String? ?? '',
  );
  final _recurDay = TextEditingController();
  bool _recurring = false;
  late DateTime _date = _initialDate();

  bool get _editing => widget.income != null;

  /// 수정하는 수입이 저축 목표에 넣은 돈 — 금액 칸 아래 안내.
  late final Future<SavingReceipt?> _receipt = _editing
      ? ref.read(savingServiceProvider).receiptOf(widget.income!['id'] as int)
      : Future.value(null);

  DateTime _initialDate() {
    final raw = widget.income?['date'] as String?;
    final parsed = raw == null ? null : DateTime.tryParse(raw);
    return parsed ?? ref.read(currentDayProvider);
  }

  @override
  void dispose() {
    _amount.dispose();
    _category.dispose();
    _memo.dispose();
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
    final memo = _memo.text.trim();
    final repo = ref.read(expensesRepositoryProvider);
    final date = ymd(_date);
    if (_editing) {
      final id = widget.income!['id'] as int;
      final l = AppLocalizations.of(context)!;
      final messenger = ScaffoldMessenger.of(context);
      await repo.updateIncome(
        id,
        amount: amount,
        category: category.isEmpty ? null : category,
        clearCategory: category.isEmpty,
        date: date,
        memo: memo.isEmpty ? null : memo,
        clearMemo: memo.isEmpty,
      );
      final oldMonth = (widget.income!['date'] as String?)?.substring(0, 7);
      if (oldMonth != null && oldMonth != date.substring(0, 7)) {
        invalidateMoneyRelated(ref, month: oldMonth, expense: false);
      }
      invalidateMoneyRelated(ref, month: date.substring(0, 7), expense: false);
      final oldAmount = (widget.income!['amount'] as num?)?.toDouble();
      if (oldAmount != amount) {
        final moved = await ref
            .read(savingServiceProvider)
            .reallocateIncome(id, amount);
        if (moved != null) {
          invalidateTaskRelated(ref); // 목표 완료가 바뀔 수 있다 → XP 포함
          showAppSnack(
            messenger,
            l.incomeSavingReallocated(
              l.amountWon(moved.before.total.round()),
              l.amountWon((moved.after?.total ?? 0).round()),
            ),
          );
        }
      }
    } else {
      final id = await repo.insertIncome(
        amount: amount,
        category: category.isEmpty ? null : category,
        date: date,
        isRecurring: _recurring ? 1 : 0,
        recurDay: recurDay,
        memo: memo.isEmpty ? null : memo,
      );
      invalidateMoneyRelated(ref, month: date.substring(0, 7), expense: false);
      final receipt = await ref
          .read(savingServiceProvider)
          .allocateIncomeTracked(amount, incomeId: id);
      if (receipt != null) {
        invalidateTaskRelated(ref); // 목표 완료 가능 → XP 포함
      }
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
              _editing ? l.editIncome : l.addIncomeTitle,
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
            FutureBuilder<SavingReceipt?>(
              future: _receipt,
              builder: (context, snap) {
                final receipt = snap.data;
                if (receipt == null) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6, left: 12, right: 12),
                  child: Text(
                    keepAll(
                      l.incomeEditSavingNote(
                        l.amountWon(receipt.total.round()),
                      ),
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                );
              },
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
            CategoryChipField(
              choice: _category,
              textInputAction: TextInputAction.next,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _memo,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _save(),
              decoration: InputDecoration(
                labelText: l.incomeMemoLabel,
                prefixIcon: const Icon(Icons.edit_note_rounded),
              ),
            ),
            const SizedBox(height: 12),
            DayChips(
              today: ref.watch(currentDayProvider),
              offsets: const [0, -1, -2],
              value: _date,
              onSelected: (d) => setState(() => _date = d),
              leading: OutlinedButton.icon(
                icon: const Icon(Icons.calendar_today, size: 18),
                label: Text(DateFormat.MMMEd(locale).format(_date)),
                onPressed: _pickDate,
              ),
            ),
            if (!_editing) ...[
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: Text(l.recurringMonthlyIncome),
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
