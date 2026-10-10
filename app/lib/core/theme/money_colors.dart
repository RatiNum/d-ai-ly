import 'package:flutter/material.dart';

/// 가계부의 돈 색 — 수입·지출 틴트와 카테고리 팔레트를 한 곳에 둔다.
///
/// 예전에는 화면 파일(expenses_screen)과 파이 위젯(category_pie)에 hex 가 흩어져 있고,
/// 지출 달력·주간 막대는 colorScheme.error(오류 색)를 지출 색으로 빌려 썼다. 같은 '지출'이
/// 화면마다 다른 빨강이었다. 테마 확장으로 두면 라이트·다크가 한 쌍으로 묶이고, 대비
/// 검증(money_colors_test)도 한 곳에서 한다.
///
/// 색만으로 수입·지출을 가르지 않는다 — 금액에는 늘 부호(+/-)나 화살표 아이콘을 함께 쓴다.
@immutable
class MoneyColors extends ThemeExtension<MoneyColors> {
  const MoneyColors({
    required this.incomeBg,
    required this.incomeFg,
    required this.expenseBg,
    required this.expenseFg,
    required this.categories,
  });

  /// 수입 칩·버튼 배경과 그 위 글자·아이콘.
  final Color incomeBg;
  final Color incomeFg;

  /// 지출 칩·버튼 배경과 그 위 글자·아이콘. 지출 달력의 칸 농도와 주간 막대도 이 색이다.
  final Color expenseBg;
  final Color expenseFg;

  /// 카테고리 팔레트 — 색약 인접쌍 검증을 통과한 고정 순서(순환 금지). 마지막은 '기타'.
  final List<Color> categories;

  static const light = MoneyColors(
    incomeBg: Color(0xFFE3F4E6),
    incomeFg: Color(0xFF1B7A38),
    expenseBg: Color(0xFFFDE9E7),
    expenseFg: Color(0xFFB3261E),
    categories: [
      Color(0xFF2A78D6), // blue
      Color(0xFFEB6834), // orange
      Color(0xFF1BAF7A), // aqua
      Color(0xFFEDA100), // yellow
      Color(0xFFE87BA4), // magenta
      Color(0xFF008300), // green (기타 폴드 슬롯)
    ],
  );

  static const dark = MoneyColors(
    incomeBg: Color(0xFF223B2A),
    incomeFg: Color(0xFF8FD9A8),
    expenseBg: Color(0xFF43292B),
    expenseFg: Color(0xFFF2B8B5),
    categories: [
      Color(0xFF3987E5),
      Color(0xFFD95926),
      Color(0xFF199E70),
      Color(0xFFC98500),
      Color(0xFFD55181),
      Color(0xFF008300),
    ],
  );

  /// 테마에 확장이 없으면(테스트의 기본 테마 등) 밝기에 맞는 기본값.
  static MoneyColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<MoneyColors>() ??
        (theme.brightness == Brightness.dark ? dark : light);
  }

  @override
  MoneyColors copyWith({
    Color? incomeBg,
    Color? incomeFg,
    Color? expenseBg,
    Color? expenseFg,
    List<Color>? categories,
  }) => MoneyColors(
    incomeBg: incomeBg ?? this.incomeBg,
    incomeFg: incomeFg ?? this.incomeFg,
    expenseBg: expenseBg ?? this.expenseBg,
    expenseFg: expenseFg ?? this.expenseFg,
    categories: categories ?? this.categories,
  );

  @override
  MoneyColors lerp(MoneyColors? other, double t) {
    if (other == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return MoneyColors(
      incomeBg: c(incomeBg, other.incomeBg),
      incomeFg: c(incomeFg, other.incomeFg),
      expenseBg: c(expenseBg, other.expenseBg),
      expenseFg: c(expenseFg, other.expenseFg),
      categories: [
        for (var i = 0; i < categories.length; i++)
          i < other.categories.length
              ? c(categories[i], other.categories[i])
              : categories[i],
      ],
    );
  }
}
