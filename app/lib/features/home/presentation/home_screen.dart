import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../diary/widgets/diary_sheet.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/nudge_provider.dart';
import '../../goals/widgets/goal_detail_sheet.dart';
import '../../insights/presentation/weekly_report_screen.dart';
import '../../nudge/presentation/nudge_inbox_screen.dart';
import '../../search/presentation/search_screen.dart';
import '../../settings/presentation/settings_screen.dart';
import '../../suggestions/widgets/time_pattern_card.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/brand_mark.dart';
import '../../../shared/widgets/type_badge.dart';
import '../widgets/hero_card.dart';
import '../widgets/overdue_banner.dart';
import '../widgets/today_card.dart';
import '../widgets/xp_card.dart';
import '../../chat/widgets/chat_import.dart';
import '../../../shared/layout.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    final unread = ref.watch(unreadNudgeCountProvider).valueOrNull ?? 0;
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      // 가운데 D-AI-LY 마크, 왼쪽은 기록하기(일기·대화 가져오기·리포트), 오른쪽은
      // 확인하기(알림·검색·설정). 마크가 정확히 가운데에 오도록 양쪽을 같은 폭으로 나눈다.
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 4,
        title: Row(
          children: [
            Expanded(
              child: Row(
                children: [
                  _HeaderButton(
                    icon: const Icon(Icons.edit_note),
                    tooltip: l.diaryTooltip,
                    onPressed: () => DiarySheet.show(context),
                  ),
                  _HeaderButton(
                    icon: const Icon(Icons.forum_outlined),
                    tooltip: l.chatImportTooltip,
                    onPressed: () => openChatImport(context, ref),
                  ),
                  _HeaderButton(
                    icon: const Icon(Icons.insights_outlined),
                    tooltip: l.reportTooltip,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const WeeklyReportScreen(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const BrandMark(size: 24),
            Expanded(
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  _HeaderButton(
                    icon: unread > 0
                        ? Badge(
                            label: Text('$unread'),
                            child: const Icon(Icons.notifications),
                          )
                        : const Icon(Icons.notifications_none),
                    tooltip: l.tooltipNudge,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const NudgeInboxScreen(),
                      ),
                    ),
                  ),
                  _HeaderButton(
                    icon: const Icon(Icons.search),
                    tooltip: l.tooltipSearch,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SearchScreen()),
                    ),
                  ),
                  _HeaderButton(
                    icon: const Icon(Icons.settings),
                    tooltip: l.tooltipSettings,
                    onPressed: () => Navigator.of(context).push(
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      body: goals.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text(keepAll(l.loadFailed('$e')))),
        data: (list) {
          return ListView(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              listBottomPadding(context),
            ),
            children: [
              const HomeHeroCard(),
              const SizedBox(height: 12),
              // 평소 이 시간쯤 기록하던 지출(없으면 자리를 차지하지 않는다).
              const TimePatternCard(),
              const OverdueBanner(),
              // 밀림 배너의 '오늘로 옮기기'와 짝을 이루는 오늘 요약 카드.
              const TodayCard(),
              const XpCard(),
              const SizedBox(height: 12),
              Text(
                AppLocalizations.of(context)!.homeGoalsSection,
                style: Theme.of(
                  context,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 8),
              if (list.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(keepAll(AppLocalizations.of(context)!.homeEmpty)),
                )
              else
                for (final g in list) _HomeGoalCard(goal: g),
            ],
          );
        },
      ),
    );
  }
}

/// 홈 목표 카드 — 탭 시 목표 상세 시트로 진입하고,
/// 진행 바 아래에 '다음 할 일' 한 줄을 미리 보여준다(Todoist 프로젝트 행 패턴).
class _HomeGoalCard extends ConsumerWidget {
  const _HomeGoalCard({required this.goal});

  final Map<String, dynamic> goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final goalId = goal['id'] as int;
    // goals_screen 과 동일 규칙: 미완료를 예정일 오름차순으로 정렬해 첫 건 사용.
    final tasks = ref.watch(tasksProvider(goalId)).valueOrNull ?? const [];
    final pending = tasks.where((t) => t['is_done'] != 1).toList()
      ..sort(
        (a, b) => ((a['scheduled_date'] as String?) ?? '9999').compareTo(
          (b['scheduled_date'] as String?) ?? '9999',
        ),
      );
    final next = pending.isEmpty
        ? null
        : (pending.first['title'] as String? ?? '');

    return Card(
      child: ListTile(
        onTap: () => GoalDetailSheet.show(context, goal),
        leading: TypeBadge(type: goal['type'] as String? ?? ''),
        title: Text(
          goal['title'] as String? ?? '',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LinearProgressIndicator(
                value: ((goal['progress'] as num?)?.toDouble() ?? 0) / 100,
                minHeight: 6,
                borderRadius: BorderRadius.circular(AppRadius.xs),
              ),
              if (next != null && next.isNotEmpty) ...[
                const SizedBox(height: 4),
                Row(
                  children: [
                    Icon(
                      Icons.arrow_forward,
                      size: 12,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        l.nextTaskPrefix(next),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: AppType.size(
                          tt.bodySmall,
                        ).copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        trailing: Text(
          '${((goal['progress'] as num?)?.round() ?? 0)}%',
          style: AppType.size(
            tt.bodyMedium,
          ).copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// 머리줄 아이콘 — 폭이 좁은 휴대폰(360pt)에서도 양쪽 세 개씩과 가운데 마크가 한 줄에
/// 들어가도록 기본(48)보다 조금 촘촘하게(40) 둔다. 누르는 영역은 40pt 로 유지된다.
class _HeaderButton extends StatelessWidget {
  const _HeaderButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  final Widget icon;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => IconButton(
    icon: icon,
    tooltip: tooltip,
    onPressed: onPressed,
    visualDensity: VisualDensity.compact,
    constraints: const BoxConstraints.tightFor(width: 40, height: 40),
    padding: EdgeInsets.zero,
  );
}
