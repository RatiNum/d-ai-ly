import 'package:flutter/material.dart';

import '../../core/theme/accent_colors.dart';

/// D-AI-LY 마크 — '줄 D': 적어 둔 줄 네 개가 모여 D 모양이 된다(짧은·긴·긴·짧은 줄).
/// 문장 하나가 정리돼 기록이 된다는 앱의 동작과 이름의 D 를 함께 담는다(2026-11-26 확정).
///
/// 색은 테마의 포인트 색(AccentColors)을 따른다 — 기본 테마에서는 브랜드 에메랄드(#0B7A5F)이고,
/// 레벨 보상으로 테마 색을 바꾸면 마크도 그 색의 primary 로 바뀐다. 앱 아이콘(assets/icon/icon.png)도 같은 좌표로 그렸다.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.size = 26,
    this.showWordmark = true,
    this.centerWordmark = false,
  });

  /// 마크 한 변(논리 픽셀).
  final double size;
  final bool showWordmark;

  /// 글자 'D-AI-LY'가 이 위젯의 가운데에 오게 한다 — 마크와 같은 폭의 빈자리를 오른쪽에
  /// 둔다. 머리줄 가운데에 놓으면 눈에 먼저 들어오는 글자가 화면 한가운데에 선다(11-27,
  /// 마크까지 묶어 가운데에 두면 글자가 15px 남짓 오른쪽으로 치우쳐 보였다).
  final bool centerWordmark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final mark = SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: LineDPainter(AccentColors.of(context).accent),
      ),
    );
    if (!showWordmark) return mark;
    return Semantics(
      label: 'D-AI-LY',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          mark,
          SizedBox(width: size * 0.3),
          Text(
            'D-AI-LY',
            style: TextStyle(
              fontSize: size * 0.8,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.3,
              color: scheme.onSurface,
            ),
          ),
          if (centerWordmark) SizedBox(width: size * 1.3),
        ],
      ),
    );
  }
}

/// 줄 D — 100 단위 좌표의 둥근 막대 네 개(x, y, 너비, 높이). 작게 그릴 때 줄이 뭉개지지
/// 않도록 굵기를 조금 키운다(머리줄 24pt 기준 막대 높이 약 3pt).
class LineDPainter extends CustomPainter {
  LineDPainter(this.color);
  final Color color;

  static const _bars = [
    (18.0, 16.0, 40.0, 13.0),
    (18.0, 34.0, 64.0, 13.0),
    (18.0, 53.0, 64.0, 13.0),
    (18.0, 71.0, 40.0, 13.0),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 100;
    final paint = Paint()..color = color;
    for (final (x, y, w, h) in _bars) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(x * s, y * s, w * s, h * s),
          Radius.circular(h * s / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(LineDPainter old) => old.color != color;
}
