import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';
import '../../../shared/widgets/empty_state.dart';
import '../widgets/goal_detail_sheet.dart';
import '../widgets/goal_form.dart';
import 'archived_goals_screen.dart';
import 'saving_allocation_screen.dart';

class GoalsScreen extends ConsumerWidget {
  const GoalsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('목표'),
        actions: [
          IconButton(
            icon: const Icon(Icons.savings),
            tooltip: '저축 배분',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const SavingAllocationScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.inventory_2_outlined),
            tooltip: '아카이브',
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const ArchivedGoalsScreen()),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: '목표 추가',
            onPressed: () => GoalFormSheet.show(context),
          ),
        ],
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const EmptyState(
              icon: Icons.flag_outlined,
              title: '아직 목표가 없어요',
              subtitle: '아래 입력창에 말해보세요.\n예: "3개월 안에 정처기 따기"',
            );
          }
          return ListView(
            padding: const EdgeInsets.fromLTRB(8, 8, 8, 120),
            children: [
              for (final g in list)
                Card(
                  margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: ListTile(
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    title: Text(g['title'] as String? ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(_subtitleFor(g)),
                    ),
                    trailing: _ProgressRing(
                      progress: ((g['progress'] as num?)?.toDouble() ?? 0) / 100,
                    ),
                    onTap: () => GoalDetailSheet.show(context, g),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

/// '유형 · D-day' 형태의 부제.
String _subtitleFor(Map<String, dynamic> g) {
  final type = switch (g['type'] as String? ?? '') {
    'habit' => '습관',
    'saving' => '저축',
    'project' => '프로젝트',
    final t => t,
  };
  final deadline = g['deadline'] as String?;
  if (deadline == null) return type;
  final d = DateTime.tryParse(deadline);
  if (d == null) return type;
  final today = DateTime.now();
  final days = DateTime(d.year, d.month, d.day)
      .difference(DateTime(today.year, today.month, today.day))
      .inDays;
  final dday = days == 0 ? 'D-Day' : (days > 0 ? 'D-$days' : 'D+${-days}');
  return '$type · $dday';
}

/// 원형 진행 링(중앙 % 표기).
class _ProgressRing extends StatelessWidget {
  const _ProgressRing({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 44,
      height: 44,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: progress.clamp(0, 1)),
        duration: const Duration(milliseconds: 700),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: value,
              strokeWidth: 4.5,
              strokeCap: StrokeCap.round,
              backgroundColor: scheme.surfaceContainerHighest,
            ),
            Center(
              child: Text(
                '${(value * 100).round()}%',
                style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
