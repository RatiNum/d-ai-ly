import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/nudge_provider.dart';
import '../../goals/widgets/goal_detail_sheet.dart';
import '../../menu/widgets/app_menu.dart';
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
import '../../../shared/layout.dart';
import '../../onboarding/coach/coach_tour.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final goals = ref.watch(activeGoalsProvider);
    final unread = ref.watch(unreadNudgeCountProvider).valueOrNull ?? 0;
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      // 가운데 D-AI-LY 마크, 왼쪽은 이름 붙은 '메뉴'(일기·주간 회고를
      // 설명과 함께 모은 시트), 오른쪽은 모양만으로 뜻이 보이는 알림·검색·설정.
      appBar: AppBar(
        automaticallyImplyLeading: false,
        titleSpacing: 0,
        title: HomeHeader(unread: unread),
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
              // 화면 짚어 주기가 밝히는 자리(오늘 요약·기분, 레벨·XP).
              const CoachAnchor(id: 'home.hero', child: HomeHeroCard()),
              const SizedBox(height: 12),
              // 평소 이 시간쯤 기록하던 지출(없으면 자리를 차지하지 않는다).
              const TimePatternCard(),
              const OverdueBanner(),
              // 밀림 배너의 '오늘로 옮기기'와 짝을 이루는 오늘 요약 카드.
              const TodayCard(),
              const CoachAnchor(id: 'home.level', child: XpCard()),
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

/// 홈 머리줄(11-27). 'D-AI-LY' 글자를 화면 한가운데에 두고 마크는 그 왼쪽에 단다. 메뉴와
/// 아이콘은 양 끝에 겹쳐 놓아, 양쪽 폭이 달라도 가운데가 흔들리지 않는다. 메뉴 버튼은 다른
/// 탭(AppBar.leading)과 같은 자리(왼쪽 8)에 온다.
class HomeHeader extends StatelessWidget {
  const HomeHeader({super.key, required this.unread});

  final int unread;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: LayoutBuilder(
        builder: (context, c) => SizedBox(
          width: c.maxWidth,
          child: Stack(
            alignment: Alignment.center,
            children: [
              // 메뉴 버튼 끝(약 90)과 겹치지 않을 폭 안에서만 그린다 — 좁으면 줄인다.
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: (c.maxWidth - 180).clamp(0, double.infinity),
                ),
                child: const FittedBox(
                  fit: BoxFit.scaleDown,
                  child: BrandMark(
                    key: Key('home-brand'),
                    size: 24,
                    centerWordmark: true,
                  ),
                ),
              ),
              const Align(
                alignment: Alignment.centerLeft,
                child: AppMenuButton(),
              ),
              Align(
                alignment: Alignment.centerRight,
                child: Padding(
                  padding: const EdgeInsets.only(right: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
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
                          MaterialPageRoute(
                            builder: (_) => const SearchScreen(),
                          ),
                        ),
                      ),
                      _HeaderButton(
                        icon: const Icon(Icons.settings),
                        tooltip: l.tooltipSettings,
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute(
                            builder: (_) => const SettingsScreen(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 머리줄 아이콘 — 폭이 좁은 휴대폰(360pt)에서도 왼쪽 메뉴, 가운데 마크, 오른쪽 세 개가
/// 한 줄에 들어가도록 기본(48)보다 조금 촘촘하게(40) 둔다. 누르는 영역은 40pt 로 유지된다.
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
