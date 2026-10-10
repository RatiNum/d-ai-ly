import 'package:flutter/painting.dart';

/// 모양·글자 크기 토큰 — 화면 코드에는 숫자 대신 이 이름을 쓴다.
///
/// 정리 전에는 모서리 반경이 16가지(2·3·4·5·6·8·10·12·13·16·18·22·24·26.6·28·999),
/// 직접 적은 글자 크기가 14가지였다. 여름(08-06)에 정한 통일 수치(카드·버튼 radius 12)가
/// 화면을 더하면서 흩어진 것이다. 가까운 단계로 모았다.
abstract final class AppRadius {
  /// 진행 막대·작은 칩·막대그래프 끝.
  static const double xs = 4;

  /// 달력 칸·일정 블록·마감 칩.
  static const double sm = 8;

  /// 버튼·입력칸·칩·아이콘 타일·스낵바.
  static const double md = 12;

  /// 카드.
  static const double lg = 18;

  /// 큰 히어로 카드.
  static const double xl = 24;

  /// 양끝이 둥근 알약(입력바·예산 막대). 높이의 절반으로 잘린다.
  static const double full = 999;
}

/// 글자 크기는 테마의 textTheme 역할(labelSmall 11 · bodySmall 12 · bodyMedium 14 ·
/// titleMedium 16 · headlineSmall 24 · headlineMedium 28)을 쓴다. 역할에 없는 크기는
/// 여기 하나뿐이다.
abstract final class AppType {
  /// 칸이 고정된 촘촘한 격자(지출 달력 칸 금액·주간 격자 시각)에서만.
  static const double micro = 10;

  /// 역할의 크기(와 자간 0)만 가져온 글자 모양. 색·굵기·줄 높이는 그대로 물려받는다 —
  /// 역할 스타일을 통째로 쓰면 그 색이 버튼·칩·목록이 정해 둔 글자색을 덮는다.
  ///
  /// `AppType.size(Theme.of(context).textTheme.bodySmall).copyWith(fontWeight: …)`
  static TextStyle size(TextStyle? role) =>
      TextStyle(fontSize: role?.fontSize, letterSpacing: role?.letterSpacing);
}
