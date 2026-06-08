import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/mood_provider.dart';

/// 최근 무드(1~5) 추이 라인 차트.
class MoodTrendScreen extends ConsumerWidget {
  const MoodTrendScreen({super.key});

  static const _emojis = ['', '😞', '🙁', '😐', '🙂', '😄'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final moods = ref.watch(recentMoodsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('무드 추이')),
      body: moods.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (list) {
          if (list.length < 2) {
            return const Center(child: Text('기록이 2개 이상 쌓이면 추이를 보여드려요.'));
          }
          final chrono = list.reversed.toList();
          final spots = <FlSpot>[
            for (var i = 0; i < chrono.length; i++)
              FlSpot(i.toDouble(), (chrono[i]['mood_level'] as num).toDouble()),
          ];
          return Padding(
            padding: const EdgeInsets.fromLTRB(8, 24, 16, 16),
            child: LineChart(
              LineChartData(
                minY: 1,
                maxY: 5,
                lineBarsData: [
                  LineChartBarData(
                    spots: spots,
                    isCurved: true,
                    barWidth: 3,
                    color: Theme.of(context).colorScheme.primary,
                    dotData: const FlDotData(show: true),
                  ),
                ],
                gridData: const FlGridData(show: true, drawVerticalLine: false),
                borderData: FlBorderData(show: false),
                titlesData: FlTitlesData(
                  topTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  rightTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  bottomTitles: const AxisTitles(sideTitles: SideTitles(showTitles: false)),
                  leftTitles: AxisTitles(
                    sideTitles: SideTitles(
                      showTitles: true,
                      interval: 1,
                      reservedSize: 36,
                      getTitlesWidget: (value, meta) {
                        final i = value.toInt();
                        if (i < 1 || i > 5) return const SizedBox.shrink();
                        return Text(_emojis[i], style: const TextStyle(fontSize: 16));
                      },
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
