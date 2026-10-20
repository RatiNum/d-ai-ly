// 분류 편집 — 보이는 분류를 더하고·빼고·끌어 옮기면 바로 저장되고 간편 입력 1단계에 보인다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/features/expenses/presentation/quick_category_editor.dart';
import 'package:daily_app/features/expenses/widgets/quick_money_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _NoHistory extends ExpensesRepository {
  @override
  Future<List<int>> frequentAmounts({
    required bool income,
    required List<String> categories,
    required String since,
    int limit = 3,
  }) async => const [];

  @override
  Future<List<Map<String, Object?>>> quickHistory({
    required bool income,
    required String since,
  }) async => const [];
}

Future<void> _pump(
  WidgetTester tester,
  Future<void> Function(BuildContext) open, {
  Size size = const Size(400, 2400),
  double textScale = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [expensesRepositoryProvider.overrideWithValue(_NoHistory())],
      child: MaterialApp(
        theme: AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: TextButton(
                onPressed: () => open(context),
                child: const Text('열기'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

Future<void> _openEditor(WidgetTester tester) =>
    _pump(tester, (c) => QuickCategoryEditor.open(c));

/// 보이는 분류 목록의 이름(위에서부터).
List<String> _visibleNames(WidgetTester tester) {
  final tiles = tester.widgetList<ListTile>(
    find.descendant(
      of: find.byType(SliverReorderableList),
      matching: find.byType(ListTile),
    ),
  );
  return [for (final t in tiles) (t.title as Text).data!];
}

Finder _chip(String label) => find.widgetWithText(FilterChip, label);

Future<List<String>?> _saved(String kind) async =>
    (await SharedPreferences.getInstance()).getStringList(
      'quick_${kind}_categories',
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('보이는 분류와 묶음별 전체 분류를 보여 준다', (tester) async {
    await _openEditor(tester);
    expect(find.text('분류 편집'), findsOneWidget);
    expect(_visibleNames(tester), [
      '식비',
      '카페',
      '간식',
      '배달',
      '편의점',
      '장보기',
      '교통',
      '쇼핑',
      '생활용품',
      '문화',
      '의료',
      '기타',
    ]);
    for (final g in ['식생활', '교통·차량', '쇼핑', '주거·통신', '건강', '여가', '교육', '관계']) {
      expect(find.text(g), findsWidgets, reason: g);
    }
    final pets = tester.widget<FilterChip>(_chip('반려동물'));
    expect(pets.selected, isFalse);
    expect(tester.widget<FilterChip>(_chip('카페')).selected, isTrue);
  });

  testWidgets('칩을 누르면 끝에 더하고, 다시 누르면 뺀다 — 바로 저장한다', (tester) async {
    await _openEditor(tester);
    await tester.scrollUntilVisible(_chip('반려동물'), 200);
    await tester.tap(_chip('반려동물'));
    await tester.pumpAndSettle();
    expect(_visibleNames(tester).last, '반려동물');
    expect((await _saved('expense'))!.last, 'pets');

    await tester.tap(_chip('반려동물'));
    await tester.pumpAndSettle();
    expect(_visibleNames(tester), isNot(contains('반려동물')));
  });

  testWidgets('빼기 버튼으로 빼고, 기본으로 되돌리기로 처음 목록이 된다', (tester) async {
    await _openEditor(tester);
    await tester.tap(find.byTooltip('카페 빼기'));
    await tester.pumpAndSettle();
    expect(_visibleNames(tester), isNot(contains('카페')));
    expect(await _saved('expense'), isNot(contains('cafe')));

    await tester.tap(find.text('기본으로 되돌리기'));
    await tester.pumpAndSettle();
    expect(_visibleNames(tester), contains('카페'));
    expect(await _saved('expense'), isNull);
  });

  testWidgets('손잡이를 끌어 순서를 바꾼다(마우스)', (tester) async {
    await _openEditor(tester);
    final handle = find.byIcon(Icons.drag_handle_rounded).first; // 식비
    final rowHeight = tester
        .getSize(
          find
              .descendant(
                of: find.byType(SliverReorderableList),
                matching: find.byType(ListTile),
              )
              .first,
        )
        .height;
    final gesture = await tester.startGesture(
      tester.getCenter(handle),
      kind: PointerDeviceKind.mouse,
    );
    await tester.pump();
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, rowHeight * 2.2 / 10));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await gesture.up();
    await tester.pumpAndSettle();
    expect(_visibleNames(tester).take(3), ['카페', '간식', '식비']);
    expect((await _saved('expense'))!.take(3), ['cafe', 'snack', 'meal']);
  });

  testWidgets('스크린리더의 위·아래로 옮기기 동작', (tester) async {
    final handle = tester.ensureSemantics();
    await _openEditor(tester);
    final row = find.ancestor(
      of: find.text('카페'),
      matching: find.byType(ListTile),
    );
    final down = CustomSemanticsAction.getIdentifier(
      const CustomSemanticsAction(label: '아래로 옮기기'),
    );
    var target = tester.getSemantics(row);
    while (!(target.getSemanticsData().customSemanticsActionIds?.contains(
          down,
        ) ??
        false)) {
      target = target.parent!;
    }
    target.owner!.performAction(target.id, SemanticsAction.customAction, down);
    await tester.pumpAndSettle();
    expect(_visibleNames(tester).take(3), ['식비', '간식', '카페']);
    handle.dispose();
  });

  testWidgets('마지막 하나는 뺄 수 없다고 알려 준다', (tester) async {
    SharedPreferences.setMockInitialValues({
      'quick_income_categories': ['salary'],
    });
    await _pump(
      tester,
      (c) => QuickCategoryEditor.open(c, kind: QuickMoneyKind.income),
    );
    expect(_visibleNames(tester), ['월급']);
    final remove = tester.widget<IconButton>(
      find.widgetWithIcon(IconButton, Icons.remove_circle_outline_rounded),
    );
    expect(remove.onPressed, isNull);
    await tester.tap(_chip('월급'));
    await tester.pumpAndSettle();
    expect(_visibleNames(tester), ['월급']);
    expect(find.text(keepAll('분류는 하나 이상 남겨야 해요')), findsOneWidget);
  });

  testWidgets('지출·수입을 바꿔 가며 따로 고친다', (tester) async {
    await _openEditor(tester);
    await tester.tap(find.text('수입'));
    await tester.pumpAndSettle();
    expect(_visibleNames(tester).first, '월급');
    for (final g in ['근로', '용돈·선물', '금융']) {
      expect(find.text(g), findsOneWidget, reason: g);
    }
    await tester.scrollUntilVisible(_chip('배당'), 200);
    await tester.tap(_chip('배당'));
    await tester.pumpAndSettle();
    expect((await _saved('income'))!.last, 'dividend');
    expect(await _saved('expense'), isNull);
  });

  testWidgets('편집한 분류가 간편 입력 1단계에 바로 보인다', (tester) async {
    await _pump(tester, (c) => QuickMoneySheet.show(c));
    expect(find.widgetWithText(InkWell, '카페'), findsOneWidget);
    await tester.tap(find.byTooltip('분류 편집'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('카페 빼기'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(_chip('택시'), 200);
    await tester.tap(_chip('택시'));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();

    expect(find.byType(QuickMoneySheet), findsOneWidget);
    expect(find.widgetWithText(InkWell, '카페'), findsNothing);
    expect(find.widgetWithText(InkWell, '택시'), findsOneWidget);
    // 끝에 더해졌다 — 기타 다음.
    final other = tester.getTopLeft(find.widgetWithText(InkWell, '기타'));
    final taxi = tester.getTopLeft(find.widgetWithText(InkWell, '택시'));
    expect(
      taxi.dy > other.dy || (taxi.dy == other.dy && taxi.dx > other.dx),
      isTrue,
    );
  });

  testWidgets('첫 줄 자동 정렬 스위치는 분류 순서 학습을 켜고 끈다(기본 켜짐)', (tester) async {
    await _openEditor(tester);
    final toggle = find.widgetWithText(
      SwitchListTile,
      keepAll('쓰는 시간에 맞춰 첫 줄 자동 정렬'),
    );
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(
      (await SharedPreferences.getInstance()).getBool(
        'learning.quick_order.enabled',
      ),
      isFalse,
    );
    // 지출·수입 공통 — 수입으로 바꿔도 꺼진 채다.
    await tester.tap(find.text('수입'));
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);
  });

  testWidgets('320dp·글자 200% 에서 넘치지 않는다', (tester) async {
    await _pump(
      tester,
      (c) => QuickCategoryEditor.open(c),
      size: const Size(320, 640),
      textScale: 2,
    );
    expect(tester.takeException(), isNull);
    await tester.scrollUntilVisible(_chip('기부'), 300);
    expect(tester.takeException(), isNull);
  });
}
