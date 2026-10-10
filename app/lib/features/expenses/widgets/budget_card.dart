import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/thousands_input_formatter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/home_refresh.dart';

/// budgets 테이블 전체(전체 월 예산 + 카테고리별). 편집 시트 저장 후 invalidate.
final budgetsProvider = FutureProvider<List<Map<String, dynamic>>>((ref) async {
  return ref.watch(expensesRepositoryProvider).getBudgets();
});

/// 사용률 → 의미색. 80% 미만은 안전(primary), 80~100%는 주의(tertiary),
/// 초과는 경고(error) — 뱅크샐러드식 3단계 신호.
Color _usageColor(double ratio, ColorScheme scheme) {
  if (ratio > 1.0) return scheme.error;
  if (ratio >= 0.8) return scheme.tertiary;
  return scheme.primary;
}

/// 이번 달 예산 카드: 전체 예산 진행 바 + 카테고리 미니 바(최대 3).
/// 예산 미설정 시엔 카드 대신 설정 유도 칩만 노출한다.
class BudgetCard extends ConsumerWidget {
  const BudgetCard({super.key, required this.expenses});

  /// 이번 달 지출 rows(화면이 이미 watch 중인 목록 재사용 — 중복 쿼리 방지).
  final List<Map<String, dynamic>> expenses;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final budgets = ref.watch(budgetsProvider).asData?.value;
    // 로딩·오류 중엔 자리 차지 없이 숨김(로컬 DB라 순간 로딩).
    if (budgets == null) return const SizedBox.shrink();

    Map<String, dynamic>? overall;
    for (final b in budgets) {
      if (b['category'] == null) {
        overall = b;
        break;
      }
    }

    // 예산 미설정 → 카드 대신 유도 칩.
    if (overall == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 2, bottom: 2),
        child: Align(
          alignment: Alignment.centerLeft,
          child: ActionChip(
            avatar: Icon(
              Icons.savings_outlined,
              size: 18,
              color: scheme.primary,
            ),
            label: Text(l.budgetSetCta),
            onPressed: () => BudgetEditSheet.show(context, budgets),
          ),
        ),
      );
    }

    final budget = (overall['amount'] as num?)?.toDouble() ?? 0;
    // 카테고리별 지출 합계(카테고리 예산 미니 바와 공유).
    final spentBy = <String, double>{};
    var spent = 0.0;
    for (final e in expenses) {
      final amt = (e['amount'] as num?)?.toDouble() ?? 0;
      spent += amt;
      final cat = e['category'] as String?;
      if (cat != null) spentBy[cat] = (spentBy[cat] ?? 0) + amt;
    }
    final ratio = budget > 0 ? spent / budget : 0.0;
    final over = ratio > 1.0;
    final barColor = _usageColor(ratio, scheme);

    // 카테고리 예산: 사용률 내림차순(초과 우선) 최대 3개.
    final catBudgets = [
      for (final b in budgets)
        if (b['category'] != null)
          (
            category: b['category'] as String,
            budget: (b['amount'] as num?)?.toDouble() ?? 0,
          ),
    ];
    final catRows = [
      for (final c in catBudgets)
        if (c.budget > 0)
          (category: c.category, ratio: (spentBy[c.category] ?? 0) / c.budget),
    ]..sort((a, b) => b.ratio.compareTo(a.ratio));
    final topCats = catRows.take(3).toList();

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => BudgetEditSheet.show(context, budgets),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    l.budgetSectionTitle,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  // 탭 편집 가능함을 암시하는 저채도 아이콘.
                  Icon(
                    Icons.edit_outlined,
                    size: 16,
                    color: scheme.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: l.amountWon(spent.round()),
                      // 카드 제목(16)보다 한 단계 크게 — 이 카드의 초점은 쓴 금액이다.
                      style: AppType.size(tt.titleLarge).copyWith(
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                        color: over ? scheme.error : scheme.onSurface,
                      ),
                    ),
                    TextSpan(
                      text: ' / ${l.amountWon(budget.round())}',
                      style: AppType.size(tt.bodySmall).copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              ClipRRect(
                borderRadius: BorderRadius.circular(AppRadius.full),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0.0, 1.0),
                  minHeight: 10,
                  color: barColor,
                  backgroundColor: scheme.surfaceContainerHighest,
                ),
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  Text(
                    '${(ratio * 100).round()}%',
                    style: AppType.size(tt.bodySmall).copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const Spacer(),
                  if (over)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 13,
                          color: scheme.error,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          l.budgetOverLabel,
                          style: AppType.size(tt.bodySmall).copyWith(
                            fontWeight: FontWeight.w700,
                            color: scheme.error,
                          ),
                        ),
                      ],
                    )
                  else
                    Text(
                      l.budgetRemaining((budget - spent).round()),
                      style: AppType.size(tt.bodySmall).copyWith(
                        color: scheme.onSurfaceVariant,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                ],
              ),
              if (topCats.isNotEmpty) ...[
                const SizedBox(height: 12),
                for (final c in topCats)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 72,
                          child: Text(
                            c.category,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: AppType.size(
                              tt.bodySmall,
                            ).copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(AppRadius.full),
                            child: LinearProgressIndicator(
                              value: c.ratio.clamp(0.0, 1.0),
                              minHeight: 6,
                              color: _usageColor(c.ratio, scheme),
                              backgroundColor: scheme.surfaceContainerHighest,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        SizedBox(
                          width: 40,
                          child: Text(
                            '${(c.ratio * 100).round()}%',
                            textAlign: TextAlign.right,
                            style: AppType.size(tt.labelSmall).copyWith(
                              fontWeight: c.ratio > 1.0
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                              color: c.ratio > 1.0
                                  ? scheme.error
                                  : scheme.onSurfaceVariant,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 예산 편집 시트: 전체 월 예산 + 카테고리별 예산 목록(추가/삭제).
class BudgetEditSheet extends ConsumerStatefulWidget {
  const BudgetEditSheet({super.key, required this.budgets});

  /// 현재 저장된 budgets rows — 카드가 이미 들고 있어 재조회 없이 초기값으로 사용.
  final List<Map<String, dynamic>> budgets;

  static Future<void> show(
    BuildContext context,
    List<Map<String, dynamic>> budgets,
  ) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => BudgetEditSheet(budgets: budgets),
    );
  }

  @override
  ConsumerState<BudgetEditSheet> createState() => _BudgetEditSheetState();
}

class _BudgetEditSheetState extends ConsumerState<BudgetEditSheet> {
  final _overall = TextEditingController();
  final List<({TextEditingController name, TextEditingController amount})>
  _rows = [];

  /// 저장 시 목록에서 사라진 카테고리를 delete 하기 위한 원본 스냅샷.
  final Set<String> _initialCategories = {};

  @override
  void initState() {
    super.initState();
    for (final b in widget.budgets) {
      final cat = b['category'] as String?;
      final amount = (b['amount'] as num?)?.round() ?? 0;
      if (cat == null) {
        if (amount > 0) _overall.text = ThousandsInputFormatter.format(amount);
      } else {
        _initialCategories.add(cat);
        _rows.add((
          name: TextEditingController(text: cat),
          amount: TextEditingController(
            text: ThousandsInputFormatter.format(amount),
          ),
        ));
      }
    }
  }

  @override
  void dispose() {
    _overall.dispose();
    for (final r in _rows) {
      r.name.dispose();
      r.amount.dispose();
    }
    super.dispose();
  }

  double? _parse(TextEditingController c) =>
      // 콤마 포맷터가 붙어 있으므로 파싱 전에 구분자 제거.
      double.tryParse(c.text.replaceAll(',', '').trim());

  Future<void> _save() async {
    final repo = ref.read(expensesRepositoryProvider);
    final overall = _parse(_overall);
    // 비우면 예산 해제로 간주(카드 → 유도 칩 복귀).
    if (overall != null && overall > 0) {
      await repo.upsertOverallBudget(overall);
    } else {
      await repo.deleteOverallBudget();
    }
    final newCats = <String, double>{};
    for (final r in _rows) {
      final name = r.name.text.trim();
      final amt = _parse(r.amount);
      if (name.isNotEmpty && amt != null && amt > 0) newCats[name] = amt;
    }
    for (final c in _initialCategories) {
      if (!newCats.containsKey(c)) await repo.deleteCategoryBudget(c);
    }
    for (final e in newCats.entries) {
      await repo.upsertCategoryBudget(e.key, e.value);
    }
    ref.invalidate(budgetsProvider);
    notifyMoneyChanged(); // 위젯의 '지출 / 예산' 표기도 함께 갱신
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      child: SingleChildScrollView(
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
              l.budgetEditTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _overall,
              keyboardType: TextInputType.number,
              inputFormatters: [ThousandsInputFormatter()],
              decoration: InputDecoration(labelText: l.budgetOverallLabel),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text(
                  l.budgetCategorySection,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                TextButton.icon(
                  icon: const Icon(Icons.add_rounded, size: 18),
                  label: Text(l.budgetAddCategory),
                  onPressed: () => setState(
                    () => _rows.add((
                      name: TextEditingController(),
                      amount: TextEditingController(),
                    )),
                  ),
                ),
              ],
            ),
            for (var i = 0; i < _rows.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      flex: 5,
                      child: TextField(
                        controller: _rows[i].name,
                        decoration: InputDecoration(
                          labelText: l.categoryHintExpense,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      flex: 4,
                      child: TextField(
                        controller: _rows[i].amount,
                        keyboardType: TextInputType.number,
                        inputFormatters: [ThousandsInputFormatter()],
                        decoration: InputDecoration(labelText: l.amountLabel),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 20),
                      color: scheme.onSurfaceVariant,
                      tooltip: l.commonDelete,
                      onPressed: () => setState(() {
                        final r = _rows.removeAt(i);
                        r.name.dispose();
                        r.amount.dispose();
                      }),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: FilledButton(onPressed: _save, child: Text(l.commonSave)),
            ),
          ],
        ),
      ),
    );
  }
}
