// 시연 레이아웃 — 네 칸이 한 창에 펼쳐지고, 탭바가 없고, 입력바의 스낵바는 한 번만 뜬다.
import 'package:daily_app/core/constants/demo_flags.dart';
import 'package:daily_app/shared/widgets/demo_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _pane(String title) => Scaffold(
  appBar: AppBar(title: Text(title)),
  body: Builder(
    builder: (context) => TextButton(
      onPressed: () => ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text('$title 안 스낵바'))),
      child: Text('$title 버튼'),
    ),
  ),
);

/// 입력바 자리에 놓는 가짜 — 실제 BottomInputBar 처럼 ScaffoldMessenger.of 로 알린다.
Widget _fakeInputBar() => Builder(
  builder: (context) => ElevatedButton(
    onPressed: () => ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('완료했어요'))),
    child: const Text('보내기'),
  ),
);

Widget _stage(Size size) => MaterialApp(
  home: MediaQuery(
    data: MediaQueryData(size: size),
    child: DemoStage(
      panes: [_pane('홈'), _pane('목표'), _pane('캘린더'), _pane('가계부')],
      inputBar: _fakeInputBar(),
    ),
  ),
);

void main() {
  Future<void> pumpAt(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_stage(size));
  }

  testWidgets('네 칸이 모두 보이고 하단 탭바는 없다', (tester) async {
    await pumpAt(tester, Size(demoWindowWidth, demoWindowHeight));
    for (final t in ['홈', '목표', '캘린더', '가계부']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.byType(NavigationBar), findsNothing);
    expect(find.text('보내기'), findsOneWidget);
    // 칸은 왼쪽부터 순서대로, 각각 폰 폭.
    final home = tester.getRect(find.ancestor(of: find.text('홈'), matching: find.byType(Scaffold)).first);
    final goals = tester.getRect(find.ancestor(of: find.text('목표'), matching: find.byType(Scaffold)).first);
    expect(home.left, 0);
    expect(home.width, demoPaneWidth);
    expect(goals.left, greaterThan(home.right));
  });

  testWidgets('입력바의 스낵바는 한 번만 뜬다(칸마다 메신저 분리)', (tester) async {
    await pumpAt(tester, Size(demoWindowWidth, demoWindowHeight));
    await tester.tap(find.text('보내기'));
    await tester.pump();
    expect(find.text('완료했어요'), findsOneWidget);
  });

  testWidgets('칸 안 화면의 스낵바는 그 칸에만 뜬다', (tester) async {
    await pumpAt(tester, Size(demoWindowWidth, demoWindowHeight));
    await tester.tap(find.text('캘린더 버튼'));
    await tester.pump();
    expect(find.text('캘린더 안 스낵바'), findsOneWidget);
    final snack = tester.getRect(find.text('캘린더 안 스낵바'));
    final cal = tester.getRect(find.ancestor(of: find.text('캘린더'), matching: find.byType(Scaffold)).first);
    expect(snack.left, greaterThanOrEqualTo(cal.left));
    expect(snack.right, lessThanOrEqualTo(cal.right));
  });

  testWidgets('창이 좁으면 칸을 줄이고, 최소 폭 아래면 가로 스크롤한다', (tester) async {
    await pumpAt(tester, const Size(1500, 900));
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(
      tester.getRect(find.ancestor(of: find.text('홈'), matching: find.byType(Scaffold)).first).width,
      closeTo((1500 - 3) / 4, 0.5),
    );
    await pumpAt(tester, const Size(1000, 900));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(
      tester.getRect(find.ancestor(of: find.text('홈'), matching: find.byType(Scaffold)).first).width,
      demoPaneMinWidth,
    );
  });

  test('paneWidthFor — 넉넉하면 폰 폭, 모자라면 균등, 최소 폭 하한', () {
    expect(DemoStage.paneWidthFor(2000, 4), demoPaneWidth);
    expect(DemoStage.paneWidthFor(1500, 4), closeTo((1500 - 3) / 4, 1e-9));
    expect(DemoStage.paneWidthFor(1000, 4), demoPaneMinWidth);
    expect(DemoStage.paneWidthFor(1000, 0), demoPaneWidth);
  });
}
