// 뷰 전환 버튼 — 좁은 폭에서 넘치지 않고(범위 D 에서 1.2px 넘침 발견), 글자를 자르지
// 않는다(390dp 에서도 '카테고리'가 '카테'로 잘렸다). 아이콘+글자 → 글자만 → 아이콘만.
import 'package:daily_app/shared/view_toggle.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _labels = ['내역', '달력', '카테고리', '주간'];

Widget _toggle(
  double width, {
  int value = 0,
  ValueChanged<int>? onChanged,
  List<String> labels = _labels,
}) => MaterialApp(
  home: Scaffold(
    body: Center(
      child: SizedBox(
        width: width,
        child: ViewToggle<int>(
          value: value,
          options: [
            for (var i = 0; i < 4; i++) (i, Icons.calendar_today, labels[i]),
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

  testWidgets('어느 폭에서도 글자를 자르지 않고, 세그먼트가 비지 않는다', (tester) async {
    for (var w = 120.0; w <= 480; w += 8) {
      await tester.pumpWidget(_toggle(w));
      for (final l in _labels) {
        final text = find.text(l);
        if (text.evaluate().isEmpty) {
          expect(find.byTooltip(l), findsOneWidget, reason: '폭 $w: $l');
        } else {
          expect(
            tester.renderObject<RenderParagraph>(text).didExceedMaxLines,
            isFalse,
            reason: '폭 $w: $l 잘림',
          );
        }
      }
    }
  });

  testWidgets('글자만 들어가는 폭에서는 아이콘을 빼고 글자만(섞지 않는다)', (tester) async {
    // 테스트 글꼴은 14px 글자 하나가 14px — '카테고리' 56 + 안쪽 여백 26 = 82, 아이콘까지는 112.
    await tester.pumpWidget(_toggle(360)); // 세그먼트 90
    for (final l in _labels) {
      expect(find.text(l), findsOneWidget);
    }
    expect(find.byIcon(Icons.calendar_today), findsNothing);

    await tester.pumpWidget(_toggle(480)); // 세그먼트 120 — 아이콘과 글자 둘 다
    expect(find.byIcon(Icons.calendar_today), findsNWidgets(4));
    expect(find.text('카테고리'), findsOneWidget);
  });

  testWidgets('짧은 라벨은 320dp 폰 폭(288)에서도 글자가 보인다', (tester) async {
    const short = ['월', '주', '3일', '목록'];
    await tester.pumpWidget(_toggle(288, labels: short));
    for (final l in short) {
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
