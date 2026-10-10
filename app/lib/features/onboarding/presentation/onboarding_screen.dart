import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/settings_provider.dart';
import '../../../shared/keep_all.dart';

/// 4단계 온보딩(최초 1회). 완료 시 prefs 저장 후 메인으로.
/// 디자인: 배경 장식 원 + 페이지별 액센트 이중 원 히어로 + 애니메이션 점 인디케이터.
class OnboardingScreen extends ConsumerStatefulWidget {
  const OnboardingScreen({super.key});

  @override
  ConsumerState<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends ConsumerState<OnboardingScreen> {
  final PageController _controller = PageController();
  int _page = 0;

  static const _icons = [
    Icons.bolt,
    Icons.flag,
    Icons.notifications_active,
    Icons.lock,
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    await ref.read(appPrefsProvider).setOnboarded();
    ref.invalidate(onboardedProvider);
  }

  /// 페이지별 액센트(bg, fg).
  (Color, Color) _accent(ColorScheme s, int i) => switch (i) {
    1 => (s.tertiaryContainer, s.onTertiaryContainer),
    2 => (s.secondaryContainer, s.onSecondaryContainer),
    _ => (s.primaryContainer, s.onPrimaryContainer),
  };

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final pages = [
      (icon: _icons[0], title: l.onbTitle1, body: l.onbBody1),
      (icon: _icons[1], title: l.onbTitle2, body: l.onbBody2),
      (icon: _icons[2], title: l.onbTitle3, body: l.onbBody3),
      (icon: _icons[3], title: l.onbTitle4, body: l.onbBody4),
    ];
    final isLast = _page == pages.length - 1;

    return Scaffold(
      body: Stack(
        children: [
          // 배경 장식 원(우상단·좌하단) — 히어로 카드와 같은 시각 언어
          Positioned(
            top: -90,
            right: -70,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primaryContainer.withValues(alpha: 0.35),
              ),
            ),
          ),
          Positioned(
            bottom: 120,
            left: -80,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.tertiaryContainer.withValues(alpha: 0.25),
              ),
            ),
          ),
          SafeArea(
            child: Column(
              children: [
                // 브랜드 워드마크
                Padding(
                  padding: const EdgeInsets.only(top: 20),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.bolt, size: 20, color: scheme.primary),
                      const SizedBox(width: 4),
                      Text(
                        'D-AI-LY',
                        style:
                            AppType.size(
                              Theme.of(context).textTheme.titleMedium,
                            ).copyWith(
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: scheme.primary,
                            ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    onPageChanged: (i) => setState(() => _page = i),
                    itemCount: pages.length,
                    itemBuilder: (context, i) {
                      final p = pages[i];
                      final (bg, fg) = _accent(scheme, i);
                      return Padding(
                        padding: const EdgeInsets.all(32),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // 이중 원 히어로 배지
                            Container(
                              width: 150,
                              height: 150,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: bg.withValues(alpha: 0.45),
                              ),
                              child: Center(
                                child: Container(
                                  width: 108,
                                  height: 108,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: bg,
                                  ),
                                  child: Icon(p.icon, size: 50, color: fg),
                                ),
                              ),
                            ),
                            const SizedBox(height: 40),
                            Text(
                              p.title,
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              keepAll(p.body),
                              textAlign: TextAlign.center,
                              style: Theme.of(context).textTheme.bodyLarge
                                  ?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    height: 1.55,
                                  ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                // 애니메이션 점 인디케이터(활성 = 알약형)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < pages.length; i++)
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        curve: Curves.easeOut,
                        width: i == _page ? 22 : 8,
                        height: 8,
                        margin: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(AppRadius.xs),
                          color: i == _page
                              ? scheme.primary
                              : scheme.outlineVariant,
                        ),
                      ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                  child: Row(
                    children: [
                      // 마지막 페이지에선 건너뛰기 숨김(공간은 유지)
                      Opacity(
                        opacity: isLast ? 0 : 1,
                        child: IgnorePointer(
                          ignoring: isLast,
                          child: TextButton(
                            onPressed: _finish,
                            child: Text(l.onbSkip),
                          ),
                        ),
                      ),
                      const Spacer(),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 26,
                            vertical: 14,
                          ),
                        ),
                        onPressed: () {
                          if (isLast) {
                            _finish();
                          } else {
                            _controller.nextPage(
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            );
                          }
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              isLast ? l.onbStart : l.onbNext,
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            if (!isLast) ...[
                              const SizedBox(width: 6),
                              const Icon(Icons.arrow_forward_rounded, size: 18),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
