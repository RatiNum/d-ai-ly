import 'package:flutter/material.dart';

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
    final bg = isLight ? const Color(0xFFF6F6FB) : scheme.surface;

    return ThemeData(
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
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(
            color: scheme.outlineVariant.withValues(alpha: isLight ? 0.5 : 0.9),
          ),
        ),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 1,
        backgroundColor: scheme.surface,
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
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        // 다크는 채움만으로 경계가 안 보여 알파를 올리고 테두리를 추가.
        fillColor: scheme.surfaceContainerHighest.withValues(
          alpha: isLight ? 0.45 : 0.8,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: isLight
              ? BorderSide.none
              : BorderSide(color: scheme.outline.withValues(alpha: 0.5)),
        ),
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant.withValues(alpha: 0.5),
        space: 16,
      ),
    );
  }
}
