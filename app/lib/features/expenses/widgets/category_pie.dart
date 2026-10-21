import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/money_colors.dart';
import '../../../l10n/app_localizations.dart';

/// 월별 지출의 카테고리 구성 도넛 차트.
/// 팔레트는 [MoneyColors.categories] — CVD 인접쌍 검증을 통과한 고정 순서(라이트/다크 별도 스텝), 순환 금지,
/// 상위 5개 초과 카테고리는 '기타'로 접는다.
class CategoryPie extends StatelessWidget {
  const CategoryPie({super.key, required this.expenses});

  final List<Map<String, dynamic>> expenses;

  /// 카테고리 합계를 내림차순 정렬하고 팔레트 초과분을 otherLabel 로 폴드.
  /// 파이 본체와 리스트 칩 색 매핑이 같은 순서를 공유하기 위한 단일 진입점.
  static List<MapEntry<String, double>> _aggregate(
    List<Map<String, dynamic>> expenses,
    String otherLabel,
    int paletteLength,
  ) {
    final byCategory = <String, double>{};
    for (final e in expenses) {
      final cat = (e['category'] as String?) ?? otherLabel;
      final amount = (e['amount'] as num?)?.toDouble() ?? 0;
      byCategory[cat] = (byCategory[cat] ?? 0) + amount;
    }
    var entries = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    // 상위 5개 초과는 '기타'로 폴드(마지막 슬롯 고정). 미분류('기타')가 상위에 있어도
    // 그 폴드 슬롯에 합친다 — 따로 두면 범례에 '기타'가 두 번 나왔다.
    if (entries.length > paletteLength) {
      final other = byCategory[otherLabel] ?? 0;
      final named = [
        for (final e in entries)
          if (e.key != otherLabel) e,
      ];
      final folded = named
          .skip(paletteLength - 1)
          .fold<double>(other, (s, e) => s + e.value);
      entries = [
        ...named.take(paletteLength - 1),
        MapEntry(otherLabel, folded),
      ];
    }
    return entries;
  }

  /// 리스트 leading 칩 틴트용 카테고리→팔레트 색 매핑.
  /// 파이와 동일한 정렬·폴드 로직이라 범례 색점과 항상 일치한다.
  /// otherLabel(기타 폴드·미분류)은 매핑에서 제외 — 호출부가 폴백 칩 유지.
  static Map<String, Color> colorMap(
    List<Map<String, dynamic>> expenses, {
    required List<Color> palette,
    required String otherLabel,
  }) {
    final entries = _aggregate(expenses, otherLabel, palette.length);
    return {
      for (var i = 0; i < entries.length; i++)
        if (entries[i].key != otherLabel) entries[i].key: palette[i],
    };
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final money = MoneyColors.of(context);
    final palette = money.categories;

    if (expenses.isEmpty) return const SizedBox.shrink();
    final entries = _aggregate(expenses, l.otherCategory, palette.length);
    final total = entries.fold<double>(0, (s, e) => s + e.value);
    // 합계 0(0원 행만 존재)이면 비율 계산이 NaN 이 되어 build 가 죽는다 — 차트 생략.
    if (total <= 0) return const SizedBox.shrink();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l.categorySection,
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 172,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  PieChart(
                    PieChartData(
                      sectionsSpace: 2,
                      centerSpaceRadius: 46,
                      startDegreeOffset: -90,
                      sections: [
                        for (var i = 0; i < entries.length; i++)
                          PieChartSectionData(
                            value: entries[i].value,
                            color: palette[i],
                            radius: 40,
                            // 선택적 직접 라벨: 8% 이상 조각만 표기(작은 조각은 범례가 담당).
                            showTitle: entries[i].value / total >= 0.08,
                            title:
                                '${(entries[i].value / total * 100).round()}%',
                            titleStyle: AppType.size(tt.labelSmall).copyWith(
                              color: money.labelOn(i),
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  // 도넛 중앙: 이번 달 합계. 합계가 범례 줄보다 커야 주인공이다 — 구멍(지름 92)
                  // 안에 들어가게 폭을 묶고, 일곱 자리 이상이면 줄여 넣는다.
                  SizedBox(
                    width: 84,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            l.expenseLabel,
                            style: AppType.size(
                              tt.labelSmall,
                            ).copyWith(color: scheme.onSurfaceVariant),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            l.amountWon(total.round()),
                            style: AppType.size(
                              tt.titleMedium,
                            ).copyWith(fontWeight: FontWeight.w700),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            // 범례: 색점 + 카테고리 + 금액(%). 텍스트는 잉크 토큰, 색은 점이 담당.
            Column(
              children: [
                for (var i = 0; i < entries.length; i++)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(
                            color: palette[i],
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            entries[i].key,
                            style: AppType.size(tt.bodyMedium),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        // 좁은 폭·큰 글자에서는 금액을 줄여 넣는다 — 그대로 두면 분류
                        // 이름을 밀어내고 카드 밖으로 넘쳤다(320dp·200%).
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 170),
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            alignment: Alignment.centerRight,
                            child: Text(
                              '${l.amountWon(entries[i].value.round())} · ${(entries[i].value / total * 100).round()}%',
                              style: AppType.size(
                                tt.bodySmall,
                              ).copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ),
                      ],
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
