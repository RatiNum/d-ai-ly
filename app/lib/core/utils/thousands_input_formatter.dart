import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

/// 금액 입력을 실시간 천단위 콤마로 표시하는 포맷터.
/// 저장 시에는 replaceAll(',', '') 후 파싱한다(호출부 책임).
class ThousandsInputFormatter extends TextInputFormatter {
  /// 그룹 구분자가 콤마로 고정되도록 ko 로케일 고정 — 파싱 시 콤마 제거와 짝.
  static final NumberFormat _fmt = NumberFormat.decimalPattern('ko');

  /// 콤마 포함 표기 생성(퀵칩 가산·수정 다이얼로그 초기값과 표기 공유).
  static String format(num n) => _fmt.format(n);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    var digits = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.isEmpty) return const TextEditingValue();
    // int 파싱 한계·비현실적 금액 방지 상한(조 단위까지만 허용).
    if (digits.length > 13) digits = digits.substring(0, 13);
    final formatted = _fmt.format(int.parse(digits));
    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: formatted.length),
    );
  }
}
