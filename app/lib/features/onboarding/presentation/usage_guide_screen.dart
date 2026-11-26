import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/accent_colors.dart';
import '../../../core/theme/app_lines.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/settings_provider.dart';
import '../../../shared/keep_all.dart';

/// 사용 설명서 — 입력창, +, 사진·대화, 네 탭, 메뉴를 쪽마다 이름과 한두 문장으로 알린다.
///
/// 웹 사용자 테스트 빌드는 처음 열 때 이것을 온보딩으로 보여 준다(11-26: 지인에게 링크만
/// 보내 의견을 직접 받으므로 동의·설문·과제 없이 설명서만). 어느 빌드에서나 메뉴 > 사용
/// 설명서로 다시 연다. [asOnboarding] 이면 끝낼 때 온보딩을 마친 것으로 적는다.
class UsageGuideScreen extends ConsumerStatefulWidget {
  const UsageGuideScreen({super.key, this.asOnboarding = false});

  final bool asOnboarding;

  static Future<void> show(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute(builder: (_) => const UsageGuideScreen()));

  @override
  ConsumerState<UsageGuideScreen> createState() => _UsageGuideScreenState();
}

typedef _Page = ({
  IconData icon,
  String title,
  List<(IconData, String, String)> items,
});

class _UsageGuideScreenState extends ConsumerState<UsageGuideScreen> {
  final _controller = PageController();
  int _page = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (widget.asOnboarding) {
      await ref.read(appPrefsProvider).setOnboarded();
      ref.invalidate(onboardedProvider);
    } else if (mounted) {
      Navigator.of(context).pop();
    }
  }

  List<_Page> _pages(AppLocalizations l) => [
    (
      icon: Icons.menu_book_rounded,
      title: l.guideP1Title,
      items: [
        (Icons.short_text_rounded, l.guideP1I1, l.guideP1I1Body),
        (Icons.lock_outline_rounded, l.guideP1I2, l.guideP1I2Body),
        (Icons.chat_bubble_outline_rounded, l.guideP1I3, l.guideP1I3Body),
      ],
    ),
    (
      icon: Icons.keyboard_rounded,
      title: l.guideP2Title,
      items: [
        (Icons.event_rounded, l.guideP2I1, l.guideP2I1Body),
        (Icons.payments_outlined, l.guideP2I2, l.guideP2I2Body),
        (Icons.flag_outlined, l.guideP2I3, l.guideP2I3Body),
        (Icons.call_split_rounded, l.guideP2I4, l.guideP2I4Body),
      ],
    ),
    (
      icon: Icons.add_circle_outline_rounded,
      title: l.guideP3Title,
      items: [
        (Icons.add_rounded, l.guideP3I1, l.guideP3I1Body),
        (Icons.tab_rounded, l.guideP3I2, l.guideP3I2Body),
        (Icons.mic_none_rounded, l.guideP3I3, l.guideP3I3Body),
      ],
    ),
    (
      icon: Icons.photo_camera_outlined,
      title: l.guideP4Title,
      items: [
        (Icons.photo_camera_outlined, l.guideP4I1, l.guideP4I1Body),
        (Icons.shield_outlined, l.guideP4I2, l.guideP4I2Body),
        (Icons.content_paste_rounded, l.guideP4I3, l.guideP4I3Body),
      ],
    ),
    (
      icon: Icons.dashboard_outlined,
      title: l.guideP5Title,
      items: [
        (Icons.home_outlined, l.guideP5I1, l.guideP5I1Body),
        (Icons.flag_outlined, l.guideP5I2, l.guideP5I2Body),
        (Icons.calendar_month_outlined, l.guideP5I3, l.guideP5I3Body),
        (Icons.account_balance_wallet_outlined, l.guideP5I4, l.guideP5I4Body),
      ],
    ),
    (
      icon: Icons.menu_rounded,
      title: l.guideP6Title,
      items: [
        (Icons.menu_rounded, l.guideP6I1, l.guideP6I1Body),
        (Icons.edit_outlined, l.guideP6I2, l.guideP6I2Body),
        (Icons.settings_outlined, l.guideP6I3, l.guideP6I3Body),
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final pages = _pages(l);
    final last = _page == pages.length - 1;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(l.guideTitle),
        actions: [
          TextButton(
            onPressed: _finish,
            child: Text(widget.asOnboarding ? l.guideSkip : l.guideDone),
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) => setState(() => _page = i),
                children: [for (final p in pages) _GuidePage(page: p)],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Row(
                children: [
                  // 쪽 점 — 지금 쪽은 길게, 포인트 색으로.
                  Semantics(
                    label: '${_page + 1} / ${pages.length}',
                    child: Row(
                      children: [
                        for (var i = 0; i < pages.length; i++)
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            margin: const EdgeInsets.only(right: 6),
                            width: i == _page ? 20 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: i == _page
                                  ? AccentColors.of(context).accent
                                  : scheme.outlineVariant,
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: last
                        ? _finish
                        : () => _controller.nextPage(
                            duration: const Duration(milliseconds: 280),
                            curve: Curves.easeOutCubic,
                          ),
                    child: Text(
                      last
                          ? (widget.asOnboarding ? l.guideStart : l.guideDone)
                          : l.guideNext,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GuidePage extends StatelessWidget {
  const _GuidePage({required this.page});

  final _Page page;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final accent = AccentColors.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
      children: [
        // 목록 칸은 가로로 늘어나므로 왼쪽에 붙여 제 크기로 둔다.
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: Container(
            width: 56,
            height: 56,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: accent.accentSoft,
              borderRadius: BorderRadius.circular(AppRadius.lg),
            ),
            child: Icon(page.icon, color: accent.accent, size: 28),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          keepAll(page.title),
          style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 16),
        for (final (icon, label, body) in page.items)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(color: AppLines.soft(scheme)),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(icon, size: 22, color: scheme.onSurface),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          keepAll(label),
                          style: AppType.size(
                            tt.titleSmall,
                          ).copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          keepAll(body),
                          style: AppType.size(tt.bodyMedium).copyWith(
                            color: scheme.onSurfaceVariant,
                            height: 1.45,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
