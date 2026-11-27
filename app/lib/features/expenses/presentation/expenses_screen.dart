import 'dart:async' show unawaited;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_lines.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/money_colors.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/swipe_background.dart';
import '../../recurrence/widgets/recurring_suggestion_card.dart';
import '../data/quick_money_catalog.dart';
import '../widgets/budget_card.dart';
import '../widgets/category_pie.dart';
import '../widgets/expense_form.dart';
import '../widgets/frequent_tiles.dart';
import '../widgets/income_form.dart';
import '../widgets/money_actions.dart';
import '../widgets/money_view_widgets.dart';
import '../widgets/monthly_trend.dart';
import '../../../providers/view_mode_provider.dart';
import '../../../shared/view_toggle.dart';
import '../../../shared/layout.dart';
import '../../menu/widgets/app_menu.dart';
import '../../quick/quick_entry.dart';
import '../../../shared/quick/quick_kind_bar.dart';
import '../../onboarding/coach/coach_tour.dart';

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

  /// 지출 달력 뷰에서 고른 날짜, 카테고리 뷰에서 고른 카테고리(다시 탭하면 해제).
  String? _pickedDay;
  String? _pickedCategory;

  /// 뷰를 바꿀 때 새 뷰의 처음으로 맞추려고 스크롤 위치와 요약 영역 높이를 안다.
  final _scroll = ScrollController();
  final _headerKey = GlobalKey();
  static const double _headerTop = 8;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// 뷰 전환 머리가 위에 붙기 시작하는 스크롤 위치(= 그 위 요약 영역의 높이와 위 여백).
  double? _toggleStart() {
    final h = _headerKey.currentContext?.size?.height;
    return h == null ? null : h + _headerTop;
  }

  /// 내려간 채로 뷰를 바꾸면 스크롤 위치가 그대로라 새 뷰의 앞부분이 머리 위로 숨는다
  /// (긴 내역 끝에서 '카테고리'를 누르면 목록 끝만 보였다). 새 뷰의 처음으로 맞춘다.
  void _setView(MoneyView v) {
    ref.read(moneyViewProvider.notifier).set(v);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final start = _toggleStart();
      if (!mounted || start == null || !_scroll.hasClients) return;
      if (_scroll.offset > start) {
        _scroll.jumpTo(start.clamp(0, _scroll.position.maxScrollExtent));
      }
    });
  }

  /// 날짜 그룹 헤더 라벨: 오늘/어제는 상대 표기, 그 외는 M월 N일.
  String _dateLabel(AppLocalizations l, String date) {
    final now = DateTime.now();
    final today = ymd(now);
    final yesterday = ymd(now.subtract(const Duration(days: 1)));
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
    // 이번 달을 보고 있었으면 달이 바뀔 때 새 달로 따라간다(지난 달을 보던 중이면 그대로).
    final today = ref.watch(currentDayProvider);
    ref.listen(currentDayProvider, (prev, next) {
      if (prev != null && ym(_anchor) == ym(prev) && ym(prev) != ym(next)) {
        setState(() {
          _anchor = next;
          _pickedDay = null;
        });
      }
    });
    final month = ym(_anchor);
    final isCurrentMonth = month == ym(today);
    final prevMonth = ym(DateTime(_anchor.year, _anchor.month - 1, 1));
    final expenses = ref.watch(expensesProvider(month));
    final incomes = ref.watch(incomesProvider(month));
    // 전월 대비 델타용 — family 재사용이라 추가 비용 낮음.
    final prevExpenses = ref.watch(expensesProvider(prevMonth));
    final prevIncomes = ref.watch(incomesProvider(prevMonth));
    final l = AppLocalizations.of(context)!;
    final view = ref.watch(moneyViewProvider);

    return Scaffold(
      appBar: AppBar(
        // 다른 탭과 같은 자리의 메뉴(기록하고 돌아보기). 가계부만의 메뉴 항목은 아직 없다.
        leadingWidth: AppMenuButton.leadingWidth,
        leading: const AppMenuButton(),
        // 제목은 다른 탭처럼 이름만 가운데에 둔다(11-27). 예전에는 '‹ 가계부 · 2026-11 ›'을
        // 통째로 제목에 두어, 왼쪽 메뉴 버튼에 밀려 휴대폰 폭에서 30~50px 오른쪽으로
        // 치우쳤다. 달 이동은 캘린더 탭처럼 본문 맨 위 줄이 한다(_MonthBar).
        title: Text(l.navExpenses),
        // 영수증 사진은 어느 탭에서나 같은 아래 입력바의 사진 버튼이 읽는다(11-26).
      ),
      body: Column(
        children: [
          // 달 이동(‹ 2026년 11월 ›) — 지난 달 조회는 되고, 다음 달은 이번 달까지만.
          // 목록 밖에 두어 달을 바꾸는 동안(불러오는 중)에도 사라지지 않는다.
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: _MonthBar(
              month: _anchor,
              onPrev: () => setState(() {
                _anchor = DateTime(_anchor.year, _anchor.month - 1, 1);
                _pickedDay = null;
              }),
              // 이번 달이면 null → 버튼이 흐려진다.
              onNext: isCurrentMonth
                  ? null
                  : () => setState(() {
                      _anchor = DateTime(_anchor.year, _anchor.month + 1, 1);
                      _pickedDay = null;
                    }),
            ),
          ),
          Expanded(
            child: expenses.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text(keepAll(l.loadFailed('$e')))),
              data: (expList) {
                final incList = incomes.valueOrNull ?? const [];
                double sumOf(List<Map<String, dynamic>> list) =>
                    list.fold<double>(
                      0,
                      (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0),
                    );
                final expSum = sumOf(expList);
                final incSum = sumOf(incList);
                // 전월 데이터가 없거나(로딩) 0건이면 델타 줄 자체를 숨긴다.
                final prevExpList = prevExpenses.valueOrNull;
                final prevIncList = prevIncomes.valueOrNull;
                final expDelta = (prevExpList == null || prevExpList.isEmpty)
                    ? null
                    : expSum - sumOf(prevExpList);
                final incDelta = (prevIncList == null || prevIncList.isEmpty)
                    ? null
                    : incSum - sumOf(prevIncList);
                final scheme = Theme.of(context).colorScheme;
                final tt = Theme.of(context).textTheme;
                final money = MoneyColors.of(context);
                final (incBg, incFg) = (money.incomeBg, money.incomeFg);
                final (expBg, expFg) = (money.expenseBg, money.expenseFg);
                // 파이 팔레트와 동기화된 카테고리 틴트(리스트 칩 ↔ 범례 색점 일치).
                final tintMap = CategoryPie.colorMap(
                  expList,
                  palette: money.categories,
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
                  'expense' =>
                    merged.where((e) => e['kind'] == 'expense').toList(),
                  'income' =>
                    merged.where((e) => e['kind'] == 'income').toList(),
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

                return CustomScrollView(
                  controller: _scroll,
                  slivers: [
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, _headerTop, 16, 0),
                      // 높이를 재어 뷰 전환 머리가 붙는 위치를 안다(_toggleStart).
                      sliver: SliverToBoxAdapter(
                        child: Column(
                          key: _headerKey,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            // 잔액 히어로 타일(전체 폭)
                            Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: scheme.primaryContainer,
                                borderRadius: BorderRadius.circular(
                                  AppRadius.lg,
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 46,
                                    height: 46,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: scheme.surface.withValues(
                                        alpha: 0.35,
                                      ),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          l.balanceLabel,
                                          style: AppType.size(tt.bodySmall)
                                              .copyWith(
                                                color: scheme.onPrimaryContainer
                                                    .withValues(alpha: 0.8),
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
                                                  style:
                                                      AppType.size(
                                                        tt.headlineMedium,
                                                      ).copyWith(
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        height: 1.1,
                                                        fontFeatures: const [
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                        color: scheme
                                                            .onPrimaryContainer,
                                                      ),
                                                ),
                                                TextSpan(
                                                  text: l.wonSuffix,
                                                  style:
                                                      AppType.size(
                                                        tt.titleMedium,
                                                      ).copyWith(
                                                        fontWeight:
                                                            FontWeight.w600,
                                                        color: scheme
                                                            .onPrimaryContainer
                                                            .withValues(
                                                              alpha: 0.75,
                                                            ),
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
                            CoachAnchor(
                              id: 'expenses.filter',
                              child: Row(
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
                                      () => _filter = _filter == 'income'
                                          ? 'all'
                                          : 'income',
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
                                      () => _filter = _filter == 'expense'
                                          ? 'all'
                                          : 'expense',
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // 월 예산 카드 — 예산은 '현재' 설정 1세트라 과거 월 조회와는 안 맞아
                            // 이번 달 조회 중에만 노출한다.
                            if (isCurrentMonth) ...[
                              const SizedBox(height: 6),
                              BudgetCard(expenses: expList),
                            ],
                            // 수입·지출 등록은 아래 입력바의 + 가 한다(가계부 탭에서는 지출로 열고 시트
                            // 위 칩으로 수입을 고른다). 11-26 에 여기 있던 두 버튼을 + 하나로 모았다.
                            const SizedBox(height: 8),
                          ],
                        ),
                      ),
                    ),
                    // 뷰 전환은 스크롤해 내려가도 위에 붙어 있다 — 캘린더 탭처럼 언제든 바꿀 수 있게.
                    // 예전에는 요약·예산 아래 목록 한가운데에 있어 내려가면 사라졌다.
                    // 스크롤해 내려가도 위에 붙는다(SliverPersistentHeader 는 키보드·스크린리더
                    // 초점이 와도 화면을 엉뚱하게 굴리지 않는다). 내용이 밑으로 지나가는 동안만
                    // 아래 경계선을 그린다.
                    SliverPersistentHeader(
                      pinned: true,
                      delegate: _PinnedToggle(
                        extent: _PinnedToggle.extentFor(context),
                        background: Theme.of(context).scaffoldBackgroundColor,
                        divider: scheme.outlineVariant,
                        child: CoachAnchor(
                          id: 'expenses.view',
                          child: ViewToggle<MoneyView>(
                            value: view,
                            options: [
                              (
                                MoneyView.list,
                                Icons.receipt_long_outlined,
                                l.moneyViewList,
                              ),
                              (
                                MoneyView.calendar,
                                Icons.calendar_month_outlined,
                                l.moneyViewCalendar,
                              ),
                              (
                                MoneyView.category,
                                Icons.donut_small_outlined,
                                l.moneyViewCategory,
                              ),
                              (
                                MoneyView.weekly,
                                Icons.bar_chart_outlined,
                                l.moneyViewWeekly,
                              ),
                            ],
                            onChanged: _setView,
                          ),
                        ),
                      ),
                    ),
                    SliverPadding(
                      padding: EdgeInsets.fromLTRB(
                        16,
                        6,
                        16,
                        listBottomPadding(context),
                      ),
                      sliver: SliverList.list(
                        children: [
                          if (view == MoneyView.list) ...[
                            // 매달 같은 돈이 보이면 반복 등록을 묻는 카드(이번 달만, 하나씩).
                            if (isCurrentMonth) const RecurringSuggestionCard(),
                            if (_filter != 'income') ...[
                              CategoryPie(expenses: expList),
                              const SizedBox(height: 8),
                              // 지출 전용 차트라 카테고리 카드와 노출 조건을 공유한다.
                              MonthlyTrend(anchorMonth: month),
                            ],
                            const SizedBox(height: 8),
                            Text(
                              sectionTitle,
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            // 자주 쓰는 기록 타일 — 오늘 날짜로 기록하므로 이번 달 조회 중에만,
                            // 내역 필터와 같은 종류만.
                            if (isCurrentMonth)
                              FrequentTiles(
                                kind: switch (_filter) {
                                  'income' => QuickMoneyKind.income,
                                  'expense' => QuickMoneyKind.expense,
                                  _ => null,
                                },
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
                          ] else if (view == MoneyView.calendar) ...[
                            SpendingCalendar(
                              month: month,
                              expenses: expList,
                              incomes: incList,
                              selected: _pickedDay,
                              onSelect: (d) => setState(() => _pickedDay = d),
                            ),
                            if (_pickedDay != null) ...[
                              const SizedBox(height: 8),
                              if (!merged.any((e) => e['date'] == _pickedDay))
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 20,
                                  ),
                                  child: Center(
                                    child: Text(keepAll(l.moneyDayEmpty)),
                                  ),
                                )
                              else
                                ..._historyWithHeaders(
                                  l: l,
                                  items: merged
                                      .where((e) => e['date'] == _pickedDay)
                                      .toList(),
                                  month: month,
                                  tintMap: tintMap,
                                ),
                            ],
                          ] else if (view == MoneyView.category) ...[
                            CategoryBreakdown(
                              expenses: expList,
                              colors: tintMap,
                              selected: _pickedCategory,
                              onSelect: (c) =>
                                  setState(() => _pickedCategory = c),
                            ),
                            if (expList.isEmpty)
                              _EmptyHistory(
                                filter: 'expense',
                                month: month,
                                showCta: isCurrentMonth,
                              ),
                            if (_pickedCategory != null) ...[
                              const SizedBox(height: 8),
                              ..._historyWithHeaders(
                                l: l,
                                items: [
                                  for (final e in merged)
                                    if (e['kind'] == 'expense' &&
                                        (((e['category'] as String?)
                                                        ?.trim()
                                                        .isNotEmpty ??
                                                    false)
                                                ? e['category']
                                                : l.otherCategory) ==
                                            _pickedCategory)
                                      e,
                                ],
                                month: month,
                                tintMap: tintMap,
                              ),
                            ],
                          ] else
                            WeeklySummaryList(
                              month: month,
                              expenses: expList,
                              incomes: incList,
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

/// 날짜 그룹 헤더: 좌측 상대 날짜 라벨 + 우측 일별 순합계(수입-지출).
/// 가계부 본문 맨 위의 달 이동 줄 — 캘린더 달력 머리와 같은 모양(작은 둥근 버튼 둘 사이에
/// 가운데 제목). 좁은 폭·큰 글자에서는 제목만 줄여 넣는다.
class _MonthBar extends StatelessWidget {
  const _MonthBar({required this.month, required this.onPrev, this.onNext});

  final DateTime month;
  final VoidCallback onPrev;
  final VoidCallback? onNext;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    // 시각적 크기만 34 — 누르는 영역은 Material 기본(48)이 그대로 지킨다.
    final style = IconButton.styleFrom(
      minimumSize: const Size(34, 34),
      padding: EdgeInsets.zero,
    );
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        IconButton.filledTonal(
          tooltip: l.a11yPrevMonth,
          icon: const Icon(Icons.chevron_left, size: 20),
          onPressed: onPrev,
          style: style,
        ),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              key: const Key('expenses-month'),
              DateFormat.yMMM(
                Localizations.localeOf(context).toString(),
              ).format(month),
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
          ),
        ),
        IconButton.filledTonal(
          tooltip: l.a11yNextMonth,
          icon: const Icon(Icons.chevron_right, size: 20),
          onPressed: onNext,
          style: style,
        ),
      ],
    );
  }
}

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
      // 좁은 폭·큰 글자에서는 날짜와 순합계를 줄여 넣는다(그대로 두면 오른쪽으로 넘쳤다).
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Flexible(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: Text(
                '$sign${l.amountWon(n.abs())}',
                style: AppType.size(Theme.of(context).textTheme.bodySmall)
                    .copyWith(
                      color: scheme.onSurfaceVariant,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
              ),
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
            keepAll(text),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
          ),
          if (showCta && filter != 'all') ...[
            const SizedBox(height: 12),
            TextButton.icon(
              icon: const Icon(Icons.add_rounded, size: 18),
              label: Text(
                filter == 'income' ? l.addIncomeBtn : l.addExpenseBtn,
              ),
              onPressed: () => openQuickEntry(
                context,
                filter == 'income'
                    ? QuickEntryKind.income
                    : QuickEntryKind.expense,
              ),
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
    // 날짜는 그룹 헤더가 담당 — subtitle 은 카테고리와 자동 기록 출처(영수증·결제 알림)만.
    final subtitleParts = [
      if (category != null && category.isNotEmpty) category,
      if (expense['source'] == 'ocr')
        AppLocalizations.of(context)!.expenseSourceOcr,
      if (expense['source'] == 'payment')
        AppLocalizations.of(context)!.expenseSourcePayment,
    ];
    final actions = _RowActions(row: expense, isIncome: false, month: month);
    return actions.swipe(
      context,
      ref,
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              color: t != null
                  ? t.withValues(alpha: isDark ? 0.26 : 0.14)
                  : scheme.secondaryContainer.withValues(alpha: 0.55),
            ),
            // 간편 입력의 분류면 그 그림(1단계 타일과 같게), 아니면 낱말로 고른다.
            child: Icon(
              quickIconForName(category, kind: QuickMoneyKind.expense) ??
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
          subtitle: subtitleParts.isEmpty
              ? null
              : Text(
                  subtitleParts.join(' · '),
                  style: AppType.size(Theme.of(context).textTheme.bodySmall),
                ),
          onTap: () => actions.edit(context, ref),
          onLongPress: () => actions.sheet(context, ref),
          // 금액 단독 트레일링 — 케밥 제거로 정렬 리듬 유지(탭=수정 시트, 롱프레스=액션).
          trailing: Text(
            '-${AppLocalizations.of(context)!.amountWon((expense['amount'] as num?)?.round() ?? 0)}',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              // 지출 색은 가계부 한 가지(달력·주간 막대·지출 칩과 같은 빨강).
              color: MoneyColors.of(context).expenseFg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// 수입 내역 타일(+금액, 초록 틴트). 탭=수정 시트, 롱프레스=동작.
class _IncomeTile extends ConsumerWidget {
  const _IncomeTile({required this.income, required this.month});

  final Map<String, dynamic> income;
  final String month;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final money = MoneyColors.of(context);
    final (bg, fg) = (money.incomeBg, money.incomeFg);
    final recurring = income['is_recurring'] == 1;
    final category = income['category'] as String?;
    final memo = (income['memo'] as String?)?.trim() ?? '';
    final actions = _RowActions(row: income, isIncome: true, month: month);

    return actions.swipe(
      context,
      ref,
      child: Card(
        margin: const EdgeInsets.symmetric(vertical: 6),
        child: ListTile(
          leading: Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.md),
              color: bg,
            ),
            child: Icon(
              quickIconForName(category, kind: QuickMoneyKind.income) ??
                  Icons.payments,
              size: 20,
              color: fg,
            ),
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  category ?? l.incomeLabel,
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
          // 날짜는 그룹 헤더가 담당 — subtitle 은 메모(간편 입력·자연어 입력이 남긴 것)만.
          subtitle: memo.isEmpty
              ? null
              : Text(
                  memo,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppType.size(Theme.of(context).textTheme.bodySmall),
                ),
          onTap: () => actions.edit(context, ref),
          onLongPress: () => actions.sheet(context, ref),
          // 금액 단독 트레일링(케밥 제거) — 탭=수정 시트, 롱프레스=액션.
          trailing: Text(
            '+${l.amountWon((income['amount'] as num?)?.round() ?? 0)}',
            style: TextStyle(
              fontWeight: FontWeight.w700,
              color: fg,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ),
      ),
    );
  }
}

/// 내역 한 건의 동작 — 길게 누르면 시트(수정·오늘 다시 기록·삭제), 옆으로 밀면 오른쪽은
/// 오늘 다시 기록, 왼쪽은 삭제.
enum _RowAction { edit, repeat, delete }

class _RowActions {
  const _RowActions({
    required this.row,
    required this.isIncome,
    required this.month,
  });

  final Map<String, dynamic> row;
  final bool isIncome;
  final String month;

  /// 롱프레스 액션 시트. 시트 pop 이후 repository 를 호출해 비동기 갱신 예외를 회피한다.
  /// 삭제는 확인 다이얼로그 + 되돌리기 스낵바를 거친다.
  Future<void> sheet(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    final action = await showActionSheet(context, [
      SheetAction(_RowAction.edit, Icons.edit_outlined, l.commonEdit),
      SheetAction(_RowAction.repeat, Icons.replay_rounded, l.moneyRepeatToday),
      SheetAction(
        _RowAction.delete,
        Icons.delete_outline,
        l.commonDelete,
        destructive: true,
      ),
    ]);
    if (!context.mounted) return;
    switch (action) {
      case _RowAction.edit:
        await edit(context, ref);
      case _RowAction.repeat:
        await repeatMoneyTodayWithUndo(context, row, isIncome: isIncome);
      case _RowAction.delete:
        await deleteMoneyWithUndo(
          context,
          ref,
          row,
          isIncome: isIncome,
          month: month,
        );
      case null:
        break;
    }
  }

  /// 수정 시트를 띄우고, 시트 안의 '삭제'를 골랐으면 확인·되돌리기 흐름으로 잇는다.
  Future<void> edit(BuildContext context, WidgetRef ref) async {
    final result = isIncome
        ? await IncomeFormSheet.show(context, month, income: row)
        : await ExpenseFormSheet.show(context, month, expense: row);
    if (result == MoneyFormResult.delete && context.mounted) {
      await deleteMoneyWithUndo(
        context,
        ref,
        row,
        isIncome: isIncome,
        month: month,
      );
    }
  }

  /// 옆으로 밀기 — 오른쪽으로 밀면 '오늘 다시 기록'(행은 제자리로 돌아온다), 왼쪽으로
  /// 밀면 확인 없이 지운다(되돌리기 스낵바가 안전망이다). 둘 다 시트의 동작과 같다.
  Widget swipe(BuildContext context, WidgetRef ref, {required Widget child}) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    const margin = EdgeInsets.symmetric(vertical: 6); // 카드와 같게
    return Dismissible(
      key: ValueKey('money-${isIncome ? 'income' : 'expense'}-${row['id']}'),
      background: SwipeBackground(
        icon: Icons.replay_rounded,
        label: l.moneyRepeatToday,
        color: scheme.primaryContainer,
        foreground: scheme.onPrimaryContainer,
        alignment: Alignment.centerLeft,
        radius: AppRadius.lg,
        margin: margin,
      ),
      secondaryBackground: SwipeBackground(
        icon: Icons.delete_outline,
        label: l.commonDelete,
        color: scheme.error,
        foreground: scheme.onError,
        alignment: Alignment.centerRight,
        radius: AppRadius.lg,
        margin: margin,
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          // 저장을 기다리지 않는다 — 행이 바로 제자리로 돌아오고 스낵바가 뒤따른다.
          unawaited(repeatMoneyTodayWithUndo(context, row, isIncome: isIncome));
          return false;
        }
        // 지웠으면 행이 접히고, 갱신된 목록에서 빠진다.
        return deleteMoneyWithUndo(
          context,
          ref,
          row,
          isIncome: isIncome,
          month: month,
          confirm: false,
        );
      },
      child: child,
    );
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
    final tt = Theme.of(context).textTheme;
    final d = delta;
    return Expanded(
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(AppRadius.lg),
              // 평소엔 옅은 테두리, 선택 시 진한 테두리(두께는 같아 레이아웃이 흔들리지 않는다).
              border: Border.all(
                color: selected ? fg : AppLines.tinted(fg),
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
                  style: AppType.size(
                    tt.labelSmall,
                  ).copyWith(color: fg.withValues(alpha: 0.8)),
                ),
                const SizedBox(height: 2),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    l.amountWon(value.round()),
                    style: AppType.size(tt.titleMedium).copyWith(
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
                          style: AppType.size(
                            tt.labelSmall,
                          ).copyWith(color: fg.withValues(alpha: 0.7)),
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

/// 가계부 뷰 전환 머리. 높이는 토글의 48dp 누름 자리(글자 크기에 따라 조금 커진다).
class _PinnedToggle extends SliverPersistentHeaderDelegate {
  _PinnedToggle({
    required this.extent,
    required this.background,
    required this.divider,
    required this.child,
  });

  final double extent;
  final Color background;
  final Color divider;
  final Widget child;

  static double extentFor(BuildContext context) {
    final grow = MediaQuery.textScalerOf(context).scale(14) - 14;
    return 48 + (grow > 0 ? grow : 0);
  }

  @override
  double get minExtent => extent;

  @override
  double get maxExtent => extent;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      // 붙어 있는 동안(내용이 밑으로 지나가는 동안)만 경계선.
      border: shrinkOffset > 0
          ? Border(bottom: BorderSide(color: divider))
          : null,
    ),
    child: Padding(
      // 위아래 여백은 토글의 48dp 누름 자리 안쪽 여백(4)이 대신한다.
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Center(child: child),
    ),
  );

  @override
  bool shouldRebuild(_PinnedToggle old) =>
      old.extent != extent ||
      old.background != background ||
      old.divider != divider ||
      old.child != child;
}
