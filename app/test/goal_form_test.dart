// 목표 직접 추가 — 저축 목표는 목표 금액 없이 저장되지 않는다.
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/widgets/goal_form.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Repo extends GoalsRepository {
  final saved = <({String title, String type, double? target})>[];

  @override
  Future<int> insertGoal({
    required String title,
    required String type,
    String? deadline,
    double? targetValue,
  }) async {
    saved.add((title: title, type: type, target: targetValue));
    return saved.length;
  }

  @override
  Future<List<Map<String, dynamic>>> getActiveGoals() async => const [];
}

void main() {
  testWidgets('저축 목표는 목표 금액을 받아야 저장된다', (tester) async {
    final repo = _Repo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [goalsRepositoryProvider.overrideWithValue(repo)],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => GoalFormSheet.show(context),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    // 금액 칸은 저축을 고를 때만 보인다.
    expect(find.widgetWithText(TextField, '목표 금액'), findsNothing);
    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('저축').last);
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '목표 금액'), findsOneWidget);

    await tester.enterText(find.byType(TextField).first, '여행 자금');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(find.text('저축 목표는 목표 금액을 입력해 주세요.'), findsOneWidget);
    expect(repo.saved, isEmpty);

    await tester.enterText(
      find.widgetWithText(TextField, '목표 금액'),
      '1,500,000',
    );
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(repo.saved.single.type, 'saving');
    expect(repo.saved.single.target, 1500000);
    expect(find.byType(GoalFormSheet), findsNothing, reason: '저장하면 닫힌다');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('다른 유형은 금액 없이 저장된다', (tester) async {
    final repo = _Repo();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [goalsRepositoryProvider.overrideWithValue(repo)],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: Locale('ko'),
          home: Scaffold(body: GoalFormSheet()),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField).first, '책 한 권');
    await tester.tap(find.text('저장'));
    await tester.pump();
    expect(repo.saved.single.type, 'project');
    expect(repo.saved.single.target, isNull);
  });
}
