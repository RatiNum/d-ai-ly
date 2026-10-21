import 'package:flutter/material.dart';

/// 행을 옆으로 밀 때 뒤에 드러나는 동작 면 — 아이콘과 이름을 미는 쪽 끝에 둔다.
/// 가계부 내역·할 일 행이 같은 모양으로 쓴다. [radius]·[margin] 은 앞에 있는 행(카드·
/// 타일)과 같게 맞춰 모서리가 어긋나지 않게 한다.
class SwipeBackground extends StatelessWidget {
  const SwipeBackground({
    super.key,
    required this.icon,
    required this.label,
    required this.color,
    required this.foreground,
    required this.alignment,
    this.radius = 0,
    this.margin = EdgeInsets.zero,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color foreground;

  /// 아이콘·이름을 둘 쪽 — 오른쪽으로 밀면 왼쪽 끝, 왼쪽으로 밀면 오른쪽 끝.
  final Alignment alignment;
  final double radius;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: foreground,
      fontWeight: FontWeight.w700,
    );
    // 미는 동안만 보이는 면이라 스크린리더에는 읽히지 않는다(같은 동작이 시트에 있다).
    return ExcludeSemantics(
      child: Container(
        margin: margin,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        alignment: alignment,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(radius),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: foreground),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: style,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
