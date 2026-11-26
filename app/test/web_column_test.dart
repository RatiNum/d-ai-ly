// 넓은 브라우저에서 앱을 휴대폰 폭 기둥으로 세운다(11-26) — 웹만, 넓은 창만.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/shared/widgets/web_column.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _probe = Key('probe');

Future<(Size, Size)> _pump(
  WidgetTester tester, {
  required Size window,
  bool enabled = true,
}) async {
  tester.view.physicalSize = window;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  late Size mqSize;
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      builder: (context, child) => WebColumn(enabled: enabled, child: child!),
      home: Builder(
        builder: (context) {
          mqSize = MediaQuery.sizeOf(context);
          return const Scaffold(body: SizedBox.expand(key: _probe));
        },
      ),
    ),
  );
  return (tester.getSize(find.byKey(_probe)), mqSize);
}

void main() {
  testWidgets('PC 폭(1280)에서는 520 기둥 안에, 화면도 폭을 520 으로 읽는다', (tester) async {
    final (box, mq) = await _pump(tester, window: const Size(1280, 800));
    expect(box.width, WebColumn.maxWidth);
    expect(mq.width, WebColumn.maxWidth);
    expect(mq.height, 800);
    // 기둥은 가운데에 선다.
    final rect = tester.getRect(find.byKey(_probe));
    expect(rect.left, (1280 - WebColumn.maxWidth) / 2);
  });

  testWidgets('휴대폰 폭에서는 그대로 꽉 찬다', (tester) async {
    final (box, mq) = await _pump(tester, window: const Size(390, 844));
    expect(box.width, 390);
    expect(mq.width, 390);
  });

  testWidgets('웹이 아니면 넓은 창이어도 그대로다', (tester) async {
    final (box, _) = await _pump(
      tester,
      window: const Size(1280, 800),
      enabled: false,
    );
    expect(box.width, 1280);
  });

  testWidgets('시트도 기둥 안에 뜬다', (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        builder: (context, child) => WebColumn(enabled: true, child: child!),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                builder: (_) => const SizedBox(height: 200, key: _probe),
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('열기'));
    await tester.pumpAndSettle();
    final rect = tester.getRect(find.byKey(_probe));
    expect(rect.left, greaterThanOrEqualTo((1280 - WebColumn.maxWidth) / 2));
    expect(rect.right, lessThanOrEqualTo((1280 + WebColumn.maxWidth) / 2));
  });
}
