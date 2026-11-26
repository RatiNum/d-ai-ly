import 'package:flutter/material.dart';

/// D-AI-LY 마크 — 앱 아이콘(둥근 사각형 안의 번개)과 글자 로고.
///
/// 번개는 앱 아이콘(assets/icon/icon.png)의 꼭짓점을 그대로 옮겨 그린다. 색은 테마의
/// primary 를 따르므로 레벨 보상으로 테마 색을 바꾸면 마크도 같이 바뀐다.
class BrandMark extends StatelessWidget {
  const BrandMark({super.key, this.size = 26, this.showWordmark = true});

  /// 번개 사각형 한 변(논리 픽셀).
  final double size;
  final bool showWordmark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final badge = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: scheme.primary,
        borderRadius: BorderRadius.circular(size * 0.28),
      ),
      child: CustomPaint(painter: _BoltPainter(scheme.onPrimary)),
    );
    if (!showWordmark) return badge;
    return Semantics(
      label: 'D-AI-LY',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          badge,
          SizedBox(width: size * 0.28),
          Text(
            'D-AI-LY',
            style: TextStyle(
              fontSize: size * 0.78,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: scheme.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _BoltPainter extends CustomPainter {
  _BoltPainter(this.color);
  final Color color;

  // 앱 아이콘 1024px 기준 꼭짓점.
  static const _pts = [
    Offset(571, 176),
    Offset(547, 452),
    Offset(679, 452),
    Offset(444, 863),
    Offset(476, 564),
    Offset(354, 564),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 1024;
    final path = Path()..moveTo(_pts.first.dx * s, _pts.first.dy * s);
    for (final p in _pts.skip(1)) {
      path.lineTo(p.dx * s, p.dy * s);
    }
    path.close();
    canvas.drawPath(path, Paint()..color = color);
  }

  @override
  bool shouldRepaint(_BoltPainter old) => old.color != color;
}
