import 'package:flutter/material.dart';

/// 포인트 색 — 로고, 오늘 날짜, 지금 시각 선, 진행 막대, 끝낸 할 일 표시처럼 눈이 먼저 가야
/// 하는 작은 자리에만 쓴다(2026-11-26, 흑백 바탕 + 에메랄드 포인트).
///
/// 기본 팔레트는 바탕·글자·버튼이 흑백이라 primary 가 검정이다. 그래서 포인트는 primary 와
/// 따로 둔다. 다른 팔레트(보상 색·코랄)는 그 팔레트의 primary 가 포인트다.
@immutable
class AccentColors extends ThemeExtension<AccentColors> {
  const AccentColors({
    required this.accent,
    required this.onAccent,
    required this.accentSoft,
  });

  /// 그 색 위의 글자·아이콘 색.
  final Color accent;
  final Color onAccent;

  /// 옅은 바탕(오늘 칸·고른 칸처럼 넓은 자리).
  final Color accentSoft;

  factory AccentColors.fromScheme(ColorScheme s) => AccentColors(
    accent: s.primary,
    onAccent: s.onPrimary,
    accentSoft: s.primaryContainer,
  );

  /// 테마에 없으면 그 테마의 primary.
  static AccentColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<AccentColors>() ??
        AccentColors.fromScheme(theme.colorScheme);
  }

  @override
  AccentColors copyWith({Color? accent, Color? onAccent, Color? accentSoft}) =>
      AccentColors(
        accent: accent ?? this.accent,
        onAccent: onAccent ?? this.onAccent,
        accentSoft: accentSoft ?? this.accentSoft,
      );

  @override
  AccentColors lerp(ThemeExtension<AccentColors>? other, double t) {
    if (other is! AccentColors) return this;
    return AccentColors(
      accent: Color.lerp(accent, other.accent, t)!,
      onAccent: Color.lerp(onAccent, other.onAccent, t)!,
      accentSoft: Color.lerp(accentSoft, other.accentSoft, t)!,
    );
  }

  // 값이 같으면 같은 확장이다(PaletteStyle 과 같은 이유 — 헛 테마 애니메이션 방지).
  @override
  bool operator ==(Object other) =>
      other is AccentColors &&
      other.accent == accent &&
      other.onAccent == onAccent &&
      other.accentSoft == accentSoft;

  @override
  int get hashCode => Object.hash(accent, onAccent, accentSoft);
}
