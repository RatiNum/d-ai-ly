// 테마 규칙 — 글꼴·자간·입력칸 테두리. 하나라도 풀리면 화면 전체가 조용히 달라진다.
//
// 팔레트가 둘(기본·코랄·모카)이라 규칙은 둘 다 돈다. 기본 팔레트는 '팔레트를 더하기 전과
// 같은가'를 따로 지킨다 — 사용자 결정이 기본 테마는 그대로 두는 것이라, 코랄 쪽 손질이
// 기본 분기로 새면 여기서 잡힌다. 코랄은 색 역할 쌍의 대비(WCAG AA)를 잰다.
import 'dart:io';
import 'dart:math' as math;

import 'package:daily_app/core/theme/accent_colors.dart';
import 'package:daily_app/core/theme/app_lines.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/money_colors.dart';
import 'package:daily_app/core/theme/palette_style.dart';
import 'package:daily_app/providers/settings_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// sRGB 채널(0~1) → 선형값.
double _lin(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// WCAG 상대 휘도(불투명 색 기준).
double _luminance(Color c) {
  assert(c.a == 1.0, '불투명 색만 휘도를 잰다: ${_hex(c)}');
  return 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);
}

/// WCAG 대비율 (L1 + 0.05) / (L2 + 0.05).
double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

void main() {
  for (final palette in ThemePalette.values) {
    for (final (name, theme) in [
      ('light', AppTheme.light(palette: palette)),
      ('dark', AppTheme.dark(palette: palette)),
    ]) {
      group('${palette.name} $name', () {
        test('모든 글자 역할의 자간은 0(한글이 성기게 벌어지지 않게)', () {
          final t = theme.textTheme;
          final roles = {
            'displayLarge': t.displayLarge,
            'headlineSmall': t.headlineSmall,
            'titleLarge': t.titleLarge,
            'titleMedium': t.titleMedium,
            'bodyLarge': t.bodyLarge,
            'bodyMedium': t.bodyMedium,
            'bodySmall': t.bodySmall,
            'labelLarge': t.labelLarge,
            'labelMedium': t.labelMedium,
            'labelSmall': t.labelSmall,
          };
          roles.forEach((k, v) => expect(v?.letterSpacing, 0, reason: k));
        });

        test('컴포넌트 테마에 직접 만든 글자도 앱 글꼴', () {
          expect(theme.appBarTheme.titleTextStyle?.fontFamily, AppTheme.font);
          expect(
            theme.navigationBarTheme.labelTextStyle?.resolve({})?.fontFamily,
            AppTheme.font,
          );
        });

        test('입력칸은 상태별 테두리를 테마에 두지 않는다', () {
          // 두면 입력바·검색칸이 직접 정한 border: InputBorder.none 까지 덮어 포커스 때
          // 밑줄이 생긴다. 선 색은 activeIndicatorBorder 로만 정한다 — 평소엔 옅은 선.
          final d = theme.inputDecorationTheme;
          expect(d.enabledBorder, isNull);
          expect(d.focusedBorder, isNull);
          expect(d.errorBorder, isNull);
          expect(d.focusedErrorBorder, isNull);
          expect(d.border, isA<UnderlineInputBorder>());
          final side = d.activeIndicatorBorder as WidgetStateBorderSide;
          expect(
            side.resolve({}),
            BorderSide(color: AppLines.soft(theme.colorScheme)),
          );
          expect(
            side.resolve({WidgetState.focused})?.color,
            theme.colorScheme.primary,
          );
          expect(
            side.resolve({WidgetState.error})?.color,
            theme.colorScheme.error,
          );
        });

        test('머리줄 아래·카드·칩에 또렷한 테두리가 있다', () {
          final scheme = theme.colorScheme;
          expect(
            theme.appBarTheme.shape,
            Border(bottom: BorderSide(color: AppLines.strong(scheme))),
          );
          expect(
            (theme.cardTheme.shape! as RoundedRectangleBorder).side.color,
            AppLines.soft(scheme),
          );
          expect(theme.chipTheme.side?.color, AppLines.soft(scheme));
          expect(theme.dividerTheme.color, scheme.outlineVariant);
          // 선은 바탕보다 짙거나(라이트) 밝아야(다크) 보인다.
          final bg = theme.scaffoldBackgroundColor.computeLuminance();
          final line = AppLines.strong(scheme).computeLuminance();
          expect((bg - line).abs(), greaterThan(0.08));
        });

        test('돈 색·팔레트 조리법 확장이 둘 다 등록돼 있다', () {
          expect(theme.extension<MoneyColors>(), isNotNull);
          expect(theme.extension<PaletteStyle>(), isNotNull);
        });
      });
    }
  }

  group('기본 팔레트는 흑백 + 에메랄드 포인트(11-26)', () {
    // palette 를 안 주면 기본 — 호출부(app_snack_test 등)가 그대로 기본 테마를 받는다.
    test('palette 기본값은 classic', () {
      expect(
        AppTheme.light().colorScheme,
        AppTheme.light(palette: ThemePalette.classic).colorScheme,
      );
      expect(
        AppTheme.dark().colorScheme,
        AppTheme.dark(palette: ThemePalette.classic).colorScheme,
      );
    });

    bool gray(Color c) {
      final r = (c.r * 255).round(), g = (c.g * 255).round();
      final b = (c.b * 255).round();
      return (r - g).abs() <= 2 && (g - b).abs() <= 2 && (r - b).abs() <= 2;
    }

    double contrast(Color a, Color b) {
      final la = a.computeLuminance(), lb = b.computeLuminance();
      return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05);
    }

    for (final (name, theme, brightness) in [
      ('light', AppTheme.light(), Brightness.light),
      ('dark', AppTheme.dark(), Brightness.dark),
    ]) {
      test(name, () {
        final isLight = brightness == Brightness.light;
        final scheme = theme.colorScheme;
        // 바탕·글자·버튼·고른 칸은 색이 없는 회색 단계다.
        for (final (role, c) in [
          ('primary', scheme.primary),
          ('primaryContainer', scheme.primaryContainer),
          ('secondaryContainer', scheme.secondaryContainer),
          ('surface', scheme.surface),
          ('surfaceContainerLow', scheme.surfaceContainerLow),
          ('surfaceContainer', scheme.surfaceContainer),
          ('onSurface', scheme.onSurface),
          ('onSurfaceVariant', scheme.onSurfaceVariant),
          ('outlineVariant', scheme.outlineVariant),
          ('scaffold', theme.scaffoldBackgroundColor),
        ]) {
          expect(gray(c), isTrue, reason: '$role 는 회색이어야 한다: $c');
        }
        expect(
          scheme.primary,
          isLight ? const Color(0xFF111111) : const Color(0xFFF2F2F2),
        );
        // 에메랄드는 포인트(tertiary·AccentColors)에만.
        final accent = theme.extension<AccentColors>()!;
        expect(accent.accent, isLight ? AppTheme.seed : AppTheme.accentDark);
        expect(scheme.tertiary, accent.accent);
        expect(theme.progressIndicatorTheme.color, accent.accent);
        // 글자·버튼·포인트가 바탕과 갈린다.
        expect(contrast(scheme.onSurface, scheme.surface), greaterThan(15));
        expect(contrast(scheme.onPrimary, scheme.primary), greaterThan(15));
        expect(
          contrast(scheme.onSurfaceVariant, theme.scaffoldBackgroundColor),
          greaterThan(4.5),
        );
        expect(contrast(accent.onAccent, accent.accent), greaterThan(4.5));
        expect(
          contrast(accent.accent, theme.scaffoldBackgroundColor),
          greaterThan(3),
          reason: '지금 선·오늘 표시가 바탕 위에서 보인다',
        );
        // 코랄 전용 손질이 하나도 새지 않았다.
        expect(theme.cardTheme.elevation, 0);
        expect(theme.cardTheme.shadowColor, isNull);
        expect(theme.navigationBarTheme.elevation, 1);
        expect(theme.navigationBarTheme.iconTheme, isNull);
        expect(theme.outlinedButtonTheme.style?.side, isNull);
        expect(theme.dialogTheme.backgroundColor, isNull);
        expect(theme.bottomSheetTheme.backgroundColor, isNull);
        expect(
          theme.extension<MoneyColors>(),
          same(isLight ? MoneyColors.light : MoneyColors.dark),
        );
        // 고른 세그먼트는 검은 칸(다크는 흰 칸)에 반대색 글자.
        final seg = theme.segmentedButtonTheme.style!;
        expect(
          seg.backgroundColor!.resolve({WidgetState.selected}),
          scheme.primary,
        );
        expect(
          seg.foregroundColor!.resolve({WidgetState.selected}),
          scheme.onPrimary,
        );
      });
    }

    test('보상·코랄 팔레트의 포인트는 그 팔레트의 primary', () {
      for (final p in ThemePalette.values.where(
        (p) => p != ThemePalette.classic,
      )) {
        final t = AppTheme.light(palette: p);
        expect(
          t.extension<AccentColors>()!.accent,
          t.colorScheme.primary,
          reason: p.name,
        );
      }
    });
  });

  group('코랄·모카', () {
    const coral = ThemePalette.coralMocha;

    test('primary 는 지정값(설정 테스트·견본이 기대하는 색)', () {
      expect(
        AppTheme.light(palette: coral).colorScheme.primary,
        const Color(0xFFB4451F),
      );
      expect(
        AppTheme.dark(palette: coral).colorScheme.primary,
        const Color(0xFFFFB48C),
      );
    });

    test('코랄 전용 손질이 들어 있다', () {
      final light = AppTheme.light(palette: coral);
      final dark = AppTheme.dark(palette: coral);
      expect(light.cardTheme.elevation, 1);
      expect(dark.cardTheme.elevation, 0);
      expect(light.navigationBarTheme.elevation, 0);
      expect(light.navigationBarTheme.iconTheme, isNotNull);
      expect(light.dialogTheme.backgroundColor, light.colorScheme.surface);
      expect(
        dark.dialogTheme.backgroundColor,
        dark.colorScheme.surfaceContainerHigh,
      );
      expect(light.extension<MoneyColors>(), same(MoneyColors.coralLight));
      expect(dark.extension<MoneyColors>(), same(MoneyColors.coralDark));
    });

    for (final (name, theme) in [
      ('light', AppTheme.light(palette: coral)),
      ('dark', AppTheme.dark(palette: coral)),
    ]) {
      test('$name 색 역할 쌍 대비 4.5:1 이상 (WCAG AA 일반 글자)', () {
        final s = theme.colorScheme;
        final pairs = <String, (Color, Color)>{
          'onSurface / surface': (s.onSurface, s.surface),
          'onSurfaceVariant / surface': (s.onSurfaceVariant, s.surface),
          'onPrimary / primary': (s.onPrimary, s.primary),
          'onPrimaryContainer / primaryContainer': (
            s.onPrimaryContainer,
            s.primaryContainer,
          ),
          // 그 밖에 화면이 실제로 쓰는 쌍.
          'onSecondaryContainer / secondaryContainer': (
            s.onSecondaryContainer,
            s.secondaryContainer,
          ),
          'onTertiaryContainer / tertiaryContainer': (
            s.onTertiaryContainer,
            s.tertiaryContainer,
          ),
          'onError / error': (s.onError, s.error),
          'onErrorContainer / errorContainer': (
            s.onErrorContainer,
            s.errorContainer,
          ),
          'onInverseSurface / inverseSurface(스낵바)': (
            s.onInverseSurface,
            s.inverseSurface,
          ),
          'inversePrimary / inverseSurface(스낵바 버튼)': (
            s.inversePrimary,
            s.inverseSurface,
          ),
          'primary / surface(링크·강조 글자)': (s.primary, s.surface),
          'onSurface / scaffold': (s.onSurface, theme.scaffoldBackgroundColor),
          'onSurface / dialog': (
            s.onSurface,
            theme.dialogTheme.backgroundColor!,
          ),
        };
        final failures = <String>[];
        pairs.forEach((label, pair) {
          final (fg, bg) = pair;
          final r = _contrast(fg, bg);
          // ignore: avoid_print
          print(
            '[coral $name] ${label.padRight(44)} ${_hex(fg)} on ${_hex(bg)}  '
            '${r.toStringAsFixed(2)}:1  ${r >= 4.5 ? 'PASS' : 'FAIL'}',
          );
          if (r < 4.5) failures.add('$label = ${r.toStringAsFixed(2)}');
        });
        expect(failures, isEmpty, reason: '대비 4.5:1 미달');
      });
    }
  });

  test('같은 팔레트·밝기의 테마는 같은 값이다(다시 그릴 때 헛 테마 애니메이션 없음)', () {
    for (final palette in ThemePalette.values) {
      expect(
        AppTheme.light(palette: palette),
        AppTheme.light(palette: palette),
      );
      expect(AppTheme.dark(palette: palette), AppTheme.dark(palette: palette));
    }
    // 확장도 값으로 비교된다 — 새로 만든 것끼리도 같다.
    final scheme = AppTheme.light().colorScheme;
    expect(PaletteStyle.classic(scheme), PaletteStyle.classic(scheme));
    expect(
      PaletteStyle.classic(scheme).hashCode,
      PaletteStyle.classic(scheme).hashCode,
    );
    expect(
      PaletteStyle.coralMocha(scheme),
      isNot(PaletteStyle.classic(scheme)),
    );
  });

  test('Pretendard 는 M3 의 기본 굵기 500 까지 번들한다', () {
    // 500 이 없으면 버튼·탭·목록 라벨(M3 기본 w500)이 400 으로 그려진다.
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('assets/fonts/Pretendard-Medium.otf'));
    expect(
      RegExp(r'Pretendard-Medium\.otf\s*\n\s*weight:\s*500').hasMatch(pubspec),
      isTrue,
    );
    expect(File('assets/fonts/Pretendard-Medium.otf').existsSync(), isTrue);
  });
}
