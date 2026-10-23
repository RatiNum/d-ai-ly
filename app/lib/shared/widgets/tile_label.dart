import 'package:flutter/material.dart';

import '../keep_all.dart';

/// 타일 아래 이름 — 어절 단위로 줄을 바꾸고(최대 [maxLines]줄), 한 어절이 칸보다 길면 글자를
/// 줄여 한 줄에 넣는다. 좁은 폭·큰 글자에서 '생활용 / 품'처럼 어절 가운데가 갈리지 않게.
class TileLabel extends StatelessWidget {
  const TileLabel(this.label, {super.key, this.style, this.maxLines = 2});

  final String label;
  final TextStyle? style;
  final int maxLines;

  /// 한 줄로 그렸을 때의 폭(글자 크기 설정 포함).
  double _width(BuildContext context, String text) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: DefaultTextStyle.of(context).style.merge(style),
      ),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
      maxLines: 1,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final max = constraints.maxWidth;
        // 한 줄에 들어가면 그대로.
        if (!constraints.hasBoundedWidth || _width(context, label) <= max) {
          return Text(
            label,
            textAlign: TextAlign.center,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
        }
        // 어절마다는 들어가면 어절 사이에서만 줄을 바꾼다.
        final words = label.split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
        if (words.every((w) => _width(context, w) <= max)) {
          return Text(
            keepAll(label),
            textAlign: TextAlign.center,
            maxLines: maxLines,
            overflow: TextOverflow.ellipsis,
            style: style,
          );
        }
        return FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            label,
            textAlign: TextAlign.center,
            maxLines: 1,
            style: style,
          ),
        );
      },
    );
  }
}
