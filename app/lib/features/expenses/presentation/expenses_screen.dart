import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/services/ocr_api_service.dart';
import '../../../core/services/ocr_capture_service.dart';
import '../../../core/utils/thousands_input_formatter.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../widgets/budget_card.dart';
import '../widgets/category_pie.dart';
import '../widgets/expense_form.dart';
import '../widgets/income_form.dart';
import '../widgets/monthly_trend.dart';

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

  /// 조회 기준 월 앵커 — 과거 월 조회 지원(provider 가 month family 라 상태만 바꾸면 됨).
  DateTime _anchor = DateTime.now();

  static String _ym(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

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
          // LLM 출력은 무검증 신뢰 금지 — 금액이 없거나 0 이하면 스킵(수동 폼과
          // 동일 불변식, 0원 쓰레기 행·파이 NaN 방지).
          final amount = (args['amount'] as num?)?.toDouble() ?? 0;
          if (amount <= 0) continue;
          if (f['name'] == 'add_expense') {
            await ref
                .read(expensesRepositoryProvider)
                .insertExpense(
                  amount: amount,
                  category: args['category'] as String?,
                  merchant: args['merchant'] as String?,
                  source: 'ocr',
                );
          } else if (f['name'] == 'add_income') {
            await ref
                .read(expensesRepositoryProvider)
                .insertIncome(
                  amount: amount,
                  category: args['category'] as String?,
                );
            if (await ref.read(savingServiceProvider).allocateIncome(amount)) {
              ref.invalidate(activeGoalsProvider);
            }
          }
        }
        final month = DateTime.now().toIso8601String().substring(0, 7);
        ref.invalidate(expensesProvider(month));
        ref.invalidate(incomesProvider(month)); // add_income 결과도 반영
        notifyMoneyChanged();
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

  /// 날짜 그룹 헤더 라벨: 오늘/어제는 상대 표기, 그 외는 M월 N일.
  String _dateLabel(AppLocalizations l, String date) {
    final now = DateTime.now();
    final today = now.toIso8601String().substring(0, 10);
    final yesterday = now
        .subtract(const Duration(days: 1))
        .toIso8601String()
        .substring(0, 10);
    if (date == today) return l.todayLabel;
    if (date == yesterday) return l.yesterdayLabel;
    final parts = date.split('-');
    final m = parts.length > 1 ? int.tryParse(parts[1]) : null;
    final d = parts.length > 2 ? int.tryParse(parts[2]) : null;
    if (m == null || d == null) return date; // 비정상 날짜는 원문 유지
    return l.dateHeaderMd(m, d);
  }

  /// 날짜가 바뀌는 지점에 그룹 헤더(라벨 + 일별 순합계)를 끼워 넣은 내역 위젯 목록.
  List<Widget> _historyWithHeaders({
    required AppLocalizations l,
    required List<Map<String, dynamic>> items,
    required String month,
    required Map<String, Color> tintMap,
  }) {
    // 일별 순합계(수입-지출) 선계산.
    final netByDate = <String, double>{};
    for (final e in items) {
      final date = (e['date'] as String?) ?? '';
      final amount = (e['amount'] as num?)?.toDouble() ?? 0;
      netByDate[date] =
          (netByDate[date] ?? 0) + (e['kind'] == 'income' ? amount : -amount);
    }

    final widgets = <Widget>[];
    String? lastDate;
    for (final e in items) {
      final date = (e['date'] as String?) ?? '';
      if (date != lastDate) {
        lastDate = date;
        widgets.add(
          _DateHeader(label: _dateLabel(l, date), net: netByDate[date] ?? 0),
        );
      }
      widgets.add(
        e['kind'] == 'income'
            ? _IncomeTile(income: e, month: month)
            : _ExpenseTile(
                expense: e,
                month: month,
                tint: tintMap[e['category'] as String?],
              ),
      );
    }
    return widgets;
  }

  @override
  Widget build(BuildContext context) {
    final month = _ym(_anchor);
    final isCurrentMonth =
        month == DateTime.now().toIso8601String().substring(0, 7);
    final prevMonth = _ym(DateTime(_anchor.year, _anchor.month - 1, 1));
    final expenses = ref.watch(expensesProvider(month));
    final incomes = ref.watch(incomesProvider(month));
    // 전월 대비 델타용 — family 재사용이라 추가 비용 낮음.
    final prevExpenses = ref.watch(expensesProvider(prevMonth));
    final prevIncomes = ref.watch(incomesProvider(prevMonth));
    final l = AppLocalizations.of(context)!;

    return Scaffold(
      appBar: AppBar(
        // 월 이동 셀렉터(‹ 제목 ›) — 과거 월 조회 지원, 미래 월은 차단.
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              icon: const Icon(Icons.chevron_left),
              iconSize: 22,
              onPressed: () => setState(
                () => _anchor = DateTime(_anchor.year, _anchor.month - 1, 1),
              ),
            ),
            Text(l.expensesTitleOf(month)),
            IconButton(
              icon: const Icon(Icons.chevron_right),
              iconSize: 22,
              // 현재 월이면 null → 자동 disabled 톤.
              onPressed: isCurrentMonth
                  ? null
                  : () => setState(
                      () =>
                          _anchor = DateTime(_anchor.year, _anchor.month + 1, 1),
                    ),
            ),
          ],
        ),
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
          double sumOf(List<Map<String, dynamic>> list) => list.fold<double>(
            0,
            (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0),
          );
          final expSum = sumOf(expList);
          final incSum = sumOf(incList);
          // 전월 데이터가 없거나(로딩) 0건이면 델타 줄 자체를 숨긴다.
          final prevExpList = prevExpenses.asData?.value;
          final prevIncList = prevIncomes.asData?.value;
          final expDelta = (prevExpList == null || prevExpList.isEmpty)
              ? null
              : expSum - sumOf(prevExpList);
          final incDelta = (prevIncList == null || prevIncList.isEmpty)
              ? null
              : incSum - sumOf(prevIncList);
          final scheme = Theme.of(context).colorScheme;
          final isDark = Theme.of(context).brightness == Brightness.dark;
          final (incBg, incFg) = incomeTint(isDark);
          final (expBg, expFg) = expenseTint(isDark);
          // 파이 팔레트와 동기화된 카테고리 틴트(리스트 칩 ↔ 범례 색점 일치).
          final tintMap = CategoryPie.colorMap(
            expList,
            isDark: isDark,
            otherLabel: l.otherCategory,
          );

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
          // 필터 상태에서도 같은 그룹핑을 쓰도록 병합 목록에서 파생.
          final displayItems = switch (_filter) {
            'expense' => merged.where((e) => e['kind'] == 'expense').toList(),
            'income' => merged.where((e) => e['kind'] == 'income').toList(),
            _ => merged,
          };

          final sectionTitle = switch (_filter) {
            'income' => l.incomeListSection,
            'expense' => l.expenseListSection,
            _ => l.allListSection,
          };
          final balance = (incSum - expSum).round();
          final nf = NumberFormat.decimalPattern(
            Localizations.localeOf(context).toString(),
          );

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
                    Expanded(
                      child: Column(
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
                          // 토스식 금액 타이포: 큰 고정폭 숫자 + 작은 통화 접미사.
                          // 마이너스 잔액도 잉크 유지(경고색 금지).
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerLeft,
                            child: Text.rich(
                              TextSpan(
                                children: [
                                  TextSpan(
                                    text: nf.format(balance),
                                    style: TextStyle(
                                      fontSize: 28,
                                      fontWeight: FontWeight.w800,
                                      height: 1.1,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                      color: scheme.onPrimaryContainer,
                                    ),
                                  ),
                                  TextSpan(
                                    text: l.wonSuffix,
                                    style: TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.onPrimaryContainer
                                          .withValues(alpha: 0.75),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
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
                    delta: incDelta,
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
                    delta: expDelta,
                    bg: expBg,
                    fg: expFg,
                    selected: _filter == 'expense',
                    onTap: () => setState(
                      () => _filter = _filter == 'expense' ? 'all' : 'expense',
                    ),
                  ),
                ],
              ),
              // 월 예산 카드 — 예산은 '현재' 설정 1세트라 과거 월 조회와는 안 맞아
              // 이번 달 조회 중에만 노출한다.
              if (isCurrentMonth) ...[
                const SizedBox(height: 6),
                BudgetCard(expenses: expList),
              ],
              const SizedBox(height: 10),
              // 등록 버튼(명확한 CTA) — 폼 date 기본값이 오늘이라 과거 월 조회 중엔 숨김.
              if (isCurrentMonth) ...[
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
              ],
              if (_filter != 'income') ...[
                CategoryPie(expenses: expList),
                const SizedBox(height: 8),
                // 지출 전용 차트라 카테고리 카드와 노출 조건을 공유한다.
                MonthlyTrend(anchorMonth: month),
              ],
              const SizedBox(height: 8),
              Text(
                sectionTitle,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              if (displayItems.isEmpty)
                _EmptyHistory(
                  filter: _filter,
                  month: month,
                  showCta: isCurrentMonth,
                )
              else
                ..._historyWithHeaders(
                  l: l,
                  items: displayItems,
                  month: month,
                  tintMap: tintMap,
                ),
            ],
          );
        },
      ),
    );
  }
}

/// 날짜 그룹 헤더: 좌측 상대 날짜 라벨 + 우측 일별 순합계(수입-지출).
class _DateHeader extends StatelessWidget {
  const _DateHeader({required this.label, required this.net});

  final String label;
  final double net;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final n = net.round();
    final sign = n > 0 ? '+' : (n < 0 ? '-' : '');
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
      child: Row(
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const Spacer(),
          Text(
            '$sign${l.amountWon(n.abs())}',
            style: TextStyle(
              fontSize: 12,
              color: scheme.onSurfaceVariant,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

/// 안내형 빈 상태: 아이콘 + 문구 + (필터별) 즉시 등록 버튼.
/// 'all' 필터는 상단 CTA 두 개가 이미 보이므로 버튼 생략(중복 방지).
class _EmptyHistory extends StatelessWidget {
  const _EmptyHistory({
    required this.filter,
    required this.month,
    required this.showCta,
  });

  final String filter;
  final String month;

  /// 과거 월 조회 중엔 CTA 숨김(폼 기본 날짜가 오늘이라 혼동 방지).
  final bool showCta;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final text = switch (filter) {
      'expense' => l.expensesEmpty,
      'income' => l.incomesEmpty,
      _ => l.historyEmpty,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 32),
      child: Column(
        children: [
          Icon(
            Icons.receipt_long_outlined,
            size: 40,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.45),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
          if (showCta && filter != 'all') ...[
            const SizedBox(height: 12),
            TextButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                filter == 'income' ? l.addIncomeBtn : l.addExpenseBtn,
              ),
              onPressed: () => filter == 'income'
                  ? IncomeFormSheet.show(context, month)
                  : ExpenseFormSheet.show(context, month),
            ),
          ],
        ],
      ),
    );
  }
}

class _ExpenseTile extends ConsumerWidget {
  const _ExpenseTile({required this.expense, required this.month, this.tint});

  final Map<String, dynamic> expense;
  final String month;

  /// 파이 팔레트와 동기화된 카테고리 틴트. null 이면 기본 칩 폴백.
  final Color? tint;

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
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final category = expense['category'] as String?;
    final t = tint;
    // 날짜는 그룹 헤더가 담당 — subtitle 은 카테고리만.
    return Card(
      margin: const EdgeInsets.symmetric(vertical: 6),
      child: ListTile(
        leading: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(13),
            color: t != null
                ? t.withValues(alpha: isDark ? 0.26 : 0.14)
                : scheme.secondaryContainer.withValues(alpha: 0.55),
          ),
          child: Icon(
            _categoryIcon(category),
            size: 20,
            color: t ?? scheme.onSecondaryContainer,
          ),
        ),
        title: Text(
          expense['merchant'] as String? ??
              category ??
              AppLocalizations.of(context)!.expenseLabel,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: (category != null && category.isNotEmpty)
            ? Text(category, style: const TextStyle(fontSize: 12))
            : null,
        onTap: () => _editDialog(context, ref),
        onLongPress: () => _showActions(context, ref),
        // 금액 단독 트레일링 — 케밥 제거로 정렬 리듬 유지(액션은 롱프레스 시트).
        trailing: Text(
          '-${AppLocalizations.of(context)!.amountWon((expense['amount'] as num?)?.round() ?? 0)}',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: scheme.error,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  /// 롱프레스 액션 시트. Dismissible+비동기 provider 갱신 조합은
  /// 'still part of the tree' 예외를 유발해, 시트 pop 이후 repository 를
  /// 호출하는 방식으로 비동기 갱신 문제를 회피한다.
  Future<void> _showActions(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final id = expense['id'] as int;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.edit_outlined),
              title: Text(l.commonEdit),
              onTap: () => Navigator.pop(sheetContext, 'edit'),
            ),
            ListTile(
              leading: const Icon(Icons.delete_outline),
              iconColor: scheme.error,
              textColor: scheme.error,
              title: Text(l.commonDelete),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == 'delete') {
      await ref.read(expensesRepositoryProvider).deleteExpense(id);
      ref.invalidate(expensesProvider(month));
      notifyMoneyChanged();
    } else if (action == 'edit' && context.mounted) {
      await _editDialog(context, ref);
    }
  }

  Future<void> _editDialog(BuildContext context, WidgetRef ref) async {
    final amountCtrl = TextEditingController(
      text: ThousandsInputFormatter.format(
        (expense['amount'] as num?)?.round() ?? 0,
      ),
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
              inputFormatters: [ThousandsInputFormatter()],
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
            // 콤마 포맷터가 붙어 있으므로 파싱 전에 구분자 제거.
            amount: double.tryParse(
              amountCtrl.text.replaceAll(',', '').trim(),
            ),
            // 빈 문자열로 덮으면 타일 제목의 category 폴백이 죽는다 — 빈 값은 null.
            merchant: merchantCtrl.text.trim().isEmpty
                ? null
                : merchantCtrl.text.trim(),
          );
      ref.invalidate(expensesProvider(month));
      notifyMoneyChanged();
    }
    amountCtrl.dispose();
    merchantCtrl.dispose();
  }
}

/// 수입 내역 타일(+금액, 초록 틴트). 롱프레스 시트로 삭제만 지원.
class _IncomeTile extends ConsumerWidget {
  const _IncomeTile({required this.income, required this.month});

  final Map<String, dynamic> income;
  final String month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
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
        // 날짜는 그룹 헤더가 담당 — subtitle 제거.
        onLongPress: () => _showActions(context, ref),
        // 금액 단독 트레일링(케밥 제거) — 삭제는 롱프레스 시트로.
        trailing: Text(
          '+${l.amountWon((income['amount'] as num?)?.round() ?? 0)}',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: fg,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ),
    );
  }

  /// 롱프레스 액션 시트(삭제만). 시트 pop 이후 repository 호출로
  /// 비동기 갱신 예외를 회피한다.
  Future<void> _showActions(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final id = income['id'] as int;
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.delete_outline),
              iconColor: scheme.error,
              textColor: scheme.error,
              title: Text(l.commonDelete),
              onTap: () => Navigator.pop(sheetContext, 'delete'),
            ),
          ],
        ),
      ),
    );
    if (action == 'delete') {
      await ref.read(expensesRepositoryProvider).deleteIncome(id);
      ref.invalidate(incomesProvider(month));
      notifyMoneyChanged();
    }
  }
}

/// 월 요약 스탯 타일(수입·지출). 탭 필터 + 선택 테두리 + 전월 대비 델타.
class _StatTile extends StatelessWidget {
  const _StatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.bg,
    required this.fg,
    this.delta,
    this.selected = false,
    this.onTap,
  });

  final IconData icon;
  final String label;
  final double value;

  /// 전월 대비 증감(이번 달 합 - 지난달 합). null 이면 줄 생략.
  final double? delta;
  final Color bg;
  final Color fg;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final d = delta;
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
                    l.amountWon(value.round()),
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: fg,
                      // 필터 토글 시 숫자 폭 흔들림 제거.
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ),
                // 전월 대비 델타 — 타일 fg 알파 변주만 사용(의미색 이중 코딩 방지).
                if (d != null) ...[
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Icon(
                        d >= 0 ? Icons.arrow_upward : Icons.arrow_downward,
                        size: 11,
                        color: fg.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 2),
                      Flexible(
                        child: Text(
                          l.vsLastMonth(d.abs().round()),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 10.5,
                            color: fg.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
