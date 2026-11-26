import 'package:flutter/material.dart';

import 'app_lines.dart';
import 'app_tokens.dart';
import 'money_colors.dart';
import 'palette_style.dart';
import 'theme_palette.dart';

/// D-AI-LY 전역 테마(Material 3). 라이트/다크 공통 구성.
///
/// 팔레트는 둘 — 기본(인디고, [ThemePalette.classic])과 설정에서 고르는 '코랄·모카'
/// ([ThemePalette.coralMocha]). 기본 팔레트의 ThemeData 는 팔레트를 더하기 전과 같아야
/// 한다(app_theme_test 가 지킨다) — 코랄 쪽 컴포넌트 손질은 전부 `coral` 분기 안에만 둔다.
class AppTheme {
  AppTheme._();

  // 에메랄드 — D-AI-LY 마크(줄 D)와 앱 아이콘의 색. 2026-11-26 보라(5B5BD6)에서 바꿨다.
  static const Color seed = Color(0xFF0B7A5F);

  /// 코랄·모카의 브랜드 색(밝은 코랄). fromSeed(vibrant) 의 바탕이다 — 보조가 모카,
  /// 3차가 호박색으로 나와 바탕으로 알맞다. 글자·버튼이 쓰는 primary 는 시드보다 짙다:
  /// 지출 달력의 토요일 날짜(primary)가 빈 칸(surfaceContainer) 위에서 4.5:1 을 넘어야
  /// 해서(money_colors_test) 밝은 코랄은 primaryContainer·히어로 그라데이션이 맡는다.
  static const Color coralSeed = Color(0xFFE0705A);

  /// 앱 글꼴. 컴포넌트 테마에 직접 만든 TextStyle 은 ThemeData.fontFamily 를 물려받지
  /// 않는다(AppBar 제목·탭 라벨이 기기 기본 글꼴로 떨어졌다) — 그런 곳에는 이걸 적는다.
  static const String font = 'Pretendard';

  static ThemeData light({ThemePalette palette = ThemePalette.classic}) =>
      _built.putIfAbsent((Brightness.light, palette), () {
        return _build(Brightness.light, palette);
      });
  static ThemeData dark({ThemePalette palette = ThemePalette.classic}) =>
      _built.putIfAbsent((Brightness.dark, palette), () {
        return _build(Brightness.dark, palette);
      });

  /// 만든 테마는 다시 쓴다. 앱이 다시 그려질 때마다 새 ThemeData 를 만들면 코랄의
  /// 내비 아이콘 색 함수(WidgetStateProperty)가 매번 새것이라 테마가 '바뀐' 것으로 보여
  /// 화면 전체가 200ms 테마 애니메이션을 돌았다.
  static final _built = <(Brightness, ThemePalette), ThemeData>{};

  /// 팔레트의 색 역할 — 설정 화면이 견본(primary·primaryContainer)을 그릴 때 쓴다.
  static ColorScheme scheme(Brightness brightness, ThemePalette palette) =>
      _scheme(brightness, palette);

  static ColorScheme _scheme(Brightness brightness, ThemePalette palette) =>
      switch (palette) {
        ThemePalette.classic => ColorScheme.fromSeed(
          seedColor: seed,
          brightness: brightness,
        ),
        ThemePalette.coralMocha => _coralScheme(brightness),
        // 레벨 보상 팔레트 — 기본 팔레트와 같은 조리법(시드 하나에서 색 역할 전부)이다.
        _ => ColorScheme.fromSeed(
          seedColor: rewardSeeds[palette]!,
          brightness: brightness,
        ),
      };

  /// 레벨 보상으로 여는 팔레트의 시드 색.
  static const Map<ThemePalette, Color> rewardSeeds = {
    ThemePalette.violet: Color(0xFF5B5BD6), // 예전 브랜드 보라
    ThemePalette.sky: Color(0xFF2F80ED),
    ThemePalette.sunset: Color(0xFFD9822B),
    ThemePalette.cherry: Color(0xFFD0457A),
    ThemePalette.ink: Color(0xFF56606E),
  };

  /// 코랄(주색)·모카 브라운(보조)·꿀빛 골드(3차)에 따뜻한 아이보리 면. 시드에서 뽑은 뒤
  /// 색 역할을 직접 정한다 — 수치는 대비(app_theme_test·money_colors_test)·색각 검증을
  /// 거쳤다.
  static ColorScheme _coralScheme(Brightness brightness) {
    final base = ColorScheme.fromSeed(
      seedColor: coralSeed,
      brightness: brightness,
      dynamicSchemeVariant: DynamicSchemeVariant.vibrant,
    );
    if (brightness == Brightness.light) {
      return base.copyWith(
        // 코랄(테라코타 쪽) — 흰 글자 5.5:1, 빈 달력 칸 위 4.65:1. 일요일(error)과 토요일
        // (primary)이 둘 다 붉어 갈리게, 주색은 주황 쪽으로·오류는 진홍 쪽으로 벌렸다.
        primary: const Color(0xFFB4451F),
        onPrimary: const Color(0xFFFFFFFF),
        primaryContainer: const Color(0xFFFFC7B6), // 복숭아빛 코랄
        onPrimaryContainer: const Color(0xFF5E1E0E),
        // 모카 브라운 — 칩·세그먼트 선택 면은 라떼색.
        secondary: const Color(0xFF7A5443),
        onSecondary: const Color(0xFFFFFFFF),
        secondaryContainer: const Color(0xFFF3DDCE),
        onSecondaryContainer: const Color(0xFF4E3226),
        // 꿀빛 골드 — 히어로 그라데이션의 끝, 완료 표시.
        tertiary: const Color(0xFF7F5E12),
        onTertiary: const Color(0xFFFFFFFF),
        tertiaryContainer: const Color(0xFFFFE1A3),
        onTertiaryContainer: const Color(0xFF4A3800),
        // 오류는 코랄과 갈리도록 더 차가운 진홍·베리(일요일 날짜도 이 색).
        error: const Color(0xFFA8273F),
        onError: const Color(0xFFFFFFFF),
        errorContainer: const Color(0xFFFFD9DF),
        onErrorContainer: const Color(0xFF86182F),
        // 따뜻한 아이보리 면 — 카드(surface)는 종이처럼 희고 배경(Low)은 크림.
        surface: const Color(0xFFFFFBF7),
        surfaceBright: const Color(0xFFFFFBF7),
        surfaceDim: const Color(0xFFE4D3C6),
        surfaceContainerLowest: const Color(0xFFFFFFFF),
        surfaceContainerLow: const Color(0xFFF9F0E8),
        surfaceContainer: const Color(0xFFF5EAE0),
        surfaceContainerHigh: const Color(0xFFEFE2D6),
        surfaceContainerHighest: const Color(0xFFE9DBCE),
        onSurface: const Color(0xFF2B1F19), // 모카 먹색
        onSurfaceVariant: const Color(0xFF5B4A41),
        outline: const Color(0xFF8C7A70),
        outlineVariant: const Color(0xFFE1CFC3),
        inverseSurface: const Color(0xFF3B2D26), // 스낵바
        onInverseSurface: const Color(0xFFFBEDE4),
        inversePrimary: const Color(0xFFFFB48C),
        surfaceTint: const Color(0xFFB4451F),
        shadow: const Color(0xFF3B2D26),
      );
    }
    return base.copyWith(
      // 살구빛 코랄. 오류(장미빛)와 색상이 30° 넘게 벌어진다.
      primary: const Color(0xFFFFB48C),
      onPrimary: const Color(0xFF5C1F0C),
      primaryContainer: const Color(0xFF823524),
      onPrimaryContainer: const Color(0xFFFFDACF),
      secondary: const Color(0xFFE3C0AF),
      onSecondary: const Color(0xFF432A1F),
      secondaryContainer: const Color(0xFF5C4035),
      onSecondaryContainer: const Color(0xFFFFDCCB),
      tertiary: const Color(0xFFE9C97E),
      onTertiary: const Color(0xFF402F00),
      tertiaryContainer: const Color(0xFF5C4612),
      onTertiaryContainer: const Color(0xFFFFE1A3),
      error: const Color(0xFFFF9FB4),
      onError: const Color(0xFF680010),
      errorContainer: const Color(0xFF8C1D33),
      onErrorContainer: const Color(0xFFFFD9DF),
      // 다크는 푸른 검정이 아니라 따뜻한 숯·모카.
      surface: const Color(0xFF1C1512),
      surfaceBright: const Color(0xFF453A35),
      surfaceDim: const Color(0xFF1C1512),
      surfaceContainerLowest: const Color(0xFF160F0D),
      surfaceContainerLow: const Color(0xFF261E1A),
      surfaceContainer: const Color(0xFF2D2420),
      surfaceContainerHigh: const Color(0xFF382D28),
      surfaceContainerHighest: const Color(0xFF433731),
      onSurface: const Color(0xFFF3E5DD),
      onSurfaceVariant: const Color(0xFFDAC5B9),
      outline: const Color(0xFFA28F84),
      outlineVariant: const Color(0xFF564840),
      inverseSurface: const Color(0xFFF3E5DD),
      onInverseSurface: const Color(0xFF3B2D26),
      // 스낵바 버튼 글자(밝은 스낵바 위). 라이트 primary(B4451F)는 4.48:1 이라 한 단계 짙게.
      inversePrimary: const Color(0xFFAD421D),
      surfaceTint: const Color(0xFFFFB48C),
    );
  }

  static ThemeData _build(Brightness brightness, ThemePalette palette) {
    final scheme = _scheme(brightness, palette);
    final isLight = brightness == Brightness.light;
    final coral = palette == ThemePalette.coralMocha;
    // 라이트 배경은 surfaceContainerLow — 기본은 시드에서 나온 옅은 초록빛 회색(보라 시절
    // 하드코딩 F6F6FB 와 거의 같은 색), 코랄은 크림(그 위에 희고 따뜻한 카드가 종이처럼 뜬다).
    final bg = isLight ? scheme.surfaceContainerLow : scheme.surface;
    final money = switch (palette) {
      ThemePalette.coralMocha =>
        isLight ? MoneyColors.coralLight : MoneyColors.coralDark,
      _ => isLight ? MoneyColors.light : MoneyColors.dark,
    };
    final style = coral
        ? PaletteStyle.coralMocha(scheme)
        : PaletteStyle.classic(scheme);

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: font,
      scaffoldBackgroundColor: bg,
      extensions: [money, style],
      // 화면 전환: M3 fade-forwards (전 플랫폼 일관 — 3.44에서 Cupertino 빌더 제거됨)
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),
      appBarTheme: AppBarTheme(
        centerTitle: true,
        elevation: 0,
        scrolledUnderElevation: 0,
        backgroundColor: bg,
        foregroundColor: scheme.onSurface,
        // 머리줄과 본문이 같은 바탕색이라 경계가 안 보였다 — 아래에 또렷한 1pt 선(11-26).
        shape: Border(bottom: BorderSide(color: AppLines.strong(scheme))),
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      // 코랄의 카드는 부드러운 종이: 라이트는 옅은 모카 그림자 + 아주 흐린 테두리, 다크는
      // 그림자가 안 보여 한 단계 밝은 컨테이너에 테두리로 경계를 낸다. 기본 팔레트는 평면.
      cardTheme: CardThemeData(
        elevation: coral && isLight ? 1 : 0,
        shadowColor: coral ? scheme.shadow.withValues(alpha: 0.55) : null,
        margin: const EdgeInsets.symmetric(vertical: 6),
        // 다크는 배경(surface)과 동일 색이면 카드가 묻혀서 한 단계 밝은 컨테이너 사용.
        color: isLight ? scheme.surface : scheme.surfaceContainerLow,
        // 테두리는 모든 팔레트에서 또렷하게(11-26, 흐리다는 지적) — AppLines.soft.
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: AppLines.soft(scheme)),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        // 코랄은 크림 배경보다 한 단계 짙은 모래색 띠라 그림자 없이도 경계가 선다.
        elevation: coral ? 0 : 1,
        // M3 기본(surfaceContainer). surface 면 배경(surfaceContainerLow)보다 밝아 흰 띠가 떴다.
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
        // 코랄: 복숭아빛 표시자 위 아이콘은 onPrimaryContainer, 나머지는 onSurfaceVariant.
        iconTheme: coral
            ? WidgetStateProperty.resolveWith(
                (states) => IconThemeData(
                  color: states.contains(WidgetState.selected)
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                ),
              )
            : null,
        labelTextStyle: WidgetStatePropertyAll(
          TextStyle(
            fontFamily: font,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: scheme.onSurface,
          ),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          // 코랄: M3 기본(outline 그대로)은 아이보리 위에서 너무 짙다.
          side: coral
              ? BorderSide(color: scheme.outline.withValues(alpha: 0.7))
              : null,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.md),
          ),
        ),
      ),
      // 채운 입력칸 + 둥근 밑줄 테두리. 외곽선(OutlineInputBorder)을 선 없이 쓰면 떠오른
      // 라벨이 없는 외곽선 자리(칸 윗변)에 걸쳐 그려지고 포커스 표시도 없었다. 밑줄
      // 계열이면 라벨이 칸 안에 뜨고, 포커스·오류 때만 아래 선이 생긴다.
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        // 다크는 채움만으로 경계가 안 보여 알파를 올린다. 코랄 라이트는 모래색이 조금 더.
        fillColor: scheme.surfaceContainerHighest.withValues(
          alpha: isLight ? (coral ? 0.5 : 0.45) : 0.8,
        ),
        // 상태별 테두리(enabledBorder·focusedBorder…)를 테마에 두면 위젯이 직접 정한
        // border: InputBorder.none(입력바·검색칸)까지 덮는다. 기본 border 하나에 선 색만
        // 상태로 정한다 — 평소엔 없음, 포커스 primary 2, 오류 error.
        border: UnderlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        // 평소에도 칸 아래에 옅은 선을 둬 입력칸 경계가 보이게 한다(11-26). 입력바·검색칸처럼
        // border: InputBorder.none 을 쓴 칸에는 그려지지 않는다.
        activeIndicatorBorder: WidgetStateBorderSide.resolveWith((states) {
          final focused = states.contains(WidgetState.focused);
          if (states.contains(WidgetState.error)) {
            return BorderSide(color: scheme.error, width: focused ? 2 : 1);
          }
          if (focused) return BorderSide(color: scheme.primary, width: 2);
          return BorderSide(color: AppLines.soft(scheme));
        }),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
      ),
      // 스낵바는 전부 둥근 카드 하나의 모양으로 맞춘다. 앱 화면(AppShell)의 스낵바는
      // floating 이어도 Scaffold 가 bottomNavigationBar(독) 위에 놓으므로 따로 띄우는
      // 여백을 주지 않는다. 시연 레이아웃의 재시작 안내처럼 루트 메신저로 가는 것은 창
      // 맨 아래에 뜬다. 색은 M3 기본(inverseSurface) — 라이트·다크 대비가 보장된다.
      // 색·시간·닫힘 규칙은 shared/app_snack.dart 가 정한다.
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      chipTheme: ChipThemeData(
        side: BorderSide(color: AppLines.soft(scheme)),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      // 코랄의 대화상자·시트는 카드와 같은 종이색(M3 기본 surfaceContainerHigh 는 크림
      // 위에서 탁하다). 기본 팔레트는 M3 기본값.
      dialogTheme: coral
          ? DialogThemeData(
              backgroundColor: isLight
                  ? scheme.surface
                  : scheme.surfaceContainerHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(AppRadius.xl),
              ),
            )
          : null,
      bottomSheetTheme: coral
          ? BottomSheetThemeData(
              backgroundColor: isLight
                  ? scheme.surface
                  : scheme.surfaceContainerLow,
            )
          : null,
      dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 16),
    );
    return base.copyWith(textTheme: _hangulSpacing(base.textTheme));
  }

  /// M3 기본 자간(본문 0.25·라벨 0.1~0.5)은 라틴 글자 기준이라 한글이 성기게 벌어진다.
  /// Pretendard 는 자간 0 으로 설계됐다 — 모든 역할의 자간을 0 으로.
  static TextTheme _hangulSpacing(TextTheme t) {
    TextStyle? z(TextStyle? s) => s?.copyWith(letterSpacing: 0);
    return t.copyWith(
      displayLarge: z(t.displayLarge),
      displayMedium: z(t.displayMedium),
      displaySmall: z(t.displaySmall),
      headlineLarge: z(t.headlineLarge),
      headlineMedium: z(t.headlineMedium),
      headlineSmall: z(t.headlineSmall),
      titleLarge: z(t.titleLarge),
      titleMedium: z(t.titleMedium),
      titleSmall: z(t.titleSmall),
      bodyLarge: z(t.bodyLarge),
      bodyMedium: z(t.bodyMedium),
      bodySmall: z(t.bodySmall),
      labelLarge: z(t.labelLarge),
      labelMedium: z(t.labelMedium),
      labelSmall: z(t.labelSmall),
    );
  }
}
