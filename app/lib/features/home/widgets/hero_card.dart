import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../providers/calendar_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/mood_provider.dart';
import '../../mood/presentation/mood_trend_screen.dart';

/// 홈 히어로 카드(SOT 확정 UX): 인사말 + 오늘 요약, 우상단 '점선 원형' 무드 로깅.
class HomeHeroCard extends ConsumerWidget {
  const HomeHeroCard({super.key});

  static const _emojis = ['😞', '🙁', '😐', '🙂', '😄'];

  String _greeting() {
    final h = DateTime.now().hour;
    if (h < 6) return '고요한 새벽이에요';
    if (h < 12) return '좋은 아침이에요';
    if (h < 18) return '활기찬 오후예요';
    return '편안한 저녁이에요';
  }

  String _dateLabel() {
    const week = ['월', '화', '수', '목', '금', '토', '일'];
    final now = DateTime.now();
    return '${now.month}월 ${now.day}일 ${week[now.weekday - 1]}요일';
  }

  /// 오늘 기록한 무드(없으면 null).
  int? _todayMood(Map<String, dynamic>? latest) {
    if (latest == null) return null;
    final at = latest['recorded_at'] as String? ?? '';
    final today = DateTime.now().toIso8601String().substring(0, 10);
    if (!at.startsWith(today)) return null;
    return (latest['mood_level'] as num?)?.toInt();
  }

  Future<void> _pickMood(BuildContext context, WidgetRef ref) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        title: const Text('오늘 기분은 어때요?'),
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < _emojis.length; i++)
                InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: () async {
                    await ref.read(moodRepositoryProvider).insertMood(i + 1);
                    ref.invalidate(latestMoodProvider);
                    ref.invalidate(recentMoodsProvider);
                    if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(_emojis[i], style: const TextStyle(fontSize: 30)),
                  ),
                ),
            ],
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const MoodTrendScreen()),
                );
              },
              child: const Text('추이 보기'),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final todayEvents = ref.watch(todayEventsProvider).asData?.value ?? const [];
    final overdue = ref.watch(overdueTasksProvider).asData?.value ?? const [];
    final goals = ref.watch(activeGoalsProvider).asData?.value ?? const [];
    final mood = _todayMood(ref.watch(latestMoodProvider).asData?.value);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            scheme.primaryContainer,
            scheme.primaryContainer.withValues(alpha: 0.55),
          ],
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _greeting(),
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: scheme.onPrimaryContainer,
                      ),
                ),
                const SizedBox(height: 2),
                Text(
                  _dateLabel(),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onPrimaryContainer.withValues(alpha: 0.75),
                      ),
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    _StatChip(icon: Icons.event, label: '오늘 일정 ${todayEvents.length}'),
                    _StatChip(icon: Icons.flag, label: '진행 목표 ${goals.length}'),
                    if (overdue.isNotEmpty)
                      _StatChip(
                        icon: Icons.warning_amber_rounded,
                        label: '밀림 ${overdue.length}',
                        emphasized: true,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // SOT: 무드 로깅 — 히어로 카드 우상단 점선 원형
          InkWell(
            customBorder: const CircleBorder(),
            onTap: () => _pickMood(context, ref),
            child: CustomPaint(
              painter: _DashedCirclePainter(
                color: scheme.onPrimaryContainer.withValues(alpha: 0.6),
              ),
              child: SizedBox(
                width: 56,
                height: 56,
                child: Center(
                  child: mood == null
                      ? Icon(Icons.add,
                          color: scheme.onPrimaryContainer.withValues(alpha: 0.8))
                      : Text(_emojis[mood - 1], style: const TextStyle(fontSize: 26)),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.icon, required this.label, this.emphasized = false});

  final IconData icon;
  final String label;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final fg = emphasized ? scheme.onErrorContainer : scheme.onPrimaryContainer;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: emphasized
            ? scheme.errorContainer
            : scheme.surface.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(label,
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: fg)),
        ],
      ),
    );
  }
}

/// 점선 원 테두리 페인터.
class _DashedCirclePainter extends CustomPainter {
  const _DashedCirclePainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final rect = Rect.fromCircle(
      center: Offset(size.width / 2, size.height / 2),
      radius: size.width / 2 - 2,
    );
    const dashes = 14;
    const sweep = 2 * math.pi / dashes * 0.55;
    for (var i = 0; i < dashes; i++) {
      canvas.drawArc(rect, 2 * math.pi * i / dashes, sweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(_DashedCirclePainter oldDelegate) => oldDelegate.color != color;
}
