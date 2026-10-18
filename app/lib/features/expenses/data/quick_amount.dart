/// 간편 입력 숫자판의 금액 계산 — 원 단위 정수만 다룬다.
abstract final class QuickAmount {
  /// 입력할 수 있는 가장 큰 금액(99억 9999만 9999원).
  static const max = 9999999999;

  /// 숫자 [digits]('0'~'9' 또는 '00')를 끝에 붙인다. 넘치면 그대로 둔다.
  static int type(int amount, String digits) {
    var next = amount;
    for (final unit in digits.codeUnits) {
      final d = unit - 0x30;
      if (d < 0 || d > 9) return amount;
      next = next * 10 + d;
      if (next > max) return amount;
    }
    return next;
  }

  /// 끝자리 하나를 지운다.
  static int backspace(int amount) => amount ~/ 10;

  /// 금액 버튼 — 더하되 [max] 를 넘지 않는다.
  static int add(int amount, int step) {
    final next = amount + step;
    return next > max ? max : next;
  }
}
