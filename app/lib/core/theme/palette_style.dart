import 'package:flutter/foundation.dart' show listEquals;
import 'package:flutter/material.dart';

/// 팔레트마다 다른 '그림' 요소 — 색 역할(ColorScheme)만으로는 못 정하는 조리법.
///
/// 지금은 홈 히어로 카드의 그라데이션 하나다. 기본 팔레트는 primaryContainer 에서
/// 반투명 primaryContainer 로 흐려지는 옛 조리법 그대로이고, 코랄·모카는 '해 뜨는
/// 하늘'(복숭아빛 코랄 → 꿀빛)이다. 테마에 이 확장이 없으면(테스트의 기본 테마 등)
/// [PaletteStyle.of] 가 기본 조리법을 돌려준다.
@immutable
class PaletteStyle extends ThemeExtension<PaletteStyle> {
  const PaletteStyle({
    required this.heroGradientColors,
    this.heroGradientStops,
  });

  /// 히어로 카드 그라데이션 색(좌상단 → 우하단).
  final List<Color> heroGradientColors;

  /// 색마다의 위치. null 이면 고르게 나눈다(LinearGradient 기본).
  final List<double>? heroGradientStops;

  /// 기본 팔레트: primaryContainer → (primaryContainer·tertiaryContainer 45%) →
  /// 반투명 primaryContainer. 팔레트를 더하기 전의 조리법과 같다.
  factory PaletteStyle.classic(ColorScheme scheme) => PaletteStyle(
    heroGradientColors: [
      scheme.primaryContainer,
      Color.lerp(scheme.primaryContainer, scheme.tertiaryContainer, 0.45)!,
      scheme.primaryContainer.withValues(alpha: 0.55),
    ],
  );

  /// 흑백 기본 팔레트: 그라데이션 없이 옅은 회색 한 장(테두리가 경계를 낸다, 11-26).
  factory PaletteStyle.mono(ColorScheme scheme) => PaletteStyle(
    heroGradientColors: [scheme.surfaceContainer, scheme.surfaceContainer],
  );

  /// 코랄·모카: 좌상단 복숭아빛 코랄(primaryContainer)에서 우하단 꿀빛
  /// (tertiaryContainer)으로 번진다. 세 색 모두 테마 역할에서 나오므로 다크에서는 잉걸불
  /// 같은 갈색 그라데이션이 된다. 시작 색은 바탕(surface) 쪽으로 12% 옮긴다 — 디자인
  /// 초안처럼 primary 쪽으로 짙게 하면 그 위 날짜 줄(onPrimaryContainer 75%)이 다크에서
  /// 3.8:1 까지 떨어졌다. 지금은 라이트 4.8, 다크 4.9:1.
  factory PaletteStyle.coralMocha(ColorScheme scheme) => PaletteStyle(
    heroGradientStops: const [0, 0.5, 1],
    heroGradientColors: [
      Color.lerp(scheme.primaryContainer, scheme.surface, 0.12)!,
      Color.lerp(scheme.primaryContainer, scheme.tertiaryContainer, 0.5)!,
      scheme.tertiaryContainer,
    ],
  );

  // 값이 같으면 같은 확장이다. 없으면 ThemeData 가 매번 새것으로 보여 테마가 바뀔
  // 때마다(앱 다시 그리기) 아무 변화 없는 200ms 테마 애니메이션이 돌았다.
  @override
  bool operator ==(Object other) =>
      other is PaletteStyle &&
      listEquals(other.heroGradientColors, heroGradientColors) &&
      listEquals(other.heroGradientStops, heroGradientStops);

  @override
  int get hashCode => Object.hash(
    Object.hashAll(heroGradientColors),
    heroGradientStops == null ? null : Object.hashAll(heroGradientStops!),
  );

  /// 테마에 확장이 없으면 그 테마의 색 역할로 만든 기본 조리법.
  static PaletteStyle of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<PaletteStyle>() ??
        PaletteStyle.classic(theme.colorScheme);
  }

  @override
  PaletteStyle copyWith({
    List<Color>? heroGradientColors,
    List<double>? heroGradientStops,
  }) => PaletteStyle(
    heroGradientColors: heroGradientColors ?? this.heroGradientColors,
    heroGradientStops: heroGradientStops ?? this.heroGradientStops,
  );

  /// 팔레트 전환 애니메이션용. 색 수가 같을 때만 색을 섞고, 위치(stops)는 둘 다 있고
  /// 길이가 같을 때만 섞는다 — 아니면 절반 지점에서 바꾼다.
  @override
  PaletteStyle lerp(PaletteStyle? other, double t) {
    if (other == null) return this;
    final a = heroGradientColors;
    final b = other.heroGradientColors;
    final colors = a.length == b.length
        ? [for (var i = 0; i < a.length; i++) Color.lerp(a[i], b[i], t)!]
        : (t < 0.5 ? a : b);
    final sa = heroGradientStops;
    final sb = other.heroGradientStops;
    final stops = sa != null && sb != null && sa.length == sb.length
        ? [for (var i = 0; i < sa.length; i++) sa[i] + (sb[i] - sa[i]) * t]
        : (t < 0.5 ? sa : sb);
    return PaletteStyle(heroGradientColors: colors, heroGradientStops: stops);
  }
}
