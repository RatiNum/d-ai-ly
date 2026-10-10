// 뷰 전환 버튼 — 좁은 폭에서 넘치지 않고(범위 D 에서 1.2px 넘침 발견), 글자가 들어갈
// 자리가 없으면 아이콘만 남긴다. 320dp 폰(좌우 여백 16 → 288)에서는 글자가 보여야 한다.
import 'package:daily_app/shared/view_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _labels = ['내역', '달력', '카테고리', '주간'];

Widget _toggle(double width, {int value = 0, ValueChanged<int>? onChanged}) =>
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: width,
            child: ViewToggle<int>(
              value: value,
              options: [
                for (var i = 0; i < 4; i++)
                  (i, Icons.calendar_today, _labels[i]),
              ],
              onChanged: onChanged ?? (_) {},
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('120~400px 어디서도 넘치지 않는다', (tester) async {
    for (var w = 120.0; w <= 400; w += 8) {
      await tester.pumpWidget(_toggle(w));
      expect(tester.takeException(), isNull, reason: '폭 $w');
    }
  });

  testWidgets('320dp 폰 폭(288)에서는 글자가 보인다', (tester) async {
    await tester.pumpWidget(_toggle(288));
    for (final l in _labels) {
      expect(find.text(l), findsOneWidget);
    }
  });

  testWidgets('좁으면 아이콘만, 글자는 툴팁으로 남고 누르면 바뀐다', (tester) async {
    int? picked;
    await tester.pumpWidget(_toggle(200, onChanged: (v) => picked = v));
    for (final l in _labels) {
      expect(find.text(l), findsNothing);
      expect(find.byTooltip(l), findsOneWidget);
    }
    await tester.tap(find.byTooltip('카테고리'));
    expect(picked, 2);
  });

  testWidgets('누르는 자리는 48dp 이상(접근성 기준)', (tester) async {
    final handle = tester.ensureSemantics();
    for (final w in [200.0, 328.0, 398.0]) {
      await tester.pumpWidget(_toggle(w));
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    }
    handle.dispose();
  });
}
