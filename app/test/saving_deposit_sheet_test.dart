// 목표 상세의 저축 입금 — 나눌 수 없는 입금은 시트 안에서 알리고, 하위 목표를 눌러
// 그 목표에 바로 넣을 수 있다.
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/goals/widgets/goal_detail_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Saving extends SavingService {
  final deposits = <(int, double)>[];

  @override
  Future<bool> depositTo(
    int goalId,
    double amount, {
    List<SavingDeposit>? log,
  }) async {
    deposits.add((goalId, amount));
    return goalId != 1; // 1번(수동 배분 그룹)은 나눌 곳이 없다
  }
}

void main() {
  const group = <String, dynamic>{
    'id': 1,
    'title': '여행',
    'type': 'saving',
    'status': 'active',
    'progress': 0,
    'current_value': 0,
    'target_value': 1000,
    'alloc_strategy': AllocStrategy.manual,
  };

  Future<_Saving> pump(WidgetTester tester) async {
    final saving = _Saving();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          savingServiceProvider.overrideWithValue(saving),
          tasksProvider.overrideWith((ref, id) async => const []),
          goalProgressProvider.overrideWith(
            (ref, id) async => GoalProgress(goalId: id, total: 0, done: 0),
          ),
          subGoalsProvider.overrideWith(
            (ref, id) async => const [
              {
                'id': 2,
                'title': '항공',
                'type': 'saving',
                'progress': 0,
                'current_value': 0,
                'target_value': 1000,
              },
            ],
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => GoalDetailSheet.show(context, group),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return saving;
  }

  Future<void> enterAmount(WidgetTester tester, String amount) async {
    await tester.enterText(find.byType(TextField).last, amount);
    await tester.tap(find.widgetWithText(FilledButton, '입금'));
    await tester.pumpAndSettle();
  }

  testWidgets('수동 배분 그룹에 넣으면 시트를 닫지 않고 까닭을 보여 준다', (tester) async {
    final saving = await pump(tester);
    await tester.tap(find.widgetWithText(OutlinedButton, '입금'));
    await tester.pumpAndSettle();
    await enterAmount(tester, '400');

    expect(saving.deposits, [(1, 400.0)]);
    expect(
      find.text(keepAll('자동으로 나누지 않았어요. 하위 목표를 눌러 직접 입금해 주세요.')),
      findsOneWidget,
    );
    expect(find.byType(GoalDetailSheet), findsOneWidget);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('하위 목표를 누르면 그 목표에 바로 입금한다', (tester) async {
    final saving = await pump(tester);
    await tester.tap(find.text('항공'));
    await tester.pumpAndSettle();
    await enterAmount(tester, '400');

    expect(saving.deposits, [(2, 400.0)]);
    expect(find.byType(GoalDetailSheet), findsNothing, reason: '입금하면 닫힌다');
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));
}
