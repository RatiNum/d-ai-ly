import 'dart:math' as math;

import 'package:intl/intl.dart';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_lines.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/theme/palette_style.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/mood_provider.dart';
import '../../../providers/streak_provider.dart';
import '../../mood/presentation/mood_trend_screen.dart';

// 이모지는 아이콘처럼 쓰는 그림이라 글자 역할 크기에 묶지 않는다(역할 크기를 바꿔도 그대로).
const double _pickerEmojiSize = 30;
const double _todayEmojiSize = 26;

/// 홈 히어로 카드(SOT 확정 UX): 인사말 + 오늘 요약, 우상단 '점선 원형' 무드 로깅.
class HomeHeroCard extends ConsumerWidget {
  const HomeHeroCard({super.key});

  static const _emojis = ['😞', '🙁', '😐', '🙂', '😄'];

  String _greeting(AppLocalizations l) {
    final h = DateTime.now().hour;
    if (h < 6) return l.greetDawn;
    if (h < 12) return l.greetMorning;
    if (h < 18) return l.greetAfternoon;
    return l.greetEvening;
  }

  String _dateLabel(BuildContext context) {
    final now = DateTime.now();
    final locale = Localizations.localeOf(context).languageCode;
    if (locale == 'ko') {
      const week = ['월', '화', '수', '목', '금', '토', '일'];
      return '${now.month}월 ${now.day}일 ${week[now.weekday - 1]}요일';
    }
    return DateFormat('EEEE, MMM d', locale).format(now);
  }

  /// 오늘 기록한 무드(없으면 null).
  int? _todayMood(Map<String, dynamic>? latest) {
    if (latest == null) return null;
    final at = latest['recorded_at'] as String? ?? '';
    final today = todayYmd();
    if (!at.startsWith(today)) return null;
    return (latest['mood_level'] as num?)?.toInt();
  }

  Future<void> _pickMood(BuildContext context, WidgetRef ref) async {
    await showDialog<void>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => SimpleDialog(
        title: Text(AppLocalizations.of(context)!.moodDialogTitle),
        contentPadding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
            children: [
              for (var i = 0; i < _emojis.length; i++)
                InkWell(
                  borderRadius: BorderRadius.circular(AppRadius.xl),
                  onTap: () async {
                    await ref.read(moodRepositoryProvider).insertMood(i + 1);
                    ref.invalidate(latestMoodProvider);
                    ref.invalidate(recentMoodsProvider);
                    if (dialogContext.mounted) {
                      Navigator.of(dialogContext).pop();
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.all(6),
                    child: Text(
                      _emojis[i],
                      style: const TextStyle(fontSize: _pickerEmojiSize),
                    ),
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
              child: Text(AppLocalizations.of(context)!.moodTrend),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final l = AppLocalizations.of(context)!;
    // 날짜 머리·오늘 기분은 지금 시각으로 그린다 — 자정을 넘기면 다시 그린다.
    ref.watch(currentDayProvider);
    final todayEvents = ref.watch(todayEventsProvider).valueOrNull ?? const [];
    final overdue = ref.watch(overdueTasksProvider).valueOrNull ?? const [];
    final goals = ref.watch(activeGoalsProvider).valueOrNull ?? const [];
    // 전 habit 목표 최대 스트릭 — 2일 이상일 때만 칩으로 보여 준다.
    final maxStreak = ref.watch(maxHabitStreakProvider).valueOrNull ?? 0;
    final mood = _todayMood(ref.watch(latestMoodProvider).valueOrNull);
    // 그라데이션 조리법은 팔레트마다 다르다(PaletteStyle) — 확장이 없으면 기본 조리법.
    final style = PaletteStyle.of(context);

    return ClipRRect(
      borderRadius: BorderRadius.circular(AppRadius.xl),
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            stops: style.heroGradientStops,
            colors: style.heroGradientColors,
          ),
        ),
        // 테두리는 장식 원 위에 그린다(원이 가장자리를 가리지 않게).
        child: DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(AppRadius.xl),
            border: Border.all(
              color: AppLines.tinted(scheme.onPrimaryContainer),
            ),
          ),
          child: Stack(
            children: [
              // 장식 원(우하단 크게, 좌상단 작게) — 밋밋함 완화용 배경 레이어
              Positioned(
                right: -30,
                bottom: -40,
                child: Container(
                  width: 140,
                  height: 140,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.surface.withValues(alpha: 0.18),
                  ),
                ),
              ),
              Positioned(
                left: -20,
                top: -30,
                child: Container(
                  width: 90,
                  height: 90,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: scheme.surface.withValues(alpha: 0.10),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            _greeting(l),
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onPrimaryContainer,
                                ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            _dateLabel(context),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: scheme.onPrimaryContainer.withValues(
                                    alpha: 0.75,
                                  ),
                                ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _StatChip(
                                icon: Icons.event,
                                label: l.chipTodayEvents(todayEvents.length),
                              ),
                              _StatChip(
                                icon: Icons.flag,
                                label: l.chipActiveGoals(goals.length),
                              ),
                              if (maxStreak >= 2)
                                _StatChip(
                                  icon: Icons.local_fire_department,
                                  label: l.chipStreak(maxStreak),
                                ),
                              if (overdue.isNotEmpty)
                                _StatChip(
                                  icon: Icons.warning_amber_rounded,
                                  label: l.chipOverdue(overdue.length),
                                  emphasized: true,
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    // SOT: 무드 로깅 — 히어로 카드 우상단 점선 원형. 그림뿐이라 스크린리더에는
                    // 이름 붙은 버튼(기록했으면 그 이모지가 값)으로 알린다.
                    Semantics(
                      container: true,
                      button: true,
                      label: l.moodLogButton,
                      value: mood == null ? null : _emojis[mood - 1],
                      excludeSemantics: true,
                      onTap: () => _pickMood(context, ref),
                      child: Tooltip(
                        message: l.moodLogButton,
                        excludeFromSemantics: true,
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: () => _pickMood(context, ref),
                          child: CustomPaint(
                            painter: _DashedCirclePainter(
                              color: scheme.onPrimaryContainer.withValues(
                                alpha: 0.6,
                              ),
                            ),
                            child: SizedBox(
                              width: 56,
                              height: 56,
                              child: Center(
                                child: mood == null
                                    ? Icon(
                                        Icons.add,
                                        color: scheme.onPrimaryContainer
                                            .withValues(alpha: 0.8),
                                      )
                                    : Text(
                                        _emojis[mood - 1],
                                        style: const TextStyle(
                                          fontSize: _todayEmojiSize,
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({
    required this.icon,
    required this.label,
    this.emphasized = false,
  });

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
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: AppLines.tinted(fg)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppType.size(
              Theme.of(context).textTheme.bodySmall,
            ).copyWith(fontWeight: FontWeight.w600, color: fg),
          ),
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
  bool shouldRepaint(_DashedCirclePainter oldDelegate) =>
      oldDelegate.color != color;
}
