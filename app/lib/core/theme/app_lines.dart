import 'package:flutter/material.dart';

/// 테두리 선 색 — 화면 코드에는 색을 직접 섞지 말고 이 이름을 쓴다(2026-11-26).
///
/// M3 의 outlineVariant 는 흰 카드 위에서 거의 보이지 않아, 머리줄·카드·칩의 경계가
/// 흐리다는 지적을 받았다. outlineVariant 에서 outline 쪽으로 조금 옮겨 1pt 선이
/// 라이트·다크 모두에서 또렷하게 보이게 한다. 팔레트(보상 색)를 바꾸면 선도 그 색을 따른다.
abstract final class AppLines {
  /// 카드·칩·목록 칸의 테두리.
  static Color soft(ColorScheme s) =>
      Color.lerp(s.outlineVariant, s.outline, 0.22)!;

  /// 머리줄 아래·탭바 위처럼 화면을 나누는 경계.
  static Color strong(ColorScheme s) =>
      Color.lerp(s.outlineVariant, s.outline, 0.45)!;

  /// 색이 있는 칸(제안 카드·강조 칩)의 테두리 — 그 칸의 글자색을 옅게 쓴다.
  static Color tinted(Color onColor) => onColor.withValues(alpha: 0.28);
}
