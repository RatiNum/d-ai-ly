// 타일 이름 — 어절 단위로 줄을 바꾸고, 한 어절이 칸보다 길면 글자를 줄여 한 줄에 넣는다
// (좁은 폭·큰 글자에서 '생활용 / 품'처럼 어절 가운데가 갈리지 않게).
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/shared/widgets/tile_label.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _pump(
  WidgetTester tester,
  String label, {
  required double width,
  double textScale = 1,
}) => tester.pumpWidget(
  MaterialApp(
    // Scaffold 가 있어야 글자가 본문 크기(14)다 — 없으면 경고용 큰 글자로 그린다.
    home: MediaQuery(
      data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
      child: Scaffold(
        body: Center(
          child: SizedBox(width: width, child: TileLabel(label)),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('한 줄에 들어가면 그대로 둔다', (tester) async {
    await _pump(tester, '직접 입력', width: 200);
    expect(find.byType(FittedBox), findsNothing);
    expect(tester.widget<Text>(find.byType(Text)).data, '직접 입력');
  });

  testWidgets('두 줄이 필요하면 어절 사이에서만 줄을 바꾼다', (tester) async {
    await _pump(tester, '직접 입력', width: 60);
    expect(find.byType(FittedBox), findsNothing);
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, keepAll('직접 입력'));
    expect(text.maxLines, 2);
  });

  testWidgets('한 어절이 칸보다 길면 낱자로 쪼개지 않고 줄여서 한 줄에 넣는다', (tester) async {
    await _pump(tester, '생활용품', width: 40, textScale: 2);
    expect(find.byType(FittedBox), findsOneWidget);
    final text = tester.widget<Text>(find.byType(Text));
    expect(text.data, '생활용품');
    expect(text.maxLines, 1);
    expect(tester.getSize(find.byType(FittedBox)).width, lessThanOrEqualTo(40));
    expect(tester.takeException(), isNull);
  });
}
