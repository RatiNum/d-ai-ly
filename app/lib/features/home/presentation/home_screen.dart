import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/goals_provider.dart';
import '../../../providers/settings_provider.dart';
import '../../mood/widgets/mood_selector.dart';
import '../widgets/overdue_banner.dart';
import '../widgets/xp_card.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  Future<void> _pickTheme(BuildContext context, WidgetRef ref) async {
    final current = ref.read(themeControllerProvider);
    final choice = await showDialog<ThemeChoice>(
      context: context,
      builder: (context) => SimpleDialog(
        title: const Text('테마'),
        children: [
          for (final c in ThemeChoice.values)
            ListTile(
              title: Text(switch (c) {
                ThemeChoice.light => '라이트',
                ThemeChoice.dark => '다크',
                ThemeChoice.auto => '시간 자동',
              }),
              trailing: c == current ? const Icon(Icons.check) : null,
              onTap: () => Navigator.of(context).pop(c),
            ),
        ],
      ),
    );
    if (choice != null) {
      await ref.read(themeControllerProvider.notifier).set(choice);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('D-AI-LY'),
        actions: [
          IconButton(
            icon: const Icon(Icons.brightness_6),
            tooltip: '테마',
            onPressed: () => _pickTheme(context, ref),
          ),
        ],
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('불러오기 실패: $e')),
        data: (list) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
            children: [
              const OverdueBanner(),
              const MoodSelector(),
              const SizedBox(height: 12),
              const XpCard(),
              const SizedBox(height: 12),
              Text('진행 중인 목표', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (list.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text('아래 입력창에 자연어로 일정·가계부·목표를 입력해 보세요.'),
                )
              else
                for (final g in list)
                  Card(
                    child: ListTile(
                      title: Text(g['title'] as String? ?? ''),
                      subtitle: LinearProgressIndicator(
                        value: ((g['progress'] as num?)?.toDouble() ?? 0) / 100,
                      ),
                      trailing: Text('${((g['progress'] as num?)?.round() ?? 0)}%'),
                    ),
                  ),
            ],
          );
        },
      ),
    );
  }
}
