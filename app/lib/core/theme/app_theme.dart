import 'package:flutter/material.dart';

import 'app_tokens.dart';
import 'money_colors.dart';

/// D-AI-LY 전역 테마(Material 3). 라이트/다크 공통 구성.
class AppTheme {
  AppTheme._();

  static const Color seed = Color(0xFF5B5BD6); // 차분한 인디고-바이올렛

  /// 앱 글꼴. 컴포넌트 테마에 직접 만든 TextStyle 은 ThemeData.fontFamily 를 물려받지
  /// 않는다(AppBar 제목·탭 라벨이 기기 기본 글꼴로 떨어졌다) — 그런 곳에는 이걸 적는다.
  static const String font = 'Pretendard';

  static ThemeData light() => _build(Brightness.light);
  static ThemeData dark() => _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    final scheme = ColorScheme.fromSeed(
      seedColor: seed,
      brightness: brightness,
    );
    final isLight = brightness == Brightness.light;
    // 라이트 배경은 시드에서 나온 surfaceContainerLow(예전 하드코딩 F6F6FB 와 거의 같은 색).
    final bg = isLight ? scheme.surfaceContainerLow : scheme.surface;

    final base = ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      fontFamily: font,
      scaffoldBackgroundColor: bg,
      extensions: [isLight ? MoneyColors.light : MoneyColors.dark],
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
        titleTextStyle: TextStyle(
          fontFamily: font,
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        elevation: 0,
        margin: const EdgeInsets.symmetric(vertical: 6),
        // 다크는 배경(surface)과 동일 색이면 카드가 묻혀서 한 단계 밝은 컨테이너 사용.
        color: isLight ? scheme.surface : scheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isLight ? 0.5 : 0.9),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 1,
        // M3 기본(surfaceContainer). surface 면 배경(surfaceContainerLow)보다 밝아 흰 띠가 떴다.
        backgroundColor: scheme.surfaceContainer,
        indicatorColor: scheme.primaryContainer,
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
        // 다크는 채움만으로 경계가 안 보여 알파를 올린다.
        fillColor: scheme.surfaceContainerHighest.withValues(
          alpha: isLight ? 0.45 : 0.8,
        ),
        // 상태별 테두리(enabledBorder·focusedBorder…)를 테마에 두면 위젯이 직접 정한
        // border: InputBorder.none(입력바·검색칸)까지 덮는다. 기본 border 하나에 선 색만
        // 상태로 정한다 — 평소엔 없음, 포커스 primary 2, 오류 error.
        border: UnderlineInputBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
        activeIndicatorBorder: WidgetStateBorderSide.resolveWith((states) {
          final focused = states.contains(WidgetState.focused);
          if (states.contains(WidgetState.error)) {
            return BorderSide(color: scheme.error, width: focused ? 2 : 1);
          }
          if (focused) return BorderSide(color: scheme.primary, width: 2);
          return BorderSide.none;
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
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.md),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.5),
        space: 16,
      ),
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
