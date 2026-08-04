import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';

/// 월별 지출의 카테고리 구성 파이 차트.
class CategoryPie extends StatelessWidget {
  const CategoryPie({super.key, required this.expenses});

  final List<Map<String, dynamic>> expenses;

  static const _palette = [
    Color(0xFF5C6BC0),
    Color(0xFF26A69A),
    Color(0xFFFFA726),
    Color(0xFFEF5350),
    Color(0xFFAB47BC),
    Color(0xFF8D6E63),
  ];

  @override
  Widget build(BuildContext context) {
    final byCategory = <String, double>{};
    for (final e in expenses) {
      final cat = (e['category'] as String?) ?? '기타';
      final amount = (e['amount'] as num?)?.toDouble() ?? 0;
      byCategory[cat] = (byCategory[cat] ?? 0) + amount;
    }
    if (byCategory.isEmpty) return const SizedBox.shrink();

    final entries = byCategory.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = entries.fold<double>(0, (s, e) => s + e.value);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(AppLocalizations.of(context)!.categorySection, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            SizedBox(
              height: 180,
              child: PieChart(
                PieChartData(
                  sectionsSpace: 2,
                  centerSpaceRadius: 36,
                  sections: [
                    for (var i = 0; i < entries.length; i++)
                      PieChartSectionData(
                        value: entries[i].value,
                        color: _palette[i % _palette.length],
                        radius: 56,
                        title: '${(entries[i].value / total * 100).round()}%',
                        titleStyle: const TextStyle(
                          fontSize: 11,
                          color: Colors.white,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 12,
              runSpacing: 4,
              children: [
                for (var i = 0; i < entries.length; i++)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: _palette[i % _palette.length],
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Text('${entries[i].key} ${AppLocalizations.of(context)!.amountWon(entries[i].value.round())}'),
                    ],
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
