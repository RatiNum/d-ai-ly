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
    this.categoryLabels,
  });

  /// 수입 칩·버튼 배경과 그 위 글자·아이콘.
  final Color incomeBg;
  final Color incomeFg;

  /// 지출 칩·버튼 배경과 그 위 글자·아이콘. 지출 달력의 칸 농도와 주간 막대도 이 색이다.
  final Color expenseBg;
  final Color expenseFg;

  /// 카테고리 팔레트 — 색약 인접쌍 검증을 통과한 고정 순서(순환 금지). 마지막은 '기타'.
  final List<Color> categories;

  /// 파이 조각 위 % 글자색(조각 순서대로). 없으면 모두 흰색. 조각마다 흰색과 먹색 중
  /// 굵은 작은 글자 기준 4.5:1 을 넘는 쪽을 쓴다(money_colors_test 가 잰다).
  final List<Color>? categoryLabels;

  /// [i]번째 조각 위 글자색.
  Color labelOn(int i) {
    final labels = categoryLabels;
    return labels != null && i < labels.length ? labels[i] : Colors.white;
  }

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
    // 흰 글자는 초록에서만 4.5:1 을 넘는다(파랑 4.4, 노랑 2.2) — 나머지는 검정.
    // 파랑은 먹색(onSurface)으로도 4:1 이 안 돼 순검정이다.
    categoryLabels: [
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFFFFFFFF),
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
    // 다크 조각 위 흰 글자는 3.1~3.9:1 이었다 — 초록('기타')만 흰색.
    categoryLabels: [
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFF000000),
      Color(0xFFFFFFFF),
    ],
  );

  // '코랄·모카' 팔레트에 맞춘 값. 수입은 깊은 세이지 그린(올리브는 적록색약에서 녹빛
  // 지출과 같아 보여 청록 쪽으로), 지출은 벽돌·녹빛 — 코랄 primary 보다 어둡고 갈색이
  // 돈다. 카테고리는 코랄 → 청록 → 꿀 → 자두 → 올리브 → 코코아('기타') 순. 청록은
  // 디자인 초안(#2E8B88·#3FA9A5)이 채도가 낮아 회색빛이 돌아 한 단계 또렷하게 올렸다
  // (Lab 채도 28→31·32→34, 인접쌍 ΔE 는 그대로). 인접쌍은 적록·청황 색각(Machado 2009
  // 모의) 모두에서 ΔE76 ≥ 20 — money_colors_test 가 잰다. '기타' 코코아는 일부러 탁하다.
  static const coralLight = MoneyColors(
    incomeBg: Color(0xFFD9EEE2),
    incomeFg: Color(0xFF2B6E55),
    expenseBg: Color(0xFFFDE2DA),
    expenseFg: Color(0xFFA43A1F),
    categories: [
      Color(0xFFD9704A), // coral
      Color(0xFF1F8F8A), // teal
      Color(0xFFE0A52B), // honey
      Color(0xFF9C4E7C), // plum
      Color(0xFF6E9B3A), // olive
      Color(0xFF6B4A3C), // cocoa (기타 폴드 슬롯)
    ],
    // 먹색(onSurface)·흰색 중 대비가 큰 쪽: 4.9 · 4.6 · 7.3 · 5.5 · 4.9 · 7.9 : 1.
    // 청록은 먹색이 4.1 이라 한 단계 짙은 숯색이다.
    categoryLabels: [
      Color(0xFF2B1F19),
      Color(0xFF1C1512),
      Color(0xFF2B1F19),
      Color(0xFFFFFFFF),
      Color(0xFF2B1F19),
      Color(0xFFFFFFFF),
    ],
  );

  static const coralDark = MoneyColors(
    incomeBg: Color(0xFF27392C),
    incomeFg: Color(0xFF9ED6AE),
    expenseBg: Color(0xFF482923),
    expenseFg: Color(0xFFEF8C76),
    categories: [
      Color(0xFFE3835C),
      Color(0xFF35ADA8),
      Color(0xFFE8B347),
      Color(0xFFC06AA0),
      Color(0xFF8DB553),
      Color(0xFF8C6A5A),
    ],
    // 다크 조각은 밝아 흰 글자가 1.9~2.7:1 로 흐렸다 — 숯색으로 6.6 · 6.6 · 9.4 · 5.0 · 7.6, '기타'만 흰색 4.9.
    categoryLabels: [
      Color(0xFF1C1512),
      Color(0xFF1C1512),
      Color(0xFF1C1512),
      Color(0xFF1C1512),
      Color(0xFF1C1512),
      Color(0xFFFFFFFF),
    ],
  );

  /// 테마에 확장이 없으면(테스트의 기본 테마 등) 밝기에 맞는 기본 팔레트 값.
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
    List<Color>? categoryLabels,
  }) => MoneyColors(
    incomeBg: incomeBg ?? this.incomeBg,
    incomeFg: incomeFg ?? this.incomeFg,
    expenseBg: expenseBg ?? this.expenseBg,
    expenseFg: expenseFg ?? this.expenseFg,
    categories: categories ?? this.categories,
    categoryLabels: categoryLabels ?? this.categoryLabels,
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
      categoryLabels: categoryLabels == null && other.categoryLabels == null
          ? null
          : [
              for (var i = 0; i < categories.length; i++)
                c(labelOn(i), other.labelOn(i)),
            ],
    );
  }
}
