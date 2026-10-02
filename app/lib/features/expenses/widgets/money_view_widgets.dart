import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/constants/korean_holidays.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../data/money_views.dart';

String _won(BuildContext context, double v) => NumberFormat.decimalPattern(
  Localizations.localeOf(context).toString(),
).format(v.round());

/// 큰 금액을 칸 안에 넣는 짧은 표기(한국어 1.2만·35만, 그 외 12K·1.2M).
String compactWon(double v, {bool korean = true}) {
  final n = v.round();
  if (!korean) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).round()}K';
    return '$n';
  }
  if (n >= 100000000) return '${(n / 100000000).toStringAsFixed(1)}억';
  if (n >= 100000) return '${(n / 10000).round()}만';
  if (n >= 10000) return '${(n / 10000).toStringAsFixed(1)}만';
  if (n >= 1000) return '${(n / 1000).toStringAsFixed(n % 1000 == 0 ? 0 : 1)}천';
  return '$n';
}

/// 지출 달력 — 달의 날짜 칸마다 그날 지출 합계, 많이 쓴 날일수록 진한 칸.
class SpendingCalendar extends StatelessWidget {
  const SpendingCalendar({
    super.key,
    required this.month,
    required this.expenses,
    required this.selected,
    required this.onSelect,
  });

  /// 'YYYY-MM'.
  final String month;
  final List<Map<String, dynamic>> expenses;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final totals = dailyTotals(expenses);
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
            for (var r = 0; r < rows; r++)
              Row(
                children: [
                  for (var c = 0; c < 7; c++)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final day = r * 7 + c - lead + 1;
                          if (day < 1 || day > daysInMonth) {
                            return const SizedBox(height: 46);
                          }
                          final key = ymd(DateTime(parts[0], parts[1], day));
                          final total = totals[key] ?? 0;
                          final strength = maxDay == 0 ? 0.0 : total / maxDay;
                          final isSel = key == selected;
                          return Padding(
                            padding: const EdgeInsets.all(1.5),
                            child: Material(
                              color: total > 0
                                  ? scheme.error.withValues(
                                      alpha: 0.08 + 0.32 * strength,
                                    )
                                  : scheme.surfaceContainerLow,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                                side: isSel
                                    ? BorderSide(
                                        color: scheme.primary,
                                        width: 2,
                                      )
                                    : key == today
                                    ? BorderSide(color: scheme.outline)
                                    : BorderSide.none,
                              ),
                              child: InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: () => onSelect(isSel ? null : key),
                                child: SizedBox(
                                  height: 46,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        '$day',
                                        style: TextStyle(
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          color:
                                              c == 0 || holidayName(key) != null
                                              ? scheme.error
                                              : scheme.onSurface,
                                        ),
                                      ),
                                      if (total > 0)
                                        Text(
                                          compactWon(
                                            total,
                                            korean:
                                                Localizations.localeOf(
                                                  context,
                                                ).languageCode ==
                                                'ko',
                                          ),
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontFeatures: const [
                                              FontFeature.tabularFigures(),
                                            ],
                                            color: scheme.onSurface,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                          );
                        },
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
                          Expanded(
                            child: Text(
                              r.category,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${l.weekCount(r.count)} · ${(r.share * 100).round()}%',
                            style: Theme.of(context).textTheme.labelSmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${_won(context, r.total)}${l.wonSuffix}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(4),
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
              borderRadius: BorderRadius.circular(12),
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
                  Row(
                    children: [
                      Text(
                        l.weekNth(w.index),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${DateFormat.Md(locale).format(w.start)} – ${DateFormat.Md(locale).format(w.end)}',
                        style: Theme.of(context).textTheme.labelSmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const Spacer(),
                      Text(
                        '-${_won(context, w.expense)}${l.wonSuffix}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w800,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: maxWeek == 0 ? 0 : w.expense / maxWeek,
                      minHeight: 6,
                      backgroundColor: scheme.surfaceContainerHighest,
                      color: scheme.error.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    [
                      l.weekCount(w.count),
                      if (w.topCategory != null)
                        l.weekTopCategory(w.topCategory!),
                      if (w.income > 0)
                        '${l.incomeLabel} +${_won(context, w.income)}${l.wonSuffix}',
                    ].join(' · '),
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
