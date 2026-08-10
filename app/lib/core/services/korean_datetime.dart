/// 한국어 날짜·시각 표현의 결정적 파싱 헬퍼.
///
/// 규칙 파서와 FunctionGemma 후보정이 공용으로 사용한다 — 날짜 산술은
/// LLM(특히 270M 온디바이스)이 틀리기 쉬운 영역이라 코드로 계산한다.
library;

String _ymd(DateTime d) => d.toIso8601String().substring(0, 10);

/// '오늘/내일/모레/어제/그저께/N월 N일' → YYYY-MM-DD. 표현이 없으면 null.
String? extractKoreanDate(String text, {DateTime? now}) {
  final base = now ?? DateTime.now();
  if (text.contains('오늘')) return _ymd(base);
  if (text.contains('내일')) return _ymd(base.add(const Duration(days: 1)));
  if (text.contains('모레')) return _ymd(base.add(const Duration(days: 2)));
  if (text.contains('그저께') || text.contains('그제')) {
    return _ymd(base.subtract(const Duration(days: 2)));
  }
  if (text.contains('어제')) return _ymd(base.subtract(const Duration(days: 1)));
  final md = RegExp(r'(\d{1,2})\s*월\s*(\d{1,2})\s*일').firstMatch(text);
  if (md != null) {
    final month = int.parse(md.group(1)!);
    final day = int.parse(md.group(2)!);
    var d = DateTime(base.year, month, day);
    if (d.isBefore(DateTime(base.year, base.month, base.day))) {
      d = DateTime(base.year + 1, month, day); // 지난 날짜면 내년으로
    }
    return _ymd(d);
  }
  return null;
}

/// '오후 3시' '7시 반' '아침 8시 30분' → HH:MM. 표현이 없으면 null.
String? extractKoreanTime(String text) {
  final m = RegExp(
    r'(오전|오후|아침|저녁|밤|낮)?\s*(\d{1,2})\s*시\s*(반|(\d{1,2})\s*분)?',
  ).firstMatch(text);
  if (m == null) return null;
  var hour = int.parse(m.group(2)!);
  final meridiem = m.group(1);
  if ((meridiem == '오후' || meridiem == '저녁' || meridiem == '밤') && hour < 12) {
    hour += 12;
  }
  if (hour > 23) return null;
  var minute = 0;
  if (m.group(3) == '반') {
    minute = 30;
  } else if (m.group(4) != null) {
    minute = int.parse(m.group(4)!);
  }
  return '${hour.toString().padLeft(2, '0')}:'
      '${minute.toString().padLeft(2, '0')}';
}
