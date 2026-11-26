import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme/accent_colors.dart';

/// Todoist 식 라운드 체크박스 — 탭 시 채움 애니메이션 + 가벼운 햅틱.
/// 목표 태스크 행·홈 오늘 요약 카드가 공용으로 사용한다.
///
/// 스크린리더에는 체크박스(checked)로 알려지고 제 노드를 가진다 — 탭 동작이 감싼
/// 카드 노드로 새 나가면 카드를 두 번 탭하는 것만으로 할 일이 완료됐다. 제목과 한
/// 덩어리로 읽히게 하려면 호출부가 행을 MergeSemantics 로 감싼다.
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

  /// 탭 영역의 한 변 — 보이는 원보다 넓게(최소 48).
  static const double tapTarget = kMinInteractiveDimension;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // 끝낸 표시는 포인트 색(기본 팔레트는 에메랄드).
    final accent = AccentColors.of(context);
    return Semantics(
      container: true,
      checked: checked,
      enabled: onTap != null,
      // 물결·호버는 예전 크기(원 + 둘레 6)의 원으로, 탭 영역만 48 로 넓힌다.
      child: InkResponse(
        radius: size / 2 + 6,
        onTap: onTap == null
            ? null
            : () {
                HapticFeedback.lightImpact();
                onTap!();
              },
        child: SizedBox.square(
          dimension: math.max(tapTarget, size + 12),
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutCubic,
              width: size,
              height: size,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: checked ? accent.accent : Colors.transparent,
                border: Border.all(
                  color: checked ? accent.accent : scheme.outlineVariant,
                  width: 2,
                ),
              ),
              child: AnimatedScale(
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOutBack,
                scale: checked ? 1 : 0,
                child: Icon(
                  Icons.check,
                  size: size - 8,
                  color: accent.onAccent,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
