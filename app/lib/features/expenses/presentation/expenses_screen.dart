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

/// 수입 틴트(bg, fg) — 밝기별.
(Color, Color) incomeTint(bool isDark) => isDark
    ? (const Color(0xFF223B2A), const Color(0xFF8FD9A8))
    : (const Color(0xFFE3F4E6), const Color(0xFF1B7A38));

/// 지출 틴트(bg, fg) — 밝기별.
(Color, Color) expenseTint(bool isDark) => isDark
    ? (const Color(0xFF43292B), const Color(0xFFF2B8B5))
    : (const Color(0xFFFDE9E7), const Color(0xFFB3261E));

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  /// 내역 필터: all | income | expense. 수입/지출 타일 탭으로 토글.
  String _filter = 'all';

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
  Widget build(BuildContext context) {
    final month = DateTime.now().toIso8601String().substring(0, 7);
    final expenses = ref.watch(expensesProvider(month));
    final incomes = ref.watch(incomesProvider(month));
    final l = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        title: Text(l.expensesTitleOf(month)),
        actions: [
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
          final scheme = Theme.of(context).colorScheme;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final (incBg, incFg) = incomeTint(isDark);
          final (expBg, expFg) = expenseTint(isDark);

          // 전체 내역: kind 태그 후 날짜(동일 날짜는 등록순) 내림차순 병합.
          final merged =
              <Map<String, dynamic>>[
                for (final e in expList) {'kind': 'expense', ...e},
                for (final e in incList) {'kind': 'income', ...e},
              ]..sort((a, b) {
                final d = ((b['date'] as String?) ?? '').compareTo(
                  (a['date'] as String?) ?? '',
                );
                if (d != 0) return d;
                return ((b['created_at'] as String?) ?? '').compareTo(
                  (a['created_at'] as String?) ?? '',
                );
              });

          final sectionTitle = switch (_filter) {
            'income' => l.incomeListSection,
            'expense' => l.expenseListSection,
            _ => l.allListSection,
          };

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 120),
            children: [
              // 잔액 히어로 타일(전체 폭)
              Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: scheme.surface.withValues(alpha: 0.35),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet,
                        size: 22,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l.balanceLabel,
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onPrimaryContainer.withValues(
                              alpha: 0.8,
                            ),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l.amountWon((incSum - expSum).round()),
                          style: TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // 수입/지출 타일 — 탭하면 해당 내역만 필터
              Row(
                children: [
                  _StatTile(
                    icon: Icons.south_west,
                    label: l.incomeLabel,
                    value: incSum,
                    bg: incBg,
                    fg: incFg,
                    selected: _filter == 'income',
                    onTap: () => setState(
                      () => _filter = _filter == 'income' ? 'all' : 'income',
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatTile(
                    icon: Icons.north_east,
                    label: l.expenseLabel,
                    value: expSum,
                    bg: expBg,
                    fg: expFg,
                    selected: _filter == 'expense',
                    onTap: () => setState(
                      () => _filter = _filter == 'expense' ? 'all' : 'expense',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              // 등록 버튼(명확한 CTA)
              Row(
                children: [
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: incBg,
                        foregroundColor: incFg,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: Text(
                        l.addIncomeBtn,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      onPressed: () => IncomeFormSheet.show(context, month),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: expBg,
                        foregroundColor: expFg,
                        padding: const EdgeInsets.symmetric(vertical: 13),
                      ),
                      icon: const Icon(Icons.remove_rounded, size: 20),
                      label: Text(
                        l.addExpenseBtn,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                        ),
                      ),
                      onPressed: () => ExpenseFormSheet.show(context, month),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (_filter != 'income') CategoryPie(expenses: expList),
              const SizedBox(height: 8),
              Text(
                sectionTitle,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (_filter == 'expense') ...[
                if (expList.isEmpty) ListTile(title: Text(l.expensesEmpty)),
                for (final e in expList) _ExpenseTile(expense: e, month: month),
              ] else if (_filter == 'income') ...[
                if (incList.isEmpty) ListTile(title: Text(l.incomesEmpty)),
                for (final e in incList) _IncomeTile(income: e, month: month),
              ] else ...[
                if (merged.isEmpty) ListTile(title: Text(l.historyEmpty)),
                for (final e in merged)
                  if (e['kind'] == 'income')
                    _IncomeTile(income: e, month: month)
                  else
                    _ExpenseTile(expense: e, month: month),
              ],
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

/// 수입 내역 타일(+금액, 초록 틴트). 팝업으로 삭제만 지원.
class _IncomeTile extends ConsumerWidget {
  const _IncomeTile({required this.income, required this.month});

  final Map<String, dynamic> income;
  final String month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final id = income['id'] as int;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (bg, fg) = incomeTint(isDark);
    final recurring = income['is_recurring'] == 1;

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            color: bg,
          ),
          child: Icon(Icons.payments, size: 20, color: fg),
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                (income['category'] as String?) ?? l.incomeLabel,
                style: const TextStyle(fontWeight: FontWeight.w600),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            if (recurring) ...[
              const SizedBox(width: 6),
              Icon(
                Icons.repeat,
                size: 14,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ],
          ],
        ),
        subtitle: Text(
          income['date'] as String? ?? '',
          style: const TextStyle(fontSize: 12),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '+${l.amountWon((income['amount'] as num?)?.round() ?? 0)}',
              style: TextStyle(fontWeight: FontWeight.w700, color: fg),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'delete') {
                  await ref.read(expensesRepositoryProvider).deleteIncome(id);
                  ref.invalidate(incomesProvider(month));
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(value: 'delete', child: Text(l.commonDelete)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// 월 요약 스탯 타일(수입·지출). 탭 필터 + 선택 테두리.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.bg,
    required this.fg,
    this.selected = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final double value;
  final Color bg;
  final Color fg;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              // 선택 시 테두리(투명 테두리로 레이아웃 흔들림 방지)
              border: Border.all(
                color: selected ? fg : Colors.transparent,
                width: 2,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(icon, size: 16, color: fg),
                    const Spacer(),
                    if (selected) Icon(Icons.filter_alt, size: 14, color: fg),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 11,
                    color: fg.withValues(alpha: 0.8),
                  ),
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
        ),
      ),
    );
  }
}
