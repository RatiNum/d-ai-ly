// 레벨 보상 — XP 를 기기 기록에서 다시 세고(자동 반복 회차 제외), 알린 보상·단 스티커를
// user_rewards 에 둔다. 홈 레벨 카드는 새 보상이 열리면 축하 줄을 띄우고, 확인하면 지운다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/core/services/rewards_service.dart';
import 'package:daily_app/features/home/widgets/xp_card.dart';
import 'package:daily_app/features/rewards/data/rewards_repository.dart';
import 'package:daily_app/features/rewards/presentation/rewards_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
  });

  Future<void> addRecords(int n) async {
    final db = await DatabaseHelper.database;
    final now = DateTime(2026, 11, 26).toIso8601String();
    for (var i = 0; i < n; i++) {
      if (i.isEven) {
        await db.insert('calendar', {
          'title': '약속 $i',
          'date': '2026-11-26',
          'created_at': now,
        });
      } else {
        await db.insert('expenses', {
          'amount': 1000 + i,
          'date': '2026-11-26',
          'created_at': now,
        });
      }
    }
  }

  test('기록 수는 일정·지출·수입에서 반복이 자동으로 펼친 회차를 뺀다', () async {
    await addRecords(6);
    final db = await DatabaseHelper.database;
    await db.insert('incomes', {'amount': 50000, 'date': '2026-11-25'});
    for (final d in ['2026-12-01', '2026-12-08']) {
      await db.insert('calendar', {
        'title': '주간 회의',
        'date': d,
        'created_at': d,
      });
      await db.insert('recurrence_log', {
        'kind': 'calendar',
        'template_id': 1,
        'occ_date': d,
      });
    }
    final stats = await RewardsRepository().getStats();
    expect(stats.records, 7);
    expect(stats.xp, 35);
  });

  test('알린 보상과 단 스티커', () async {
    await addRecords(30); // 150 XP → Lv3
    final repo = RewardsRepository();
    var st = await repo.getState();
    expect(st.level, 3);
    expect(st.sticker, 'chick');
    expect(st.fresh.map((r) => r.id), ['sticker:dog', 'palette:violet']);

    await repo.markSeen(st.fresh);
    await repo.equipSticker('dog');
    st = await repo.getState();
    expect(st.fresh, isEmpty);
    expect(st.sticker, 'dog');

    // 다른 스티커로 바꾸면 하나만 달린다.
    await repo.equipSticker('chick');
    st = await repo.getState();
    expect(st.sticker, 'chick');

    // 기록을 지워 레벨이 내려가면 잠긴 스티커는 달지 않는다.
    await repo.equipSticker('dog');
    final db = await DatabaseHelper.database;
    await db.delete('calendar');
    await db.delete('expenses');
    st = await repo.getState();
    expect(st.level, 1);
    expect(st.sticker, 'chick');
  });

  testWidgets('홈 레벨 카드: 새 보상 축하 줄과 [확인]', (tester) async {
    await tester.runAsync(() => addRecords(10)); // 50 XP → Lv2
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: SingleChildScrollView(child: XpCard())),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('Lv.2'), findsOneWidget);
    expect(find.text('🎉 레벨 2 달성!'), findsOneWidget);
    expect(find.textContaining('강아지'), findsWidgets);
    expect(find.textContaining('다음 보상 · Lv.3'), findsOneWidget);

    await tester.tap(find.text('확인'));
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }
    await tester.pumpAndSettle();
    expect(find.text('🎉 레벨 2 달성!'), findsNothing);
    final seen = await tester.runAsync(() => RewardsRepository().getState());
    expect(seen!.seen, contains('sticker:dog'));
    expect(RewardsService.nextReward(seen.level)!.key, 'violet');
  });

  testWidgets('보상 화면: 열린 스티커를 누르면 달고, 잠긴 것은 레벨을 보여 준다', (tester) async {
    await tester.runAsync(() => addRecords(10)); // Lv2
    await tester.binding.setSurfaceSize(const Size(420, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      const ProviderScope(
        child: MaterialApp(
          locale: Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: RewardsScreen(),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 5; i++) {
        await tester.runAsync(
          () => Future.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
      await tester.pumpAndSettle();
    }

    await settle();
    expect(find.text('Lv.2'), findsWidgets);
    expect(find.text('달기'), findsOneWidget); // 강아지만 열림(병아리는 달고 있음)
    expect(find.text('Lv.4'), findsWidgets); // 고양이는 잠김
    await tester.tap(find.text('강아지'));
    await settle();
    expect(find.text('강아지 스티커를 달았어요'), findsOneWidget);
    final st = await tester.runAsync(() => RewardsRepository().getState());
    expect(st!.sticker, 'dog');
  });
}
