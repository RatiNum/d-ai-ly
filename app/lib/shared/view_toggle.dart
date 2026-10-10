import 'package:flutter/material.dart';

/// 탭 위쪽 뷰 전환(캘린더 월·주·3일·목록, 가계부 내역·달력·카테고리·주간).
///
/// 세그먼트 하나가 [minLabeledSegmentWidth] 보다 좁아지면 글자를 빼고 아이콘만 보인다
/// (글자는 툴팁·스크린리더로). 아이콘 18px + 간격 8px 이 들어갈 자리가 없어 넘치던 것을 막는다.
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

  static const double minLabeledSegmentWidth = 72;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final iconOnly =
            constraints.maxWidth / options.length < minLabeledSegmentWidth;
        return SizedBox(
          width: double.infinity,
          child: SegmentedButton<T>(
            showSelectedIcon: false,
            // 누르는 자리는 48dp 를 지킨다(Material·접근성 기준). 예전에는 compact +
            // shrinkWrap 으로 32dp 안팎까지 줄어 있었다. 보이는 높이는 기본 40dp.
            style: const ButtonStyle(
              tapTargetSize: MaterialTapTargetSize.padded,
            ),
            segments: [
              for (final (v, icon, label) in options)
                ButtonSegment<T>(
                  value: v,
                  icon: Icon(
                    icon,
                    size: 18,
                    semanticLabel: iconOnly ? label : null,
                  ),
                  label: iconOnly
                      ? null
                      : Text(label, maxLines: 1, overflow: TextOverflow.fade),
                  tooltip: iconOnly ? label : null,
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
