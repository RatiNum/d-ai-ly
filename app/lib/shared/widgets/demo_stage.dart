import 'package:flutter/material.dart';

import '../../core/constants/demo_flags.dart';

/// 시연 레이아웃 — 탭 화면들을 한 창에 가로로 펼친다.
///
/// 각 칸은 자기 [ScaffoldMessenger] 아래에 둔다. 그렇지 않으면 루트 메신저에 등록된
/// Scaffold 가 다섯 개가 되어 입력바의 스낵바가 칸마다 한 번씩, 다섯 번 뜬다. 입력바는
/// 칸 밖(바깥 Scaffold 의 오버레이)에 있어 루트 메신저를 쓰고, 그 스낵바는 바깥
/// Scaffold 하나에만 나타난다. 칸 안 화면이 띄우는 스낵바는 그 칸에만 뜬다.
///
/// 시트·다이얼로그는 루트 내비게이터를 쓰므로 창 전체에 뜬다 — 목표 분해 확정
/// 시트와 시각 정정 스낵바가 어느 칸에 뜨는지 걱정할 필요가 없다.
class DemoStage extends StatelessWidget {
  const DemoStage({super.key, required this.panes, required this.inputBar});

  /// 왼쪽부터 순서대로 놓을 화면들(보통 홈·목표·캘린더·가계부).
  final List<Widget> panes;

  /// 첫 칸 아래에 얹을 입력바.
  final Widget inputBar;

  /// 창 폭으로 칸 폭을 정한다. 넉넉하면 [demoPaneWidth], 모자라면 균등 분할하되
  /// [demoPaneMinWidth] 아래로는 줄이지 않는다(그 아래는 가로 스크롤).
  static double paneWidthFor(double available, int count) {
    if (count <= 0) return demoPaneWidth;
    final dividers = count - 1;
    final even = (available - dividers) / count;
    if (even >= demoPaneWidth) return demoPaneWidth;
    return even < demoPaneMinWidth ? demoPaneMinWidth : even;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final w = paneWidthFor(constraints.maxWidth, panes.length);
          final row = Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < panes.length; i++) ...[
                if (i > 0)
                  VerticalDivider(width: 1, thickness: 1, color: scheme.outlineVariant),
                SizedBox(
                  width: w,
                  // 칸마다 메신저를 분리 — 위 주석 참조.
                  child: ScaffoldMessenger(child: panes[i]),
                ),
              ],
            ],
          );
          final total = w * panes.length + (panes.length - 1);
          return Stack(
            children: [
              Positioned.fill(
                child: total > constraints.maxWidth
                    ? SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: row,
                      )
                    : Align(alignment: Alignment.topLeft, child: row),
              ),
              Positioned(bottom: 8, left: 0, width: w, child: inputBar),
            ],
          );
        },
      ),
    );
  }
}
