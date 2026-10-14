import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/expenses_provider.dart';

/// 조회 월 기준 최근 6개월 지출 합계 막대 차트.
/// 조회 월 막대만 primary 원색, 과거 월은 저채도 — 시선 앵커 1곳 유지.
/// 데이터가 있는 월이 2개 미만이면 추이라 부를 수 없어 카드 자체를 숨긴다.
class MonthlyTrend extends ConsumerWidget {
  const MonthlyTrend({super.key, required this.anchorMonth});

  /// 'YYYY-MM' — 화면의 조회 월(월 이동 셀렉터와 동기화).
  final String anchorMonth;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context).toString();

    final parts = anchorMonth.split('-');
    final year = int.tryParse(parts[0]) ?? DateTime.now().year;
    final month = parts.length > 1
        ? (int.tryParse(parts[1]) ?? DateTime.now().month)
        : DateTime.now().month;
    // 앵커 포함 6개월(과거 → 앵커 순). DateTime 이 음수 월을 자동 정규화한다.
    final months = List.generate(6, (i) => DateTime(year, month - 5 + i));

    var monthsWithData = 0;
    final sums = <double>[];
    for (final m in months) {
      final list = ref.watch(expensesProvider(ym(m))).asData?.value;
      // 로딩 중인 월은 0 막대로 두고 스켈레톤 없이 자연 갱신.
      if (list != null && list.isNotEmpty) monthsWithData++;
      sums.add(
        (list ?? const []).fold<double>(
          0,
          (s, e) => s + ((e['amount'] as num?)?.toDouble() ?? 0),
        ),
      );
    }
    if (monthsWithData < 2) return const SizedBox.shrink();

    final maxSum = sums.reduce((a, b) => a > b ? a : b);
    // 만원 축약('12만'/'120K')은 로케일 compact 포맷이 담당 — 별도 번역 키 불필요.
    final compact = NumberFormat.compact(locale: locale);
    final monthLabel = DateFormat.MMM(locale); // 축 글자마다 만들지 않는다
    final dimmed = scheme.primary.withValues(alpha: 0.35);

    return Card(
      margin: const EdgeInsets.symmetric(vertical: 4),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.monthlyTrendSection,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            SizedBox(
              height: 168,
              child: BarChart(
                BarChartData(
                  alignment: BarChartAlignment.spaceAround,
                  // 막대 위 상시 라벨 공간 확보(라벨이 차트 상단에 얹힌다).
                  maxY: maxSum <= 0 ? 1 : maxSum * 1.32,
                  gridData: const FlGridData(show: false),
                  borderData: FlBorderData(show: false),
                  titlesData: FlTitlesData(
                    leftTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    rightTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    topTitles: const AxisTitles(
                      sideTitles: SideTitles(showTitles: false),
                    ),
                    bottomTitles: AxisTitles(
                      sideTitles: SideTitles(
                        showTitles: true,
                        reservedSize: 26,
                        getTitlesWidget: (value, meta) {
                          final i = value.toInt();
                          if (i < 0 || i >= months.length) {
                            return const SizedBox.shrink();
                          }
                          final isAnchor = i == months.length - 1;
                          return SideTitleWidget(
                            axisSide: meta.axisSide,
                            space: 6,
                            child: Text(
                              monthLabel.format(months[i]),
                              style: AppType.size(tt.labelSmall).copyWith(
                                fontWeight: isAnchor
                                    ? FontWeight.w700
                                    : FontWeight.w400,
                                color: isAnchor
                                    ? scheme.onSurface
                                    : scheme.onSurfaceVariant,
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                  // 터치 인터랙션 없이 막대 위 금액 라벨만 상시 표시하는 용도.
                  barTouchData: BarTouchData(
                    enabled: false,
                    touchTooltipData: BarTouchTooltipData(
                      getTooltipColor: (_) => Colors.transparent,
                      tooltipPadding: EdgeInsets.zero,
                      tooltipMargin: 4,
                      fitInsideVertically: true,
                      fitInsideHorizontally: true,
                      getTooltipItem: (group, groupIndex, rod, rodIndex) =>
                          BarTooltipItem(
                            compact.format(rod.toY),
                            AppType.size(tt.labelSmall).copyWith(
                              fontWeight: FontWeight.w700,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                              color: groupIndex == months.length - 1
                                  ? scheme.primary
                                  : scheme.onSurfaceVariant,
                            ),
                          ),
                    ),
                  ),
                  barGroups: [
                    for (var i = 0; i < months.length; i++)
                      BarChartGroupData(
                        x: i,
                        // 0원 월은 라벨 생략(빈 달에 '0' 노이즈 방지).
                        showingTooltipIndicators: sums[i] > 0 ? [0] : [],
                        barRods: [
                          BarChartRodData(
                            toY: sums[i],
                            width: 20,
                            color: i == months.length - 1
                                ? scheme.primary
                                : dimmed,
                            borderRadius: const BorderRadius.vertical(
                              top: Radius.circular(AppRadius.xs),
                            ),
                          ),
                        ],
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
