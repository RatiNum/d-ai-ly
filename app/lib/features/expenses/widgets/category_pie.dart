import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// 월별 지출의 카테고리 구성 도넛 차트.
/// 팔레트는 CVD 인접쌍 검증을 통과한 고정 순서(라이트/다크 별도 스텝) — 순환 금지,
/// 상위 5개 초과 카테고리는 '기타'로 접는다.
class CategoryPie extends StatelessWidget {
  const CategoryPie({super.key, required this.expenses});

  final List<Map<String, dynamic>> expenses;

  static const _paletteLight = [
    Color(0xFF2A78D6), // blue
    Color(0xFFEB6834), // orange
    Color(0xFF1BAF7A), // aqua
    Color(0xFFEDA100), // yellow
    Color(0xFFE87BA4), // magenta
    Color(0xFF008300), // green (기타 폴드 슬롯)
  ];
  static const _paletteDark = [
    Color(0xFF3987E5),
    Color(0xFFD95926),
    Color(0xFF199E70),
    Color(0xFFC98500),
    Color(0xFFD55181),
    Color(0xFF008300),
  ];

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = isDark ? _paletteDark : _paletteLight;

    final byCategory = <String, double>{};
    for (final e in expenses) {
      final cat = (e['category'] as String?) ?? l.otherCategory;
      final amount = (e['amount'] as num?)?.toDouble() ?? 0;
      byCategory[cat] = (byCategory[cat] ?? 0) + amount;
    }
    if (byCategory.isEmpty) return const SizedBox.shrink();

    var entries = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    // 상위 5개 초과는 '기타'로 폴드(마지막 슬롯 고정).
    if (entries.length > palette.length) {
      final folded = entries
          .skip(palette.length - 1)
          .fold<double>(0, (s, e) => s + e.value);
      entries = [
        ...entries.take(palette.length - 1),
        MapEntry(l.otherCategory, folded),
      ];
    }
    final total = entries.fold<double>(0, (s, e) => s + e.value);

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
                            titleStyle: const TextStyle(
                              fontSize: 11,
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                      ],
                    ),
                  ),
                  // 도넛 중앙: 이번 달 합계
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        l.expenseLabel,
                        style: TextStyle(
                          fontSize: 11,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        l.amountWon(total.round()),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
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
                            style: const TextStyle(fontSize: 13),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        Text(
                          '${l.amountWon(entries[i].value.round())} · ${(entries[i].value / total * 100).round()}%',
                          style: TextStyle(
                            fontSize: 12,
                            color: scheme.onSurfaceVariant,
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
