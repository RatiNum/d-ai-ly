import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/money_colors.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../data/money_views.dart';
import '../../../shared/widgets/holiday_dot.dart';

/// 금액 천 단위 구분 — 행마다 만들지 않게 build 에서 한 번 만들어 쓴다.
NumberFormat _wonFormat(BuildContext context) =>
    NumberFormat.decimalPattern(Localizations.localeOf(context).toString());

/// 큰 금액을 칸 안에 넣는 짧은 표기(한국어 1.2만·35만, 그 외 12K·1.2M).
///
/// 단위의 경계는 반올림한 뒤의 값으로 정한다 — 반올림해 다음 단위에 닿으면 그 단위로
/// 쓴다(9,960 → '1만', 999,600 → '1.0M'; 예전엔 '10천'·'1000K').
String compactWon(double v, {bool korean = true}) {
  final n = v.round();
  if (!korean) {
    if (n >= 999500) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).round()}K';
    return '$n';
  }
  if (n >= 99995000) return '${_oneDecimal(n / 100000000)}억';
  if (n >= 100000) return '${(n / 10000).round()}만';
  if (n >= 9950) return '${_oneDecimal(n / 10000)}만';
  if (n >= 1000) return '${_oneDecimal(n / 1000)}천';
  return '$n';
}

/// 소수 한 자리, 반올림해 .0 이 되면 떼어 낸다(5,950 → '6천', 예전엔 '6.0천').
String _oneDecimal(double v) {
  final s = v.toStringAsFixed(1);
  return s.endsWith('.0') ? s.substring(0, s.length - 2) : s;
}

/// 지출 달력 — 달의 날짜 칸마다 그날 지출(-)과 수입(+), 많이 쓴 날일수록 진한 칸.
///
/// 칸 색(지출 농도)만으로 읽게 하지 않는다: 금액에 부호를 붙이고, 아래 범례가 농도와
/// 부호의 뜻을 말한다. 예전에는 수입이 칸에 보이지 않았다(10-06 리허설 관찰).
class SpendingCalendar extends StatelessWidget {
  const SpendingCalendar({
    super.key,
    required this.month,
    required this.expenses,
    this.incomes = const [],
    required this.selected,
    required this.onSelect,
  });

  /// 'YYYY-MM'.
  final String month;
  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> incomes;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final money = MoneyColors.of(context);
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final totals = dailyTotals(expenses);
    final incomeTotals = dailyTotals(incomes);
    final maxDay = totals.values.fold<double>(0, (a, b) => a > b ? a : b);
    final parts = month.split('-').map(int.parse).toList();
    final first = DateTime(parts[0], parts[1], 1);
    final daysInMonth = DateTime(parts[0], parts[1] + 1, 0).day;
    final lead = first.weekday % 7; // 일요일 시작(월 달력과 같은 배치)
    final cells = lead + daysInMonth;
    final rows = (cells / 7).ceil();
    final today = ymd(DateTime.now());
    final labels = l.weekdaysNarrow.split(',');

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
        child: Column(
          children: [
            Row(
              children: [
                for (var i = 0; i < 7; i++)
                  Expanded(
                    child: Text(
                      labels.length == 7 ? labels[i] : '',
                      textAlign: TextAlign.center,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: i == 0
                            ? scheme.error
                            : i == 6
                            ? scheme.primary
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 4),
            // 칸 높이가 고정이라 글자 크기는 1.3배까지만 따른다. 고른 날의 내역(아래 목록)은
            // 사용자의 글자 크기를 그대로 쓴다.
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.3,
              child: Column(
                children: [
                  for (var r = 0; r < rows; r++)
                    Row(
                      children: [
                        for (var c = 0; c < 7; c++)
                          Expanded(
                            child: _dayCell(
                              context,
                              day: r * 7 + c - lead + 1,
                              column: c,
                              year: parts[0],
                              monthNo: parts[1],
                              daysInMonth: daysInMonth,
                              totals: totals,
                              incomeTotals: incomeTotals,
                              maxDay: maxDay,
                              today: today,
                              money: money,
                              korean: korean,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 8),
            _SpendLegend(money: money, l: l),
          ],
        ),
      ),
    );
  }

  static const double _cellHeight = 50;

  Widget _dayCell(
    BuildContext context, {
    required int day,
    required int column,
    required int year,
    required int monthNo,
    required int daysInMonth,
    required Map<String, double> totals,
    required Map<String, double> incomeTotals,
    required double maxDay,
    required String today,
    required MoneyColors money,
    required bool korean,
  }) {
    if (day < 1 || day > daysInMonth) {
      return const SizedBox(height: _cellHeight);
    }
    final scheme = Theme.of(context).colorScheme;
    final key = ymd(DateTime(year, monthNo, day));
    final total = totals[key] ?? 0;
    final income = incomeTotals[key] ?? 0;
    final shaded = total > 0;
    final isSel = key == selected;
    final holiday = holidayName(key);
    // 일요일·공휴일 빨강, 토요일 파랑은 칠하지 않은 칸에서만. 지출 농도 위에서는 대비가
    // 모자라(2.96:1) 기본 글자색으로 둔다 — 요일 머리글이 이미 색으로 알려 준다.
    final dayColor = shaded
        ? scheme.onSurface
        : (column == 0 || holiday != null)
        ? scheme.error
        : column == 6
        ? scheme.primary
        : scheme.onSurface;
    return Padding(
      padding: const EdgeInsets.all(1.5),
      child: Material(
        // 빈 칸은 카드보다 한 단계 짙게 — 다크에서 카드와 같은 색이면 칸 모양이 사라졌다.
        color: shaded ? heat(money, total / maxDay) : scheme.surfaceContainer,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          side: isSel
              ? BorderSide(color: scheme.primary, width: 2)
              : key == today
              ? BorderSide(color: scheme.outline)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.sm),
          onTap: () => onSelect(isSel ? null : key),
          // 공휴일은 칸 오른쪽 위 점 — 지출 농도를 칠한 칸에서는 날짜가 빨간색이 아니어서
          // 점만이 공휴일을 알린다(달력 탭과 같은 표시).
          // passthrough: 내용이 칸 폭을 그대로 받아 가운데 정렬을 지킨다(기본 loose 면
          // 날짜·금액이 왼쪽으로 붙었다).
          child: Stack(
            fit: StackFit.passthrough,
            children: [
              SizedBox(
                height: _cellHeight,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(3, 4, 3, 3),
                  child: Column(
                    children: [
                      // 날짜는 늘 같은 자리·같은 크기 — 금액 줄 수와 무관하게 한 줄로 맞는다.
                      Text(
                        '$day',
                        style:
                            AppType.size(
                              Theme.of(context).textTheme.bodySmall,
                            ).copyWith(
                              fontWeight: FontWeight.w600,
                              height: 1.2,
                              color: dayColor,
                            ),
                      ),
                      // 금액만 칸에 맞춰 줄인다.
                      Expanded(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (shaded)
                                Text(
                                  '-${compactWon(total, korean: korean)}',
                                  maxLines: 1,
                                  style: TextStyle(
                                    fontSize: AppType.micro,
                                    fontFeatures: const [
                                      FontFeature.tabularFigures(),
                                    ],
                                    color: scheme.onSurface,
                                  ),
                                ),
                              if (income > 0)
                                // 수입은 제 배경(수입 칩 색) 위에 — 지출 농도 위의 초록 글자는
                                // 대비가 2.5:1 까지 떨어졌다.
                                DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: money.incomeBg,
                                    borderRadius: BorderRadius.circular(
                                      AppRadius.xs,
                                    ),
                                  ),
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 3,
                                    ),
                                    child: Text(
                                      '+${compactWon(income, korean: korean)}',
                                      maxLines: 1,
                                      style: TextStyle(
                                        fontSize: AppType.micro,
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                        color: money.incomeFg,
                                      ),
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
              ),
              // 점은 내용 뒤에 둔다 — 낭독이 '3, 개천절' 순서가 된다.
              if (holiday != null)
                Positioned(
                  top: 4,
                  right: 4,
                  child: HolidayDot(
                    key: ValueKey('holiday-dot-$key'),
                    name: holiday,
                    color: shaded ? scheme.onSurface : null,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  /// 지출 농도 칸 색 — 지출 색을 4단계로 끊어 범례와 같은 색만 쓴다(연속값이면 범례와
  /// 칸을 맞춰 볼 수 없다).
  static Color heat(MoneyColors money, double strength) =>
      money.expenseFg.withValues(alpha: _heatSteps[heatStep(strength)]);

  static const _heatSteps = [0.14, 0.23, 0.32, 0.42];

  /// 그달 가장 많이 쓴 날 대비 비율(0 초과~1) → 단계(0~3). (0,.25]→0 … (.75,1]→3.
  @visibleForTesting
  static int heatStep(double strength) =>
      (strength * _heatSteps.length).ceil().clamp(1, _heatSteps.length) - 1;
}

/// 지출 달력 범례: [적게 ▢▢▢▢ 많이] [- 지출  + 수입]. 두 묶음은 줄이 바뀌어도 쪼개지지 않는다.
class _SpendLegend extends StatelessWidget {
  const _SpendLegend({required this.money, required this.l});

  final MoneyColors money;
  final AppLocalizations l;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(
      context,
    ).textTheme.labelSmall?.copyWith(color: scheme.onSurfaceVariant);
    Widget group(List<Widget> children) =>
        Row(mainAxisSize: MainAxisSize.min, spacing: 5, children: children);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: 16,
      runSpacing: 4,
      children: [
        group([
          Text(l.spendLegendLess, style: style),
          for (final a in SpendingCalendar._heatSteps)
            Container(
              width: 12,
              height: 12,
              decoration: BoxDecoration(
                color: money.expenseFg.withValues(alpha: a),
                borderRadius: BorderRadius.circular(AppRadius.xs),
                // 가장 옅은 단계도 칸 모양이 보이게 실선 테두리.
                border: Border.all(color: scheme.outlineVariant, width: 0.5),
              ),
            ),
          Text(l.spendLegendMore, style: style),
        ]),
        group([
          Text('- ${l.expenseLabel}', style: style),
          DecoratedBox(
            decoration: BoxDecoration(
              color: money.incomeBg,
              borderRadius: BorderRadius.circular(AppRadius.xs),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3),
              child: Text(
                '+ ${l.incomeLabel}',
                style: style?.copyWith(
                  color: money.incomeFg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ]),
      ],
    );
  }
}

/// 카테고리 뷰 — 카테고리별 합계 막대. 탭하면 그 카테고리 내역만.
class CategoryBreakdown extends StatelessWidget {
  const CategoryBreakdown({
    super.key,
    required this.expenses,
    required this.colors,
    required this.selected,
    required this.onSelect,
  });

  final List<Map<String, dynamic>> expenses;
  final Map<String, Color> colors;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final rows = categoryTotals(expenses, otherLabel: l.otherCategory);
    if (rows.isEmpty) return const SizedBox.shrink();
    final won = _wonFormat(context);
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Column(
          children: [
            for (final r in rows)
              InkWell(
                onTap: () =>
                    onSelect(r.category == selected ? null : r.category),
                child: Container(
                  color: r.category == selected
                      ? scheme.primary.withValues(alpha: 0.08)
                      : null,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color:
                                  colors[r.category] ?? scheme.onSurfaceVariant,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 8),
                          // 한 줄에 안 들어가면(좁은 폭·큰 글씨) 건수·금액이 다음 줄로.
                          Expanded(
                            child: Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 10,
                              children: [
                                Text(
                                  r.category,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Wrap(
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 10,
                                  children: [
                                    Text(
                                      '${l.weekCount(r.count)} · ${(r.share * 100).round()}%',
                                      style: Theme.of(context)
                                          .textTheme
                                          .labelSmall
                                          ?.copyWith(
                                            color: scheme.onSurfaceVariant,
                                          ),
                                    ),
                                    Text(
                                      '${won.format(r.total.round())}${l.wonSuffix}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontFeatures: [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(AppRadius.xs),
                        child: LinearProgressIndicator(
                          value: r.share,
                          minHeight: 6,
                          backgroundColor: scheme.surfaceContainerHighest,
                          color: colors[r.category] ?? scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 주간 요약 — 달을 월~일 주로 나눠 지출·수입·건수·최다 카테고리.
class WeeklySummaryList extends StatelessWidget {
  const WeeklySummaryList({
    super.key,
    required this.month,
    required this.expenses,
    required this.incomes,
  });

  final String month;
  final List<Map<String, dynamic>> expenses;
  final List<Map<String, dynamic>> incomes;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final locale = Localizations.localeOf(context).toString();
    final money = MoneyColors.of(context);
    final md = DateFormat.Md(locale);
    final won = _wonFormat(context);
    final weeks = weeklySummaries(month, expenses: expenses, incomes: incomes);
    final maxWeek = weeks.fold<double>(
      0,
      (a, w) => w.expense > a ? w.expense : a,
    );
    final now = DateTime.now();
    return Column(
      children: [
        for (final w in weeks)
          Card(
            margin: const EdgeInsets.only(bottom: 8),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
              side:
                  !now.isBefore(w.start) &&
                      now.isBefore(w.end.add(const Duration(days: 1)))
                  ? BorderSide(color: scheme.primary)
                  : BorderSide.none,
            ),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // 한 줄에 안 들어가면(좁은 폭·큰 글씨) 금액이 다음 줄로 내려간다.
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    children: [
                      Wrap(
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        children: [
                          Text(
                            l.weekNth(w.index),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                          Text(
                            '${md.format(w.start)} – ${md.format(w.end)}',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ),
                      // 쓴 돈이 없는 주는 '-0원'이 아니라 '0원'(부호 없이, 기본 글자색).
                      Text(
                        '${w.expense > 0 ? '-' : ''}${won.format(w.expense.round())}${l.wonSuffix}',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: w.expense > 0 ? money.expenseFg : null,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                    child: LinearProgressIndicator(
                      value: maxWeek == 0 ? 0 : w.expense / maxWeek,
                      minHeight: 6,
                      backgroundColor: scheme.surfaceContainerHighest,
                      // 지출 막대는 오류 색이 아니라 가계부의 지출 색.
                      color: money.expenseFg,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text.rich(
                    TextSpan(
                      text: [
                        l.weekCount(w.count),
                        if (w.topCategory != null)
                          l.weekTopCategory(w.topCategory!),
                      ].join(' · '),
                      children: [
                        // 수입은 수입 색 — 달력·내역의 수입과 같은 초록.
                        if (w.income > 0)
                          TextSpan(
                            text:
                                ' · ${l.incomeLabel} +${won.format(w.income.round())}${l.wonSuffix}',
                            style: TextStyle(
                              color: money.incomeFg,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                      ],
                    ),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
