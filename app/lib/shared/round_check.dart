import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Todoist 식 라운드 체크박스 — 탭 시 채움 애니메이션 + 가벼운 햅틱.
/// 목표 태스크 행·홈 오늘 요약 카드가 공용으로 사용한다.
class RoundCheck extends StatelessWidget {
  const RoundCheck({
    super.key,
    required this.checked,
    this.onTap,
    this.size = 24,
  });

  final bool checked;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return InkWell(
      customBorder: const CircleBorder(),
      onTap: onTap == null
          ? null
          : () {
              HapticFeedback.lightImpact();
              onTap!();
            },
      child: Padding(
        // 터치 타깃 확보(시각 크기와 분리).
        padding: const EdgeInsets.all(6),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          width: size,
          height: size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: checked ? scheme.primary : Colors.transparent,
            border: Border.all(
              color: checked ? scheme.primary : scheme.outlineVariant,
              width: 2,
            ),
          ),
          child: AnimatedScale(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutBack,
            scale: checked ? 1 : 0,
            child: Icon(Icons.check, size: size - 8, color: scheme.onPrimary),
          ),
        ),
      ),
    );
  }
}
