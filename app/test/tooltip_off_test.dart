// 이름 말풍선 끄기(11-26) — 마우스를 올리거나 길게 눌러도 말풍선이 뜨지 않는다.
// 스크린리더가 읽는 버튼 이름은 그대로 남는다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(ThemeData theme) => MaterialApp(
  theme: theme,
  home: Scaffold(
    appBar: AppBar(
      actions: [
        IconButton(
          tooltip: '검색',
          icon: const Icon(Icons.search),
          onPressed: () {},
        ),
      ],
    ),
    bottomNavigationBar: NavigationBar(
      destinations: const [
        NavigationDestination(icon: Icon(Icons.home), label: '홈'),
        NavigationDestination(icon: Icon(Icons.wallet), label: '가계부'),
      ],
    ),
  ),
);

/// 말풍선은 오버레이에 따로 그려지는 글자다 — 버튼 안의 글자(탭 이름)와 구별해 센다.
int _texts(WidgetTester tester, String s) =>
    find.text(s, skipOffstage: false).evaluate().length;

void main() {
  for (final (name, theme) in [
    ('라이트', AppTheme.light()),
    ('다크', AppTheme.dark()),
  ]) {
    testWidgets('$name — 마우스를 올려도 이름 말풍선이 뜨지 않는다', (tester) async {
      await tester.pumpWidget(_app(theme));
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: Offset.zero);
      addTearDown(mouse.removePointer);

      await mouse.moveTo(tester.getCenter(find.byIcon(Icons.search)));
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('검색'), findsNothing);

      final before = _texts(tester, '가계부');
      await mouse.moveTo(tester.getCenter(find.byIcon(Icons.wallet)));
      await tester.pump(const Duration(seconds: 3));
      expect(_texts(tester, '가계부'), before, reason: '탭 이름 말풍선이 더해지지 않는다');
    });
  }

  testWidgets('길게 눌러도 뜨지 않고, 스크린리더 이름은 남는다', (tester) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(_app(AppTheme.light()));
    await tester.longPress(find.byIcon(Icons.search));
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('검색'), findsNothing);
    expect(
      tester.getSemantics(find.byTooltip('검색')),
      containsSemantics(tooltip: '검색'),
    );
    semantics.dispose();
  });
}
