import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_lines.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../../diary/widgets/diary_sheet.dart';
import '../../insights/presentation/weekly_report_screen.dart';
import '../../onboarding/coach/coach_tour.dart';
import '../../onboarding/presentation/usage_guide_screen.dart';

/// 메뉴 시트의 한 줄 — 아이콘, 이름, 무엇을 하는지 한 문장.
class AppMenuItem {
  const AppMenuItem({
    required this.id,
    required this.icon,
    required this.label,
    required this.description,
    required this.onSelected,
  });

  /// 테스트에서 줄을 찾는 이름(`Key('menu-$id')`).
  final String id;
  final IconData icon;
  final String label;
  final String description;

  /// 시트가 닫힌 뒤 부른다.
  final VoidCallback onSelected;
}

/// 머리줄 왼쪽의 '메뉴' 버튼(2026-11-26).
///
/// 머리줄에 아이콘만 늘어서 있으면 무엇을 하는 버튼인지 알기 어렵다는 지적에 따라, 설정·알림·
/// 검색·사진 스캔·추가(+)처럼 모양만으로 뜻이 보이는 것만 머리줄에 남기고 나머지는 이름과
/// 설명이 붙은 시트 하나에 모은다. 시트 위쪽은 지금 탭의 기능([items], 제목 [title]),
/// 아래쪽은 어느 탭에서나 같은 '기록하고 돌아보기'(일기·사용 설명서·주간 회고)다. 대화 읽기는 입력바가
/// 한다(대화를 붙여 넣어 보내거나, 사진 버튼으로 스크린샷·대화 파일을 고른다).
class AppMenuButton extends ConsumerWidget {
  const AppMenuButton({super.key, this.title, this.items = const []});

  /// 지금 탭의 칸 제목(예: '목표'). [items] 가 비면 쓰지 않는다.
  final String? title;
  final List<AppMenuItem> items;

  static const buttonKey = Key('appMenuButton');

  /// AppBar.leading 에 둘 때의 폭.
  static const double leadingWidth = 100;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    // 머리줄 높이는 고정이라 글자를 크게 해도 1.3배까지만 키우고, 그래도 넘치면 줄인다.
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: Align(
          alignment: Alignment.centerLeft,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: OutlinedButton.icon(
              key: buttonKey,
              onPressed: () => _open(context, ref),
              icon: const Icon(Icons.menu, size: 20),
              label: Text(l.menuButton),
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                foregroundColor: scheme.onSurface,
                side: BorderSide(color: AppLines.strong(scheme)),
                shape: const StadiumBorder(),
                textStyle: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final l = AppLocalizations.of(context)!;
    // 화면 짚어 주기가 켜진 빌드(웹 사용자 테스트)는 글 설명서 대신 '사용법 다시 보기'.
    final tour = CoachTourScope.maybeOf(context);
    final common = [
      AppMenuItem(
        id: 'diary',
        icon: Icons.edit_note,
        label: l.diaryTooltip,
        description: l.menuDiaryDesc,
        onSelected: () => DiarySheet.show(context),
      ),
      if (tour != null)
        AppMenuItem(
          id: 'tour',
          icon: Icons.highlight_alt_rounded,
          label: l.coachReplay,
          description: l.coachReplayDesc,
          onSelected: tour.replay,
        )
      else
        AppMenuItem(
          id: 'guide',
          icon: Icons.menu_book_outlined,
          label: l.guideTitle,
          description: l.menuGuideDesc,
          onSelected: () => UsageGuideScreen.show(context),
        ),
      AppMenuItem(
        id: 'report',
        icon: Icons.insights_outlined,
        label: l.reportTooltip,
        description: l.menuReportDesc,
        onSelected: () => Navigator.of(
          context,
        ).push(MaterialPageRoute(builder: (_) => const WeeklyReportScreen())),
      ),
    ];
    final picked = await showModalBottomSheet<AppMenuItem>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => AppMenuSheet(
        sections: [
          if (items.isNotEmpty) (title ?? '', items),
          (l.menuSectionCommon, common),
        ],
      ),
    );
    if (picked == null || !context.mounted) return;
    picked.onSelected();
  }
}

/// 메뉴 시트 — 칸 제목 아래에 테두리 있는 줄을 쌓는다. 줄을 누르면 그 줄을 돌려주며 닫힌다.
class AppMenuSheet extends StatelessWidget {
  const AppMenuSheet({super.key, required this.sections});

  final List<(String, List<AppMenuItem>)> sections;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        Text(
          l.menuButton,
          style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        for (final (title, items) in sections) ...[
          const SizedBox(height: 16),
          if (title.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                title,
                style: AppType.size(tt.labelLarge).copyWith(
                  fontWeight: FontWeight.w700,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: _MenuTile(item: item),
            ),
        ],
      ],
    );
  }
}

class _MenuTile extends StatelessWidget {
  const _MenuTile({required this.item});

  final AppMenuItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Material(
      color: scheme.surface,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.md),
        side: BorderSide(color: AppLines.soft(scheme)),
      ),
      child: InkWell(
        key: Key('menu-${item.id}'),
        onTap: () => Navigator.of(context).pop(item),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                child: Icon(item.icon, color: scheme.onPrimaryContainer),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      keepAll(item.label),
                      style: AppType.size(
                        tt.titleSmall,
                      ).copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      keepAll(item.description),
                      style: AppType.size(
                        tt.bodySmall,
                      ).copyWith(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Icon(Icons.chevron_right, color: scheme.onSurfaceVariant),
            ],
          ),
        ),
      ),
    );
  }
}
