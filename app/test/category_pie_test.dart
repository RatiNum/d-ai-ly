// 카테고리 도넛 — 상위 5개 밖은 마지막 '기타' 한 칸으로 접는다.
import 'package:daily_app/core/theme/money_colors.dart';
import 'package:daily_app/features/expenses/widgets/category_pie.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _app(Widget child) => MaterialApp(
  locale: const Locale('ko'),
  localizationsDelegates: AppLocalizations.localizationsDelegates,
  supportedLocales: AppLocalizations.supportedLocales,
  home: Scaffold(body: SingleChildScrollView(child: child)),
);

Map<String, dynamic> _e(String? category, int amount) => {
  'category': category,
  'amount': amount,
};

void main() {
  // 미분류(카테고리 없음)가 둘째로 크고, 이름 있는 카테고리가 6개다.
  final expenses = [
    _e('식비', 80000),
    _e(null, 60000),
    _e('카페', 50000),
    _e('교통', 40000),
    _e('쇼핑', 30000),
    _e('구독', 20000),
    _e('병원', 10000),
  ];

  testWidgets('미분류가 상위여도 범례의 기타는 마지막 한 줄이다', (tester) async {
    tester.view.physicalSize = const Size(400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_app(CategoryPie(expenses: expenses)));

    expect(find.text('기타'), findsOneWidget);
    // 미분류 6만 + 이름 있는 상위 5개 밖(병원 1만) = 7만.
    expect(find.text('70,000원 · 24%'), findsOneWidget);
    expect(find.text('병원'), findsNothing);
    final rows = [
      for (final t in ['식비', '카페', '교통', '쇼핑', '구독', '기타'])
        tester.getTopLeft(find.text(t)).dy,
    ];
    expect(rows, orderedEquals([...rows]..sort()), reason: '기타가 맨 아래');
  });

  test('목록 칩 색 매핑은 범례와 같은 순서다(기타 제외)', () {
    final palette = MoneyColors.light.categories;
    final map = CategoryPie.colorMap(
      expenses,
      palette: palette,
      otherLabel: '기타',
    );
    expect(map, {
      '식비': palette[0],
      '카페': palette[1],
      '교통': palette[2],
      '쇼핑': palette[3],
      '구독': palette[4],
    });
  });
}
