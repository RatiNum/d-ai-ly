import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/accent_colors.dart';
import '../../../core/theme/app_lines.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/settings_provider.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/brand_mark.dart';

/// 사용 설명서 — 입력창, +, 사진·대화, 네 탭, 메뉴를 쪽마다 이름과 한두 문장으로 알린다.
///
/// [asOnboarding] 이면(웹 사용자 테스트의 첫 화면) 설명서 대신 앱 소개 한 쪽만 보이고, 끝낼
/// 때 온보딩을 마친 것으로 적는다. 자세한 설명은 들어간 뒤 화면 짚어 주기가 입력바를 밝혀
/// 가며 한다(11-26: 글로만 된 여섯 쪽보다 직관적이라는 의견). 화면 짚어 주기가 없는
/// 빌드에서는 메뉴 > 사용 설명서로 이 여섯 쪽을 연다.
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
    if (widget.asOnboarding) return _Intro(onStart: _finish);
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
          _GuideItem(icon: icon, label: label, body: body),
      ],
    );
  }
}

/// 설명 한 줄 — 아이콘, 이름, 한두 문장. 테두리 있는 칸.
class _GuideItem extends StatelessWidget {
  const _GuideItem({
    required this.icon,
    required this.label,
    required this.body,
  });

  final IconData icon;
  final String label;
  final String body;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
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
                    style: AppType.size(
                      tt.bodyMedium,
                    ).copyWith(color: scheme.onSurfaceVariant, height: 1.45),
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

/// 첫 화면(웹 사용자 테스트) — 앱 소개 한 쪽. 무엇을 하는 앱인지, 기록이 어디에 남는지,
/// 의견을 어떻게 주는지만 적고, 입력바 쓰는 법은 들어가서 화면을 짚어 가며 알린다.
class _Intro extends StatelessWidget {
  const _Intro({required this.onStart});

  final VoidCallback onStart;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final accent = AccentColors.of(context);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 32, 20, 16),
                children: [
                  const Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: BrandMark(size: 34),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    keepAll(l.introTitle),
                    style: tt.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    keepAll(l.introLead),
                    style: AppType.size(
                      tt.bodyLarge,
                    ).copyWith(color: scheme.onSurfaceVariant, height: 1.5),
                  ),
                  const SizedBox(height: 24),
                  _GuideItem(
                    icon: Icons.short_text_rounded,
                    label: l.guideP1I1,
                    body: l.guideP1I1Body,
                  ),
                  _GuideItem(
                    icon: Icons.lock_outline_rounded,
                    label: l.guideP1I2,
                    body: l.guideP1I2Body,
                  ),
                  _GuideItem(
                    icon: Icons.chat_bubble_outline_rounded,
                    label: l.guideP1I3,
                    body: l.guideP1I3Body,
                  ),
                  const SizedBox(height: 6),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.highlight_alt_rounded,
                        size: 20,
                        color: accent.accent,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          keepAll(l.introFooter),
                          style: AppType.size(tt.bodyMedium).copyWith(
                            color: scheme.onSurface,
                            fontWeight: FontWeight.w600,
                            height: 1.45,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: onStart,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(52),
                  ),
                  child: Text(l.guideStart),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
