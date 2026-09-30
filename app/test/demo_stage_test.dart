// 시연 레이아웃 — 칸마다 탭바·입력바를 가진 완전한 셸이 한 창에 펼쳐지고,
// 한 칸의 스낵바는 그 칸에만 뜬다.
import 'package:daily_app/core/constants/demo_flags.dart';
import 'package:daily_app/shared/widgets/demo_stage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// 앱 셸의 축소판 — 탭바 + 입력바(ScaffoldMessenger.of 로 알림) + 시트 버튼 + 본문.
Widget _shell(String title) => Scaffold(
  appBar: AppBar(title: Text(title)),
  body: Builder(
    builder: (context) => Column(
      children: [
        ElevatedButton(
          onPressed: () => ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text('$title 완료'))),
          child: Text('$title 보내기'),
        ),
        ElevatedButton(
          onPressed: () => showModalBottomSheet<void>(
            context: context,
            builder: (_) => SizedBox(height: 200, child: Text('$title 시트')),
          ),
          child: Text('$title 시트 열기'),
        ),
        ElevatedButton(
          // 앱의 확인 다이얼로그와 같은 호출 방식(useRootNavigator: false).
          onPressed: () => showDialog<void>(
            context: context,
            useRootNavigator: false,
            builder: (_) => AlertDialog(title: Text('$title 확인')),
          ),
          child: Text('$title 확인 열기'),
        ),
      ],
    ),
  ),
  bottomNavigationBar: NavigationBar(
    selectedIndex: 0,
    destinations: const [
      NavigationDestination(icon: Icon(Icons.home), label: '탭 A'),
      NavigationDestination(icon: Icon(Icons.flag), label: '탭 B'),
    ],
  ),
);

const _titles = ['홈', '목표', '캘린더', '가계부'];

Widget _stage() =>
    MaterialApp(home: DemoStage(panes: [for (final t in _titles) _shell(t)]));

Rect _paneRect(WidgetTester tester, String title) => tester.getRect(
  find.ancestor(of: find.text(title), matching: find.byType(Scaffold)).first,
);

void main() {
  Future<void> pumpAt(WidgetTester tester, Size size) async {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(_stage());
  }

  testWidgets('네 칸이 왼쪽부터 폰 폭으로 놓이고, 칸마다 탭바와 입력바가 있다', (tester) async {
    await pumpAt(tester, Size(demoWindowWidth, demoWindowHeight));
    for (final t in _titles) {
      expect(find.text(t), findsOneWidget);
      expect(find.text('$t 보내기'), findsOneWidget);
    }
    expect(find.byType(NavigationBar), findsNWidgets(4));
    final home = _paneRect(tester, '홈');
    final goals = _paneRect(tester, '목표');
    expect(home.left, 0);
    expect(home.width, demoPaneWidth);
    expect(goals.left, greaterThan(home.right));
  });

  testWidgets('한 칸의 입력바 스낵바는 그 칸에만 한 번 뜬다', (tester) async {
    await pumpAt(tester, Size(demoWindowWidth, demoWindowHeight));
    await tester.tap(find.text('캘린더 보내기'));
    await tester.pump();
    expect(find.text('캘린더 완료'), findsOneWidget);
    expect(find.text('홈 완료'), findsNothing);
    final snack = tester.getRect(find.text('캘린더 완료'));
    final cal = _paneRect(tester, '캘린더');
    expect(snack.left, greaterThanOrEqualTo(cal.left));
    expect(snack.right, lessThanOrEqualTo(cal.right));
  });

  testWidgets('한 칸에서 연 시트는 그 칸 안에만 뜬다(칸별 내비게이터)', (tester) async {
    await pumpAt(tester, Size(demoWindowWidth, demoWindowHeight));
    await tester.tap(find.text('목표 시트 열기'));
    await tester.pumpAndSettle();
    expect(find.text('목표 시트'), findsOneWidget);
    final sheet = tester.getRect(find.text('목표 시트'));
    final goals = _paneRect(tester, '목표');
    expect(sheet.left, greaterThanOrEqualTo(goals.left));
    expect(sheet.right, lessThanOrEqualTo(goals.right));
    // 다른 칸은 가려지지 않아 그대로 조작된다.
    await tester.tap(find.text('홈 보내기'));
    await tester.pump();
    expect(find.text('홈 완료'), findsOneWidget);
  });

  testWidgets('한 칸에서 연 다이얼로그도 그 칸 안에만 뜬다', (tester) async {
    await pumpAt(tester, Size(demoWindowWidth, demoWindowHeight));
    await tester.tap(find.text('캘린더 확인 열기'));
    await tester.pumpAndSettle();
    final dialog = tester.getRect(find.byType(AlertDialog));
    final cal = _paneRect(tester, '캘린더');
    expect(dialog.left, greaterThanOrEqualTo(cal.left));
    expect(dialog.right, lessThanOrEqualTo(cal.right));
    // 배경 가림막(barrier)도 그 칸에만 — 다른 칸의 버튼이 눌린다.
    await tester.tap(find.text('홈 보내기'));
    await tester.pump();
    expect(find.text('홈 완료'), findsOneWidget);
  });

  testWidgets('창이 좁으면 칸을 줄이고, 최소 폭 아래면 가로 스크롤한다', (tester) async {
    await pumpAt(tester, const Size(1500, 900));
    expect(find.byType(SingleChildScrollView), findsNothing);
    expect(_paneRect(tester, '홈').width, closeTo((1500 - 3) / 4, 0.5));
    await pumpAt(tester, const Size(1000, 900));
    expect(find.byType(SingleChildScrollView), findsOneWidget);
    expect(_paneRect(tester, '홈').width, demoPaneMinWidth);
  });

  test('paneWidthFor — 넉넉하면 폰 폭, 모자라면 균등, 최소 폭 하한', () {
    expect(DemoStage.paneWidthFor(2000, 4), demoPaneWidth);
    expect(DemoStage.paneWidthFor(1500, 4), closeTo((1500 - 3) / 4, 1e-9));
    expect(DemoStage.paneWidthFor(1000, 4), demoPaneMinWidth);
    expect(DemoStage.paneWidthFor(1000, 0), demoPaneWidth);
  });
}
