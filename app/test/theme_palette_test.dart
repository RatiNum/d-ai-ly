// 테마 색(팔레트) — 설정에서 '코랄·모카'를 누르면 저장되고 앱 테마가 바로 바뀌며, 다시
// 켜도 그대로다. 홈 히어로 카드의 그라데이션은 팔레트 조리법(PaletteStyle)을 따르되
// 기본 팔레트는 팔레트를 더하기 전 조리법 그대로다.
import 'dart:math' as math;

import 'package:daily_app/app.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/palette_style.dart';
import 'package:daily_app/features/home/widgets/hero_card.dart';
import 'package:daily_app/features/onboarding/presentation/onboarding_screen.dart';
import 'package:daily_app/features/settings/presentation/settings_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:daily_app/providers/settings_provider.dart';
import 'package:daily_app/providers/streak_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  group('설정의 테마 색', () {
    final classicPrimary = AppTheme.light().colorScheme.primary;
    final coralPrimary = AppTheme.light(
      palette: ThemePalette.coralMocha,
    ).colorScheme.primary;

    Color primaryOf(WidgetTester tester, Finder f) =>
        Theme.of(tester.element(f)).colorScheme.primary;

    testWidgets('코랄·모카를 누르면 저장되고 앱 테마가 바로 바뀐다 — 다시 켜도 그대로', (tester) async {
      expect(coralPrimary, isNot(classicPrimary));
      // 온보딩 전(onboarded 없음)이라 DailyApp 은 온보딩 화면을 띄운다 — 홈 셸의 시작
      // 작업(알림·정기 생성·DB)을 피한다. 밝기는 라이트로 고정(시간 자동이면 저녁엔 다크).
      SharedPreferences.setMockInitialValues({'theme_choice': 'light'});
      await tester.pumpWidget(const ProviderScope(child: DailyApp()));
      await tester.pumpAndSettle();
      expect(primaryOf(tester, find.byType(OnboardingScreen)), classicPrimary);

      // 앱의 내비게이터 위에 설정 화면을 올린다 — 앱 테마를 그대로 물려받는다.
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
      await tester.pumpAndSettle();
      expect(find.text('테마 색'), findsOneWidget);
      expect(find.text('코랄·모카'), findsOneWidget);

      await tester.tap(find.text('코랄·모카'));
      await tester.pumpAndSettle();
      expect(primaryOf(tester, find.byType(SettingsScreen)), coralPrimary);
      // 선택 표시가 코랄·모카 줄로 옮겨 갔다.
      final coralTile = find.ancestor(
        of: find.text('코랄·모카'),
        matching: find.byType(ListTile),
      );
      expect(
        find.descendant(of: coralTile, matching: find.byIcon(Icons.check)),
        findsOneWidget,
      );
      final classicTile = find.ancestor(
        of: find.text('기본'),
        matching: find.byType(ListTile),
      );
      expect(
        find.descendant(of: classicTile, matching: find.byIcon(Icons.check)),
        findsNothing,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_palette'), 'coralMocha');

      // 다시 켜기 — 새 ProviderScope 의 컨트롤러가 저장값을 읽어 온다.
      await tester.pumpWidget(const SizedBox());
      await tester.pumpWidget(
        ProviderScope(key: UniqueKey(), child: const DailyApp()),
      );
      await tester.pumpAndSettle();
      expect(primaryOf(tester, find.byType(OnboardingScreen)), coralPrimary);
    });

    testWidgets('저장값이 없으면 기본 팔레트', (tester) async {
      SharedPreferences.setMockInitialValues({'theme_choice': 'light'});
      await tester.pumpWidget(const ProviderScope(child: DailyApp()));
      await tester.pumpAndSettle();
      expect(primaryOf(tester, find.byType(OnboardingScreen)), classicPrimary);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('theme_palette'), isNull);
    });

    testWidgets('알 수 없는 저장값은 기본 팔레트로 읽는다', (tester) async {
      SharedPreferences.setMockInitialValues({
        'theme_choice': 'light',
        'theme_palette': 'neon',
      });
      await tester.pumpWidget(const ProviderScope(child: DailyApp()));
      await tester.pumpAndSettle();
      expect(primaryOf(tester, find.byType(OnboardingScreen)), classicPrimary);
    });

    testWidgets('견본은 그 팔레트의 두 색을 24dp 원에 칠하고, 고른 줄은 선택됨으로 읽힌다', (tester) async {
      SharedPreferences.setMockInitialValues({
        'theme_choice': 'light',
        'theme_palette': 'coralMocha',
      });
      await tester.pumpWidget(const ProviderScope(child: DailyApp()));
      await tester.pumpAndSettle();
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
      await tester.pumpAndSettle();

      for (final (label, palette) in [
        ('기본', ThemePalette.classic),
        ('코랄·모카', ThemePalette.coralMocha),
      ]) {
        final tile = find.ancestor(
          of: find.text(label),
          matching: find.byType(ListTile),
        );
        final swatch = find.descendant(
          of: tile,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).gradient != null,
          ),
        );
        expect(swatch, findsOneWidget, reason: label);
        // 빈 원이 아니라 실제로 24dp 로 그려진다.
        expect(tester.getSize(swatch), const Size(24, 24), reason: label);
        final scheme = AppTheme.light(palette: palette).colorScheme;
        final colors =
            ((tester.widget<Container>(swatch).decoration! as BoxDecoration)
                        .gradient!
                    as LinearGradient)
                .colors;
        expect(colors, contains(scheme.primary), reason: label);
        expect(colors, contains(scheme.primaryContainer), reason: label);
      }

      final handle = tester.ensureSemantics();
      final coral = find.ancestor(
        of: find.text('코랄·모카'),
        matching: find.byType(ListTile),
      );
      final classic = find.ancestor(
        of: find.text('기본'),
        matching: find.byType(ListTile),
      );
      expect(tester.getSemantics(coral), isSemantics(isSelected: true));
      expect(
        tester.getSemantics(classic),
        isNot(isSemantics(isSelected: true)),
      );
      handle.dispose();
    });

    testWidgets('밝기·언어도 고른 줄이 선택됨으로 읽힌다', (tester) async {
      SharedPreferences.setMockInitialValues({'theme_choice': 'light'});
      await tester.pumpWidget(const ProviderScope(child: DailyApp()));
      await tester.pumpAndSettle();
      tester
          .state<NavigatorState>(find.byType(Navigator).first)
          .push(MaterialPageRoute(builder: (_) => const SettingsScreen()));
      await tester.pumpAndSettle();

      final handle = tester.ensureSemantics();
      // 기본 언어는 한국어.
      for (final (picked, other) in [('라이트', '다크'), ('한국어', 'English')]) {
        // 보상 팔레트 줄이 늘어 언어 줄은 처음 화면 밖에 있다 — 내려서 찾는다.
        await tester.scrollUntilVisible(find.text(picked), 200);
        await tester.pumpAndSettle();
        expect(
          tester.getSemantics(find.text(picked)),
          isSemantics(
            label: picked,
            isSelected: true,
            isInMutuallyExclusiveGroup: true,
            hasTapAction: true,
          ),
          reason: picked,
        );
        expect(
          tester.getSemantics(find.text(other)),
          isSemantics(isSelected: false, isInMutuallyExclusiveGroup: true),
          reason: other,
        );
      }

      // 다크를 고르면 선택이 옮겨 간다.
      await tester.scrollUntilVisible(find.text('라이트'), -200);
      await tester.tap(find.text('다크'));
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(find.text('다크')),
        isSemantics(isSelected: true),
      );
      expect(
        tester.getSemantics(find.text('라이트')),
        isSemantics(isSelected: false),
      );
      handle.dispose();
    });
  });

  group('첫 프레임부터 저장한 색', () {
    Color primaryAt(WidgetTester tester) => Theme.of(
      tester.element(find.byType(Navigator).first),
    ).colorScheme.primary;

    testWidgets('시작 전에 읽은 값을 넘기면 기본 색을 한 번도 그리지 않는다', (tester) async {
      // main 이 하는 그대로: 저장값을 미리 읽어 스코프에 넘긴다.
      SharedPreferences.setMockInitialValues({
        'theme_choice': 'light',
        'theme_palette': 'coralMocha',
      });
      final coral = AppTheme.light(
        palette: ThemePalette.coralMocha,
      ).colorScheme.primary;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            initialThemeChoiceProvider.overrideWith((ref) => ThemeChoice.light),
            initialPaletteProvider.overrideWith(
              (ref) => ThemePalette.coralMocha,
            ),
          ],
          child: const DailyApp(),
        ),
      );
      // 테마 애니메이션(200ms)이 돌았다면 중간 프레임에 다른 색이 보인다 — 프레임마다 본다.
      for (var i = 0; i < 8; i++) {
        expect(primaryAt(tester), coral, reason: 'frame $i');
        await tester.pump(const Duration(milliseconds: 50));
      }
    });

    testWidgets('다크 + 코랄·모카 저장값이면 앱이 코랄 다크로 뜬다', (tester) async {
      SharedPreferences.setMockInitialValues({
        'theme_choice': 'dark',
        'theme_palette': 'coralMocha',
      });
      await tester.pumpWidget(const ProviderScope(child: DailyApp()));
      await tester.pumpAndSettle();
      expect(
        primaryAt(tester),
        AppTheme.dark(palette: ThemePalette.coralMocha).colorScheme.primary,
      );
    });

    test('저장값 이름 풀기: 모르는 값은 기본값', () {
      expect(paletteFromName('coralMocha'), ThemePalette.coralMocha);
      expect(paletteFromName(null), ThemePalette.classic);
      expect(paletteFromName('neon'), ThemePalette.classic);
      expect(themeChoiceFromName('dark'), ThemeChoice.dark);
      expect(themeChoiceFromName(null), ThemeChoice.auto);
    });
  });

  group('코랄 히어로 카드 글자 대비', () {
    double lum(Color c) {
      double ch(double v) => v <= 0.04045
          ? v / 12.92
          : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
      return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
    }

    double contrast(Color a, Color b) {
      final x = lum(a), y = lum(b);
      return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
    }

    for (final (name, theme) in [
      ('light', AppTheme.light(palette: ThemePalette.coralMocha)),
      ('dark', AppTheme.dark(palette: ThemePalette.coralMocha)),
    ]) {
      test('$name: 날짜 줄(onPrimaryContainer 75%)이 그라데이션 어디서나 4.5:1 이상', () {
        final scheme = theme.colorScheme;
        final style = theme.extension<PaletteStyle>()!;
        for (final bg in style.heroGradientColors) {
          final fg = Color.alphaBlend(
            scheme.onPrimaryContainer.withValues(alpha: 0.75),
            bg,
          );
          expect(contrast(fg, bg), greaterThanOrEqualTo(4.5), reason: '$bg');
        }
      });
    }
  });

  group('히어로 카드 그라데이션', () {
    final overrides = <Override>[
      todayEventsProvider.overrideWith((ref) async => []),
      overdueTasksProvider.overrideWith((ref) async => []),
      activeGoalsProvider.overrideWith((ref) async => []),
      maxHabitStreakProvider.overrideWith((ref) async => 0),
      latestMoodProvider.overrideWith((ref) async => null),
    ];

    Widget host(ThemeData theme) => ProviderScope(
      overrides: overrides,
      child: MaterialApp(
        theme: theme,
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: const Scaffold(body: HomeHeroCard()),
      ),
    );

    LinearGradient gradientOf(WidgetTester tester) {
      final box = tester.widget<DecoratedBox>(
        find
            .descendant(
              of: find.byType(HomeHeroCard),
              matching: find.byType(DecoratedBox),
            )
            .first,
      );
      return (box.decoration as BoxDecoration).gradient! as LinearGradient;
    }

    /// 팔레트를 더하기 전 조리법.
    List<Color> classicRecipe(ColorScheme s) => [
      s.primaryContainer,
      Color.lerp(s.primaryContainer, s.tertiaryContainer, 0.45)!,
      s.primaryContainer.withValues(alpha: 0.55),
    ];

    for (final (name, theme) in [
      ('light', AppTheme.light()),
      ('dark', AppTheme.dark()),
    ]) {
      testWidgets('흑백 기본 팔레트 $name 는 그라데이션 없는 옅은 회색 한 장', (tester) async {
        await tester.pumpWidget(host(theme));
        await tester.pumpAndSettle();
        final g = gradientOf(tester);
        final s = theme.colorScheme;
        expect(g.colors, [s.surfaceContainer, s.surfaceContainer]);
        expect(g.stops, isNull);
      });
    }

    for (final (name, theme) in [
      ('light', AppTheme.light(palette: ThemePalette.sky)),
      ('dark', AppTheme.dark(palette: ThemePalette.sky)),
    ]) {
      testWidgets('보상 팔레트(하늘) $name 는 옛 조리법 그대로', (tester) async {
        await tester.pumpWidget(host(theme));
        await tester.pumpAndSettle();
        final g = gradientOf(tester);
        expect(g.colors, classicRecipe(theme.colorScheme));
        expect(g.stops, isNull);
        expect(g.begin, Alignment.topLeft);
        expect(g.end, Alignment.bottomRight);
      });
    }

    for (final (name, theme) in [
      ('light', AppTheme.light(palette: ThemePalette.coralMocha)),
      ('dark', AppTheme.dark(palette: ThemePalette.coralMocha)),
    ]) {
      testWidgets('코랄·모카 $name 는 해 뜨는 하늘 조리법', (tester) async {
        await tester.pumpWidget(host(theme));
        await tester.pumpAndSettle();
        final s = theme.colorScheme;
        final g = gradientOf(tester);
        expect(g.colors, [
          Color.lerp(s.primaryContainer, s.surface, 0.12)!,
          Color.lerp(s.primaryContainer, s.tertiaryContainer, 0.5)!,
          s.tertiaryContainer,
        ]);
        expect(g.stops, [0, 0.5, 1]);
        expect(g.begin, Alignment.topLeft);
        expect(g.end, Alignment.bottomRight);
      });
    }

    testWidgets('PaletteStyle 확장이 없는 테마(테스트의 기본 테마)도 옛 조리법', (tester) async {
      final theme = ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: Colors.teal),
      );
      expect(theme.extension<PaletteStyle>(), isNull);
      await tester.pumpWidget(host(theme));
      await tester.pumpAndSettle();
      final g = gradientOf(tester);
      expect(g.colors, classicRecipe(theme.colorScheme));
      expect(g.stops, isNull);
    });
  });
}
