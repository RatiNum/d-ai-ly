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
                label: Text(actionLabel!),
                onPressed: actionBusy ? null : onAction,
              ),
            ],
          ],
        ),
      ),
    );
    // 평소에는 가운데, 좁은 화면·큰 글자로 높이가 모자라면 넘치지 않고 스크롤한다.
    return LayoutBuilder(
      builder: (context, box) {
        if (!box.hasBoundedHeight) return content;
        return SingleChildScrollView(
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: box.maxHeight),
            child: content,
          ),
        );
      },
    );
  }
}
