import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../keep_all.dart';

/// 화면이 비었을 때 아이콘 + 안내문을 보여주는 공용 위젯.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.actionIcon = Icons.add,
    this.actionBusy = false,
  });

  final IconData icon;
  final String title;
  final String? subtitle;

  /// 다음 행동을 바로 제안하는 CTA(둘 다 넘겨야 렌더 — 기존 호출부 회귀 없음).
  final String? actionLabel;
  final VoidCallback? onAction;

  /// CTA 앞 아이콘. 만들기가 아닌 행동(예: 이번 주 회고 보기)이면 바꾼다.
  final IconData actionIcon;

  /// 누른 일이 끝나기를 기다리는 중 — 버튼을 잠그고 아이콘 자리에 진행 표시를 둔다.
  final bool actionBusy;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 96,
              height: 96,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.primaryContainer.withValues(alpha: 0.45),
              ),
              child: Icon(icon, size: 44, color: scheme.primary),
            ),
            const SizedBox(height: 18),
            // 제목·안내 모두 어절 단위로 줄을 바꾼다 — 짧은 제목도 글자를 키우면 넘친다.
            Text(
              keepAll(title),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 6),
              Text(
                keepAll(subtitle!),
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            if (actionLabel != null && onAction != null) ...[
              const SizedBox(height: 16),
              // tonal 이라 primaryContainer 토큰 기반 — 다크 대비 자동.
              FilledButton.tonalIcon(
                icon: actionBusy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(actionIcon, size: 18),
                // 라벨도 어절 단위로, 두 줄이 되면 가운데 정렬(글자 2배에서 '보/기'로 갈라졌다).
                label: Text(keepAll(actionLabel!), textAlign: TextAlign.center),
                onPressed: actionBusy ? null : onAction,
              ),
            ],
          ],
        ),
      ),
    );
    // 평소에는 가운데, 좁은 화면·큰 글자로 높이가 모자라면 넘치지 않고 스크롤한다.
    // 아래 여백(MediaQuery.padding.bottom)은 탭 화면에서는 독(입력바+탭바) 높이, 푸시한
    // 화면에서는 기기 안전 영역이다 — 그만큼 빼고 가운데를 잡고, 스크롤 끝에서도 CTA 가
    // 독 뒤에 남지 않게 그만큼 더 스크롤되게 한다.
    final inset = MediaQuery.paddingOf(context).bottom;
    return LayoutBuilder(
      builder: (context, box) {
        if (!box.hasBoundedHeight) return content;
        return SingleChildScrollView(
          padding: EdgeInsets.only(bottom: inset),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: math.max(0, box.maxHeight - inset),
            ),
            child: content,
          ),
        );
      },
    );
  }
}
