import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/ocr_api_service.dart';
import '../../../core/services/ocr_capture_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../widgets/category_pie.dart';
import '../widgets/expense_form.dart';
import '../widgets/income_form.dart';

class ExpensesScreen extends ConsumerWidget {
  const ExpensesScreen({super.key});

  Future<void> _scanReceipt(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final l = AppLocalizations.of(context)!; // async 이전에 캡처
    if (kIsWeb || !(Platform.isAndroid || Platform.isIOS)) {
      messenger.showSnackBar(SnackBar(content: Text(l.ocrMobileOnly)));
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
            await ref
                .read(expensesRepositoryProvider)
                .insertExpense(
                  amount: (args['amount'] as num?)?.toDouble() ?? 0,
                  category: args['category'] as String?,
                  merchant: args['merchant'] as String?,
                  source: 'ocr',
                );
          } else if (f['name'] == 'add_income') {
            final inc = (args['amount'] as num?)?.toDouble() ?? 0;
            await ref
                .read(expensesRepositoryProvider)
                .insertIncome(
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
        SnackBar(
          content: Text((result['message'] as String?) ?? l.ocrProcessed),
        ),
      );
    } catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(l.ocrFailed)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final month = DateTime.now().toIso8601String().substring(0, 7);
    final expenses = ref.watch(expensesProvider(month));
    final incomes = ref.watch(incomesProvider(month));
    final l = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.expensesTitleOf(month)),
        actions: [
          IconButton(
            icon: const Icon(Icons.remove),
            tooltip: l.tooltipAddExpense,
            onPressed: () => ExpenseFormSheet.show(context, month),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: l.tooltipAddIncome,
            onPressed: () => IncomeFormSheet.show(context, month),
          ),
          IconButton(
            icon: const Icon(Icons.document_scanner),
            tooltip: l.tooltipScan,
            onPressed: () => _scanReceipt(context, ref),
          ),
        ],
      ),
      body: expenses.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(l.loadFailed('$e'))),
        data: (expList) {
          final incList = incomes.asData?.value ?? const [];
          final expSum = expList.fold<double>(
            0,
            (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0),
          );
          final incSum = incList.fold<double>(
            0,
            (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0),
          );
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
            children: [
              Builder(
                builder: (context) {
                  final isDark =
                      Theme.of(context).brightness == Brightness.dark;
                  return Row(
                    children: [
                      _StatTile(
                        icon: Icons.south_west,
                        label: l.incomeLabel,
                        value: incSum,
                        bg: isDark
                            ? const Color(0xFF223B2A)
                            : const Color(0xFFE3F4E6),
                        fg: isDark
                            ? const Color(0xFF8FD9A8)
                            : const Color(0xFF1B7A38),
                      ),
                      const SizedBox(width: 8),
                      _StatTile(
                        icon: Icons.north_east,
                        label: l.expenseLabel,
                        value: expSum,
                        bg: isDark
                            ? const Color(0xFF43292B)
                            : const Color(0xFFFDE9E7),
                        fg: isDark
                            ? const Color(0xFFF2B8B5)
                            : const Color(0xFFB3261E),
                      ),
                      const SizedBox(width: 8),
                      _StatTile(
                        icon: Icons.account_balance_wallet,
                        label: l.balanceLabel,
                        value: incSum - expSum,
                        bg: Theme.of(context).colorScheme.primaryContainer,
                        fg: Theme.of(context).colorScheme.onPrimaryContainer,
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 8),
              CategoryPie(expenses: expList),
              const SizedBox(height: 8),
              Text(
                l.expenseListSection,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (expList.isEmpty) ListTile(title: Text(l.expensesEmpty)),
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

  /// 카테고리 문자열(한/영)로 아이콘 매핑. 미지정은 영수증 아이콘.
  static IconData _categoryIcon(String? c) {
    if (c == null || c.isEmpty) return Icons.receipt_long;
    final s = c.toLowerCase();
    bool has(List<String> keys) => keys.any(s.contains);
    if (has(['식', '카페', '커피', 'food', 'meal', 'coffee', 'cafe'])) {
      return Icons.restaurant;
    }
    if (has(['교통', '주유', 'transport', 'bus', 'taxi', 'fuel'])) {
      return Icons.directions_bus;
    }
    if (has(['쇼핑', '의류', 'shopping', 'cloth'])) return Icons.shopping_bag;
    if (has(['의료', '병원', '약국', 'medical', 'health'])) {
      return Icons.local_hospital;
    }
    if (has(['문화', '여가', '영화', 'movie', 'entertain', 'leisure'])) {
      return Icons.movie;
    }
    if (has(['주거', '관리', '월세', 'rent', 'house'])) return Icons.home;
    if (has(['통신', 'phone', 'internet'])) return Icons.wifi;
    if (has(['교육', '책', 'edu', 'book'])) return Icons.school;
    return Icons.receipt_long;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = expense['id'] as int;
    final scheme = Theme.of(context).colorScheme;
    final category = expense['category'] as String?;
    final subtitle = [
      if (category != null && category.isNotEmpty) category,
      expense['date'] as String? ?? '',
    ].join(' · ');
    // Dismissible+비동기 provider 갱신 조합은 'still part of the tree' 예외를 유발해
    // 캘린더와 동일한 팝업 메뉴 방식으로 통일.
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            color: scheme.secondaryContainer.withValues(alpha: 0.55),
          ),
          child: Icon(
            _categoryIcon(category),
            size: 20,
            color: scheme.onSecondaryContainer,
          ),
        ),
        title: Text(
          expense['merchant'] as String? ??
              category ??
              AppLocalizations.of(context)!.expenseLabel,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(subtitle, style: const TextStyle(fontSize: 12)),
        onTap: () => _editDialog(context, ref),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '-${AppLocalizations.of(context)!.amountWon((expense['amount'] as num?)?.round() ?? 0)}',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: scheme.error,
              ),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'delete') {
                  await ref.read(expensesRepositoryProvider).deleteExpense(id);
                  ref.invalidate(expensesProvider(month));
                } else if (value == 'edit') {
                  await _editDialog(context, ref);
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  child: Text(AppLocalizations.of(context)!.commonEdit),
                ),
                PopupMenuItem(
                  value: 'delete',
                  child: Text(AppLocalizations.of(context)!.commonDelete),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editDialog(BuildContext context, WidgetRef ref) async {
    final amountCtrl = TextEditingController(
      text: '${(expense['amount'] as num?)?.round() ?? 0}',
    );
    final merchantCtrl = TextEditingController(
      text: expense['merchant'] as String? ?? '',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(AppLocalizations.of(context)!.editExpense),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: amountCtrl,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.amountLabel,
              ),
            ),
            TextField(
              controller: merchantCtrl,
              decoration: InputDecoration(
                labelText: AppLocalizations.of(context)!.merchantLabel,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(AppLocalizations.of(context)!.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(AppLocalizations.of(context)!.commonSave),
          ),
        ],
      ),
    );
    if (saved == true) {
      await ref
          .read(expensesRepositoryProvider)
          .updateExpense(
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

/// 월 요약 스탯 타일(수입·지출·잔액). 각 항목을 틴트 배경으로 구분.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.bg,
    required this.fg,
  });

  final IconData icon;
  final String label;
  final double value;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(icon, size: 16, color: fg),
            const SizedBox(height: 6),
            Text(
              label,
              style: TextStyle(fontSize: 11, color: fg.withValues(alpha: 0.8)),
            ),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                AppLocalizations.of(context)!.amountWon(value.round()),
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: fg,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
