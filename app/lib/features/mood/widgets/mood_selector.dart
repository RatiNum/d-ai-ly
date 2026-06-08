import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/mood_provider.dart';
import '../presentation/mood_trend_screen.dart';

/// 홈 히어로 무드 로깅: 오늘 기분을 1~5로 기록.
class MoodSelector extends ConsumerWidget {
  const MoodSelector({super.key});

  static const _emojis = ['😞', '🙁', '😐', '🙂', '😄'];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final latest = ref.watch(latestMoodProvider);
    final current = latest.asData?.value?['mood_level'] as int?;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text('오늘 기분은 어때요?',
                    style: Theme.of(context).textTheme.titleSmall),
                const Spacer(),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const MoodTrendScreen()),
                  ),
                  child: const Text('추이'),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                for (var i = 0; i < _emojis.length; i++)
                  _MoodButton(
                    emoji: _emojis[i],
                    level: i + 1,
                    selected: current == i + 1,
                    onTap: () async {
                      await ref.read(moodRepositoryProvider).insertMood(i + 1);
                      ref.invalidate(latestMoodProvider);
                    },
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _MoodButton extends StatelessWidget {
  const _MoodButton({
    required this.emoji,
    required this.level,
    required this.selected,
    required this.onTap,
  });

  final String emoji;
  final int level;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: selected
              ? Border.all(color: Theme.of(context).colorScheme.primary, width: 2)
              : null,
        ),
        child: Text(emoji, style: const TextStyle(fontSize: 26)),
      ),
    );
  }
}
