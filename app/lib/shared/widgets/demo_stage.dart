import 'package:flutter/material.dart';

import '../../core/constants/demo_flags.dart';

/// 시연 레이아웃 — 앱 셸을 한 창에 가로로 여러 개 펼친다.
///
/// 칸 하나가 탭바·입력바를 가진 완전한 앱이다. 어느 칸에서든 같은 기능을 쓸 수
/// 있다는 것을 보이면서, 한 칸의 입력이 다른 칸에 즉시 나타난다(같은 provider).
///
/// 칸마다 두 가지를 분리한다.
///   · [ScaffoldMessenger] — 분리하지 않으면 루트 메신저에 등록된 Scaffold 가 여러
///     개가 되어 한 칸의 스낵바가 모든 칸에 한 번씩 뜬다. 분리하면 입력한 칸에만
///     결과 스낵바(시각 정정 액션 포함)가 뜬다.
///   · [Navigator] — 시트·다이얼로그·설정 화면은 가장 가까운 내비게이터의 오버레이에
///     뜬다. 칸에 내비게이터가 없으면 전부 루트(창 전체)에 떠서 네 칸을 덮는다.
///     칸마다 두면 그 칸 폭 안에 뜨고, 다른 칸은 그대로 조작할 수 있다.
///     Hero 컨트롤러는 내비게이터당 하나여야 해서 칸에서는 끈다.
class DemoStage extends StatelessWidget {
  const DemoStage({super.key, required this.panes});

  /// 왼쪽부터 순서대로 놓을 셸들(보통 홈·목표·캘린더·가계부로 시작하는 셸 4개).
  final List<Widget> panes;

  /// 창 폭으로 칸 폭을 정한다. 넉넉하면 [demoPaneWidth], 모자라면 균등 분할하되
  /// [demoPaneMinWidth] 아래로는 줄이지 않는다(그 아래는 가로 스크롤).
  static double paneWidthFor(double available, int count) {
    if (count <= 0) return demoPaneWidth;
    final dividers = count - 1;
    final even = (available - dividers) / count;
    if (even >= demoPaneWidth) return demoPaneWidth;
    return even < demoPaneMinWidth ? demoPaneMinWidth : even;
  }

  Widget _pane(Widget pane) => ScaffoldMessenger(
    child: HeroControllerScope.none(
      child: Navigator(
        onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => pane),
      ),
    ),
  );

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
                  VerticalDivider(
                    width: 1,
                    thickness: 1,
                    color: scheme.outlineVariant,
                  ),
                SizedBox(width: w, child: _pane(panes[i])),
              ],
            ],
          );
          final total = w * panes.length + (panes.length - 1);
          if (total > constraints.maxWidth) {
            return SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: row,
            );
          }
          return Align(alignment: Alignment.topLeft, child: row);
        },
      ),
    );
  }
}
