import 'package:flutter/material.dart';

/// 탭 위쪽 뷰 전환(캘린더 월·주·3일·목록, 가계부 내역·달력·카테고리·주간).
///
/// 글자를 잘라 보이지 않는다. 세그먼트 폭에 가장 긴 라벨을 재어 보고
/// ① 아이콘+글자가 들어가면 둘 다, ② 글자만 들어가면 글자만, ③ 그것도 안 되면
/// 아이콘만(글자는 툴팁·스크린리더로) 보인다. 예전에는 아이콘+글자를 늘 넣어
/// 390dp 폰에서도 '카테고리'가 '카테'로 잘렸다. 한 토글 안에서는 모든 세그먼트가 같은
/// 꼴이다(글자와 아이콘을 섞지 않는다).
class ViewToggle<T> extends StatelessWidget {
  const ViewToggle({
    super.key,
    required this.value,
    required this.options,
    required this.onChanged,
  });

  final T value;
  final List<(T, IconData, String)> options;
  final ValueChanged<T> onChanged;

  /// 이보다 좁은 세그먼트는 재 보지 않고 아이콘만(사용자 결정: 좁으면 아이콘).
  static const double minLabeledSegmentWidth = 72;

  // SegmentedButton(M3) 세그먼트 안쪽: 아이콘이 있으면 앞 12·뒤 16 여백 + 아이콘 18 +
  // 간격 8, 글자만이면 양쪽 12. 테두리 1px 씩.
  static const double _iconLabelExtra = 12 + 16 + 18 + 8 + 2;
  static const double _labelExtra = 12 + 12 + 2;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge;
    final scaler = MediaQuery.textScalerOf(context);
    final direction = Directionality.of(context);
    double labelWidth(String s) {
      final p = TextPainter(
        text: TextSpan(text: s, style: style),
        textDirection: direction,
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final w = p.width;
      p.dispose();
      return w;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final segment = constraints.maxWidth / options.length;
        final widest = options
            .map((o) => labelWidth(o.$3))
            .fold<double>(0, (a, b) => a > b ? a : b);
        final narrow = segment < minLabeledSegmentWidth;
        final both = !narrow && widest + _iconLabelExtra <= segment;
        final labelOnly = !narrow && !both && widest + _labelExtra <= segment;
        // 둘 다 아니면 아이콘만 — 어느 경우에도 세그먼트가 비지 않는다.
        final showIcon = both || !labelOnly;
        final showLabel = both || labelOnly;
        return SizedBox(
          width: double.infinity,
          child: SegmentedButton<T>(
            showSelectedIcon: false,
            // 누르는 자리는 어느 플랫폼에서나 48dp(Material·접근성 기준). 데스크톱 기본
            // 밀도(compact)면 32dp 로 줄어 standard 로 고정한다. 보이는 높이는 40dp.
            style: const ButtonStyle(
              visualDensity: VisualDensity.standard,
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            segments: [
              for (final (v, icon, label) in options)
                ButtonSegment<T>(
                  value: v,
                  icon: showIcon
                      ? Icon(
                          icon,
                          size: 18,
                          semanticLabel: showLabel ? null : label,
                        )
                      : null,
                  label: showLabel ? Text(label, maxLines: 1) : null,
                  tooltip: showLabel ? null : label,
                ),
            ],
            selected: {value},
            onSelectionChanged: (s) => onChanged(s.first),
          ),
        );
      },
    );
  }
}
