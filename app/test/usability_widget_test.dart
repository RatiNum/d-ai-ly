// 사용성 측정 화면 — 설정 스위치, 떠 있는 패널(시작·끝내기·건너뛰기·탭 세기·저장 감지),
// 결과 화면(요약·복사·지우기), 320dp·글자 200%·밝기·팔레트.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/suggestions/suggestion_actions.dart';
import 'package:daily_app/features/usability/data/usability_models.dart';
import 'package:daily_app/features/usability/data/usability_probe.dart';
import 'package:daily_app/features/usability/data/usability_store.dart';
import 'package:daily_app/features/usability/presentation/usability_results_screen.dart';
import 'package:daily_app/features/usability/usability_controller.dart';
import 'package:daily_app/features/usability/widgets/usability_layer.dart';
import 'package:daily_app/features/usability/widgets/usability_settings_tile.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late DateTime now;
  late ProviderContainer container;
  late int appPresses;

  UsabilityController ctrl() =>
      container.read(usabilityControllerProvider.notifier);
  UsabilityState state() => container.read(usabilityControllerProvider);

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 11, 26, 14);
    appPresses = 0;
  });

  void setView(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  /// 앱 대신 버튼 하나와 설정 줄이 있는 화면을 측정 층으로 감싼다(app.dart 와 같은 자리).
  Future<void> pumpApp(
    WidgetTester tester, {
    Widget? home,
    ThemeData? theme,
    double textScale = 1,
  }) async {
    // 컨테이너는 ProviderScope 가 갖는다 — 트리가 내려갈 때 함께 정리된다.
    await tester.pumpWidget(
      ProviderScope(
        overrides: [usabilityClockProvider.overrideWithValue(() => now)],
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: UsabilityLayer(child: child!),
          ),
          home:
              home ??
              Scaffold(
                body: ListView(
                  children: [
                    const SizedBox(height: 300),
                    Center(
                      child: ElevatedButton(
                        onPressed: () => appPresses++,
                        child: const Text('앱 버튼'),
                      ),
                    ),
                    const UsabilitySettingsTile(),
                  ],
                ),
              ),
        ),
      ),
    );
    container = ProviderScope.containerOf(
      tester.element(find.byType(UsabilityLayer)),
    );
    await tester.runAsync(() => ctrl().ready);
    await tester.pumpAndSettle();
  }

  Future<void> openPanel(WidgetTester tester) async {
    await tester.tap(find.byKey(UsabilityPanel.pillKey));
    await tester.pumpAndSettle();
  }

  Future<void> enableWithParticipant(WidgetTester tester) async {
    await ctrl().setEnabled(true);
    await tester.pumpAndSettle();
    await openPanel(tester);
    await tester.tap(find.text('다음 참가자'));
    await tester.pumpAndSettle();
  }

  testWidgets('참가자를 골라도 [시작] 자리가 그대로이고, 접힌 버튼은 화면 머리를 덮지 않는다(11-12 리허설)', (
    tester,
  ) async {
    await pumpApp(tester);
    await ctrl().setEnabled(true);
    await tester.pumpAndSettle();
    final pill = tester.getTopLeft(find.byKey(UsabilityPanel.pillKey));
    final height =
        tester.view.physicalSize.height / tester.view.devicePixelRatio;
    expect(pill.dy, greaterThanOrEqualTo(height * 0.35));
    await openPanel(tester);
    final start = find.text('시작');
    final before = tester.getCenter(start);
    await tester.tap(find.text('다음 참가자'));
    await tester.pumpAndSettle();
    expect(tester.getCenter(start), before);
  });

  testWidgets('기본은 꺼져 있고, 설정 스위치로 켜면 저장되고 패널·결과 줄이 생긴다', (tester) async {
    await pumpApp(tester);
    expect(find.byType(UsabilityPanel), findsNothing);
    expect(find.text('측정 결과'), findsNothing);
    final tile = find.widgetWithText(SwitchListTile, '사용성 측정');
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    expect(await const UsabilityStore().enabled(), isTrue);
    expect(find.byType(UsabilityPanel), findsOneWidget);
    expect(find.text('측정 결과'), findsOneWidget);

    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(find.byType(UsabilityPanel), findsNothing);
    expect(await const UsabilityStore().enabled(), isFalse);
  });

  testWidgets('시작하면 접히고, 앱 안의 탭만 세며(버튼은 그대로 눌린다) 저장되면 저절로 멈춘다', (tester) async {
    await pumpApp(tester);
    await enableWithParticipant(tester);
    expect(state().participant, 'P1');

    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    expect(state().isRunning, isTrue);
    // 접혔다 — 카드의 시작 버튼이 사라지고 알약만 남는다.
    expect(find.text('시작'), findsNothing);

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('앱 버튼'));
      await tester.pump();
    }
    expect(appPresses, 3, reason: 'Listener 가 앱의 제스처를 막지 않는다');
    expect(state().running!.taps, 3);

    // 패널을 누른 것은 세지 않는다.
    await openPanel(tester);
    expect(state().running!.taps, 3);
    expect(find.text('3탭 · 0초'), findsOneWidget);

    now = now.add(const Duration(seconds: 9));
    UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
    await tester.pumpAndSettle();
    final a = state().last!;
    expect(a.success, isTrue);
    expect(a.method, UsabilityMethod.sentence);
    expect(a.taps, 3);
    expect(a.seconds, 9);
    // 카드가 준비 화면으로 돌아와 방금 결과를 보이고, 다음 과제를 골라 둔다.
    expect(find.textContaining('성공 · 문장 · 3탭 · 9초'), findsOneWidget);
    expect(state().taskId, 'T2');
  });

  testWidgets('끝내기·건너뛰기 버튼', (tester) async {
    await pumpApp(tester);
    await enableWithParticipant(tester);

    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    await openPanel(tester);
    await tester.tap(find.text('끝내기'));
    await tester.pumpAndSettle();
    expect(state().last!.end, AttemptEnd.stopped);
    expect(state().isRunning, isFalse);

    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();
    await openPanel(tester);
    await tester.tap(find.text('건너뛰기'));
    await tester.pumpAndSettle();
    expect(state().last!.end, AttemptEnd.skipped);
    expect(state().attempts.map((a) => a.taskId), ['T1', 'T2']);
  });

  testWidgets('참가자 id 를 직접 입력하고 과제를 고른다', (tester) async {
    await pumpApp(tester);
    await ctrl().setEnabled(true);
    await tester.pumpAndSettle();
    await openPanel(tester);
    // 참가자가 없으면 시작할 수 없다.
    expect(find.text('참가자를 먼저 고르세요'), findsOneWidget);

    await tester.tap(find.text('직접 입력'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'P9');
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(state().participant, 'P9');
    expect(find.text('P9'), findsOneWidget);

    // 과제 목록은 카드 안에서 굴린다.
    await tester.ensureVisible(find.textContaining('매일 아침 7시 알람'));
    await tester.pumpAndSettle();
    await tester.tap(find.textContaining('매일 아침 7시 알람'));
    await tester.pumpAndSettle();
    expect(state().taskId, 'T3');
  });

  testWidgets('패널에서 결과 화면을 열고 돌아온다', (tester) async {
    await pumpApp(tester);
    await enableWithParticipant(tester);
    await tester.tap(find.widgetWithText(TextButton, '측정 결과'));
    await tester.pumpAndSettle();
    expect(find.byType(UsabilityResultsScreen), findsOneWidget);
    expect(find.textContaining(keepAll('아직 측정한 시도가 없어요')), findsOneWidget);

    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.byType(UsabilityResultsScreen), findsNothing);
    expect(find.text('시작'), findsOneWidget);
  });

  /// 참가자 둘이 문장·간편 입력으로 한 번씩, 하나는 건너뛴 기록.
  Future<void> seed() async {
    await ctrl().ready;
    await ctrl().setEnabled(true);
    await ctrl().addParticipant();
    ctrl().start();
    for (var i = 0; i < 4; i++) {
      ctrl().noteTap();
    }
    now = now.add(const Duration(seconds: 8));
    // 신호는 동기로 전달된다(가짜 시간 안에서 pumpEventQueue 를 기다리면 멈춘다).
    UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
    ctrl().start();
    now = now.add(const Duration(seconds: 30));
    await ctrl().skip();
    await ctrl().addParticipant();
    ctrl().selectTask('T1');
    ctrl().start();
    for (var i = 0; i < 6; i++) {
      ctrl().noteTap();
    }
    now = now.add(const Duration(seconds: 12));
    UsabilityProbe.saved(UsabilityMethod.quick, const ['expense']);
  }

  testWidgets('결과 화면 — 방식별 평균, 참가자별 줄, CSV 복사, 지우기', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String?;
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );
    await pumpApp(tester, home: const UsabilityResultsScreen());
    await seed();
    await tester.pumpAndSettle();

    expect(find.text('입력 방식별 평균(성공한 시도)'), findsOneWidget);
    expect(find.text('문장'), findsOneWidget);
    expect(find.text('간편 입력'), findsOneWidget);
    expect(find.text('1회 · 탭 평균 4(중앙값 4) · 평균 8초(중앙값 8초)'), findsOneWidget);
    expect(find.text('P1'), findsOneWidget);
    expect(find.text('P2'), findsOneWidget);
    expect(find.text('건너뜀 · 저장 없음 · 0탭 · 30초'), findsOneWidget);

    await tester.tap(find.text('CSV 복사'));
    await tester.pumpAndSettle();
    expect(copied, startsWith('participant,task_id,'));
    expect(copied!.trimRight().split('\n'), hasLength(4));
    expect(find.text(keepAll('CSV를 클립보드에 복사했어요')), findsOneWidget);

    await tester.tap(find.text('모두 지우기'));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('모두 지우기'),
      ),
    );
    await tester.pumpAndSettle();
    expect(state().attempts, isEmpty);
    expect(find.textContaining(keepAll('아직 측정한 시도가 없어요')), findsOneWidget);
  });

  testWidgets('자주 쓰는 기록 타일 길(announceSuggestedSave)은 타일로 센다', (tester) async {
    await pumpApp(tester);
    await enableWithParticipant(tester);
    await tester.tap(find.text('시작'));
    await tester.pumpAndSettle();

    final context = tester.element(find.text('앱 버튼'));
    announceSuggestedSave(
      ScaffoldMessenger.of(context),
      container,
      AppLocalizations.of(context)!,
      const AppliedRecord(kind: 'expense', id: 1, amount: 4500),
      label: '스타벅스',
    );
    await tester.pumpAndSettle();
    expect(state().last!.method, UsabilityMethod.tile);
    expect(state().last!.success, isTrue);
  });

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      final name = '${palette.name}·${dark ? '다크' : '라이트'}';
      testWidgets('320dp·글자 200% 에서 패널과 결과 화면이 넘치지 않는다: $name', (tester) async {
        setView(tester, const Size(320, 640));
        final theme = dark
            ? AppTheme.dark(palette: palette)
            : AppTheme.light(palette: palette);
        await pumpApp(tester, theme: theme, textScale: 2);
        await enableWithParticipant(tester);
        expect(tester.takeException(), isNull, reason: '준비 카드');
        // 시작 버튼은 카드 아래에 고정돼 굴리지 않아도 눌린다.
        expect(find.text('시작').hitTestable(), findsOneWidget);
        await tester.tap(find.text('시작'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '재는 중 알약');
        await openPanel(tester);
        expect(tester.takeException(), isNull, reason: '재는 중 카드');
        expect(find.text('끝내기').hitTestable(), findsOneWidget);
        await tester.tap(find.text('끝내기'));
        await tester.pumpAndSettle();

        await seed();
        await tester.pumpWidget(const SizedBox());
        await pumpApp(
          tester,
          home: const UsabilityResultsScreen(),
          theme: theme,
          textScale: 2,
        );
        expect(tester.takeException(), isNull, reason: '결과 화면');
        expect(find.text('CSV 내보내기'), findsOneWidget);
      });
    }
  }
}
