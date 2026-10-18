import 'package:flutter/material.dart';

import '../../../core/utils/category.dart';

/// 간편 입력의 종류 — 지출 또는 수입.
enum QuickMoneyKind { expense, income }

/// 분류 편집 화면에서 분류를 묶는 이름(표시 문구는 l10n 이 맡는다).
enum QuickGroup {
  food,
  transport,
  shopping,
  home,
  health,
  leisure,
  education,
  relations,
  work,
  gifts,
  finance,
  other,
}

/// 분류별 금액 버튼(원). 네 개가 한 줄에 놓인다.
abstract final class QuickSteps {
  static const small = [100, 500, 1000, 5000];
  static const meal = [500, 1000, 5000, 10000];
  static const transit = [100, 1000, 5000, 10000];
  static const mid = [1000, 5000, 10000, 50000];
  static const bills = [1000, 10000, 50000, 100000];
  static const big = [10000, 50000, 100000, 500000];
  static const rent = [10000, 100000, 500000, 1000000];
  static const salary = [10000, 100000, 500000, 1000000];
  static const tiny = [10, 100, 1000, 10000];

  // 한 분류만 쓰는 묶음.
  static const subscription = [100, 1000, 5000, 10000];
  static const occasion = [10000, 50000, 100000, 500000];
  static const partTime = [1000, 10000, 50000, 100000];
  static const market = [100, 1000, 10000, 100000];
}

/// 간편 입력 분류 하나.
///
/// [id] 는 설정에 저장하는 열쇠(바꾸지 않는다), [name] 은 DB 에 저장하는 분류 이름이다.
/// 미분류(기타)는 [name] 이 null — DB 에도 NULL 로 들어가고 화면은 l10n 의
/// '기타'로 보인다(normalizeCategory 와 같은 규칙).
@immutable
class QuickCategory {
  const QuickCategory(this.id, this.name, this.icon, this.steps, this.group);

  final String id;
  final String? name;
  final IconData icon;
  final List<int> steps;
  final QuickGroup group;

  bool get isOther => name == null;
}

const _other = 'other';

/// 지출 분류 전체(분류 편집 화면의 순서 그대로).
const expenseCatalog = <QuickCategory>[
  QuickCategory(
    'meal',
    '식비',
    Icons.restaurant_rounded,
    QuickSteps.meal,
    QuickGroup.food,
  ),
  QuickCategory(
    'cafe',
    '카페',
    Icons.local_cafe_rounded,
    QuickSteps.small,
    QuickGroup.food,
  ),
  QuickCategory(
    'snack',
    '간식',
    Icons.icecream_rounded,
    QuickSteps.small,
    QuickGroup.food,
  ),
  QuickCategory(
    'delivery',
    '배달',
    Icons.delivery_dining_rounded,
    QuickSteps.meal,
    QuickGroup.food,
  ),
  QuickCategory(
    'convenience',
    '편의점',
    Icons.local_convenience_store_rounded,
    QuickSteps.small,
    QuickGroup.food,
  ),
  QuickCategory(
    'grocery',
    '장보기',
    Icons.shopping_cart_rounded,
    QuickSteps.mid,
    QuickGroup.food,
  ),
  QuickCategory(
    'drinks',
    '술·유흥',
    Icons.local_bar_rounded,
    QuickSteps.mid,
    QuickGroup.food,
  ),
  QuickCategory(
    'transit',
    '교통',
    Icons.directions_bus_rounded,
    QuickSteps.transit,
    QuickGroup.transport,
  ),
  QuickCategory(
    'taxi',
    '택시',
    Icons.local_taxi_rounded,
    QuickSteps.transit,
    QuickGroup.transport,
  ),
  QuickCategory(
    'fuel',
    '주유',
    Icons.local_gas_station_rounded,
    QuickSteps.bills,
    QuickGroup.transport,
  ),
  QuickCategory(
    'car',
    '자동차',
    Icons.directions_car_rounded,
    QuickSteps.bills,
    QuickGroup.transport,
  ),
  QuickCategory(
    'shopping',
    '쇼핑',
    Icons.shopping_bag_rounded,
    QuickSteps.big,
    QuickGroup.shopping,
  ),
  QuickCategory(
    'beauty',
    '뷰티',
    Icons.spa_rounded,
    QuickSteps.mid,
    QuickGroup.shopping,
  ),
  QuickCategory(
    'electronics',
    '전자기기',
    Icons.devices_rounded,
    QuickSteps.big,
    QuickGroup.shopping,
  ),
  QuickCategory(
    'household',
    '생활용품',
    Icons.cleaning_services_rounded,
    QuickSteps.mid,
    QuickGroup.shopping,
  ),
  QuickCategory(
    'rent',
    '월세',
    Icons.home_rounded,
    QuickSteps.rent,
    QuickGroup.home,
  ),
  QuickCategory(
    'utilities',
    '공과금',
    Icons.receipt_long_rounded,
    QuickSteps.bills,
    QuickGroup.home,
  ),
  QuickCategory(
    'phone',
    '통신비',
    Icons.smartphone_rounded,
    QuickSteps.bills,
    QuickGroup.home,
  ),
  QuickCategory(
    'subscription',
    '구독',
    Icons.subscriptions_rounded,
    QuickSteps.subscription,
    QuickGroup.home,
  ),
  QuickCategory(
    'medical',
    '의료',
    Icons.local_hospital_rounded,
    QuickSteps.mid,
    QuickGroup.health,
  ),
  QuickCategory(
    'pharmacy',
    '약국',
    Icons.medication_rounded,
    QuickSteps.small,
    QuickGroup.health,
  ),
  QuickCategory(
    'fitness',
    '운동',
    Icons.fitness_center_rounded,
    QuickSteps.mid,
    QuickGroup.health,
  ),
  QuickCategory(
    'culture',
    '문화',
    Icons.movie_rounded,
    QuickSteps.mid,
    QuickGroup.leisure,
  ),
  QuickCategory(
    'travel',
    '여행',
    Icons.flight_rounded,
    QuickSteps.big,
    QuickGroup.leisure,
  ),
  QuickCategory(
    'hobby',
    '취미',
    Icons.palette_rounded,
    QuickSteps.mid,
    QuickGroup.leisure,
  ),
  QuickCategory(
    'games',
    '게임',
    Icons.sports_esports_rounded,
    QuickSteps.mid,
    QuickGroup.leisure,
  ),
  QuickCategory(
    'education',
    '교육',
    Icons.school_rounded,
    QuickSteps.bills,
    QuickGroup.education,
  ),
  QuickCategory(
    'books',
    '도서',
    Icons.menu_book_rounded,
    QuickSteps.mid,
    QuickGroup.education,
  ),
  QuickCategory(
    'occasions',
    '경조사',
    Icons.celebration_rounded,
    QuickSteps.occasion,
    QuickGroup.relations,
  ),
  QuickCategory(
    'gifts',
    '선물',
    Icons.card_giftcard_rounded,
    QuickSteps.mid,
    QuickGroup.relations,
  ),
  QuickCategory(
    'dating',
    '데이트',
    Icons.favorite_rounded,
    QuickSteps.mid,
    QuickGroup.relations,
  ),
  QuickCategory(
    'pets',
    '반려동물',
    Icons.pets_rounded,
    QuickSteps.mid,
    QuickGroup.other,
  ),
  QuickCategory(
    'insurance',
    '보험',
    Icons.health_and_safety_rounded,
    QuickSteps.bills,
    QuickGroup.other,
  ),
  QuickCategory(
    'tax',
    '세금',
    Icons.account_balance_rounded,
    QuickSteps.bills,
    QuickGroup.other,
  ),
  QuickCategory(
    'donation',
    '기부',
    Icons.volunteer_activism_rounded,
    QuickSteps.mid,
    QuickGroup.other,
  ),
  QuickCategory(
    _other,
    null,
    Icons.more_horiz_rounded,
    QuickSteps.mid,
    QuickGroup.other,
  ),
];

/// 수입 분류 전체.
const incomeCatalog = <QuickCategory>[
  QuickCategory(
    'salary',
    salaryCategory,
    Icons.payments_rounded,
    QuickSteps.salary,
    QuickGroup.work,
  ),
  QuickCategory(
    'bonus',
    '상여금',
    Icons.emoji_events_rounded,
    QuickSteps.salary,
    QuickGroup.work,
  ),
  QuickCategory(
    'parttime',
    '알바',
    Icons.work_rounded,
    QuickSteps.partTime,
    QuickGroup.work,
  ),
  QuickCategory(
    'allowance',
    '용돈',
    Icons.savings_rounded,
    QuickSteps.mid,
    QuickGroup.gifts,
  ),
  QuickCategory(
    'giftmoney',
    '축하금',
    Icons.redeem_rounded,
    QuickSteps.occasion,
    QuickGroup.gifts,
  ),
  QuickCategory(
    'scholarship',
    '장학금',
    Icons.school_rounded,
    QuickSteps.salary,
    QuickGroup.gifts,
  ),
  QuickCategory(
    'investment',
    '투자',
    Icons.trending_up_rounded,
    QuickSteps.market,
    QuickGroup.finance,
  ),
  QuickCategory(
    'interest',
    '이자',
    Icons.percent_rounded,
    QuickSteps.tiny,
    QuickGroup.finance,
  ),
  QuickCategory(
    'dividend',
    '배당',
    Icons.pie_chart_rounded,
    QuickSteps.market,
    QuickGroup.finance,
  ),
  QuickCategory(
    'sidejob',
    '부수입',
    Icons.add_business_rounded,
    QuickSteps.partTime,
    QuickGroup.other,
  ),
  QuickCategory(
    'refund',
    '환급',
    Icons.currency_exchange_rounded,
    QuickSteps.bills,
    QuickGroup.other,
  ),
  QuickCategory(
    'resale',
    '중고판매',
    Icons.sell_rounded,
    QuickSteps.mid,
    QuickGroup.other,
  ),
  QuickCategory(
    _other,
    null,
    Icons.more_horiz_rounded,
    QuickSteps.bills,
    QuickGroup.other,
  ),
];

/// 처음 보이는 분류(순서 그대로). 한 줄 4칸에 딱 맞게 12개씩.
const defaultExpenseIds = [
  'meal',
  'cafe',
  'snack',
  'delivery',
  'convenience',
  'grocery',
  'transit',
  'shopping',
  'household',
  'culture',
  'medical',
  _other,
];

const defaultIncomeIds = [
  'salary',
  'bonus',
  'parttime',
  'allowance',
  'sidejob',
  'investment',
  'interest',
  'refund',
  'resale',
  'giftmoney',
  'scholarship',
  _other,
];

List<QuickCategory> catalogFor(QuickMoneyKind kind) =>
    kind == QuickMoneyKind.expense ? expenseCatalog : incomeCatalog;

List<String> defaultIdsFor(QuickMoneyKind kind) =>
    kind == QuickMoneyKind.expense ? defaultExpenseIds : defaultIncomeIds;

QuickCategory? quickCategoryById(QuickMoneyKind kind, String id) {
  for (final c in catalogFor(kind)) {
    if (c.id == id) return c;
  }
  return null;
}

/// 저장된 열쇠 목록을 분류로 바꾼다. 모르는 열쇠(다음 버전이 더한 분류 등)와 겹친
/// 열쇠는 건너뛰고, 남는 것이 없거나 저장한 적이 없으면 기본 목록이다.
List<QuickCategory> resolveVisible(QuickMoneyKind kind, List<String>? saved) {
  final out = <QuickCategory>[];
  final seen = <String>{};
  for (final id in saved ?? const <String>[]) {
    final c = quickCategoryById(kind, id);
    if (c != null && seen.add(id)) out.add(c);
  }
  if (out.isNotEmpty) return out;
  return [for (final id in defaultIdsFor(kind)) quickCategoryById(kind, id)!];
}

/// DB 의 분류 이름에 맞는 간편 입력 아이콘(지출·수입 목록이 같은 그림을 쓰게). 없으면 null.
IconData? quickIconForName(String? name, {required QuickMoneyKind kind}) {
  if (name == null) return null;
  for (final c in catalogFor(kind)) {
    if (c.name == name) return c.icon;
  }
  return null;
}

/// 금액 버튼 글자. 한국어는 '+1천'·'+5만'·'+100만', 그 밖에는 '+1k'·'+1M'(폼의
/// '+10만'·'+10k' 칩과 같은 표기).
String quickStepLabel(int step, {required bool korean}) {
  if (korean) {
    if (step >= 10000 && step % 10000 == 0) return '+${step ~/ 10000}만';
    if (step >= 1000 && step % 1000 == 0) return '+${step ~/ 1000}천';
    return '+$step';
  }
  if (step >= 1000000 && step % 1000000 == 0) return '+${step ~/ 1000000}M';
  if (step >= 1000 && step % 1000 == 0) return '+${step ~/ 1000}k';
  return '+$step';
}
