// 11-11 리허설 관찰 2 — 타일을 누르면 '자주 쓰는 기록' 칸이 다시 불러오는 동안 잠깐
// 사라졌다 돌아와 아래 내역이 위로 밀렸다. 그 사이 [두기] 자리를 누르면 옆 타일이 눌렸다.
// 다시 불러오는 동안에도 이전 값을 그대로 그려 자리가 흔들리지 않아야 한다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/features/expenses/data/frequent_money.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/features/expenses/data/routines.dart';
import 'package:daily_app/features/expenses/widgets/frequent_tiles.dart';
import 'package:daily_app/features/input/widgets/ampm_correction_snack.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _tick = StateProvider<int>((ref) => 0);

const _combo = FrequentCombo(
  kind: QuickMoneyKind.expense,
  category: '카페',
  note: '스타벅스',
  amount: 4500,
  count: 3,
  lastDate: '2026-11-10',
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('다시 불러오는 동안에도 타일 줄이 그대로 있다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          frequentMoneyProvider.overrideWith((ref) async {
            ref.watch(_tick);
            await Future<void>.delayed(const Duration(milliseconds: 200));
            return const [_combo];
          }),
          routinesProvider.overrideWith((ref) async => const <Routine>[]),
          routineOfferProvider.overrideWith((ref) async => null),
          routinesEnabledProvider.overrideWith((ref) async => true),
        ],
        child: MaterialApp(
          theme: AppTheme.light(),
          locale: const Locale('ko'),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: FrequentTiles()),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 250));
    final tile = find.textContaining('스타벅스');
    expect(tile, findsWidgets);
    final before = tester.getTopLeft(tile.first);

    // 기록이 하나 늘었다 — 공급자가 다시 계산하는 중(200ms)에도 같은 자리에 있어야 한다.
    ProviderScope.containerOf(
      tester.element(find.byType(FrequentTiles)),
    ).read(_tick.notifier).state++;
    await tester.pump(const Duration(milliseconds: 50));
    expect(tile, findsWidgets);
    expect(tester.getTopLeft(tile.first), before);
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getTopLeft(tile.first), before);
  });

  test('오전/오후 정정 스낵바는 보통 스낵바보다 오래 떠 있다', () {
    expect(
      ampmCorrectionShown,
      greaterThanOrEqualTo(const Duration(seconds: 12)),
    );
  });

  test('고치기 칩 줄은 정정 스낵바보다 먼저 내려가지 않는다(입력바 높이가 그대로)', () {
    expect(quickFixShown, greaterThanOrEqualTo(ampmCorrectionShown));
  });
}
