import '../utils/date_keys.dart';
import 'korean_datetime.dart';

/// 이미 쓴 돈을 말하는 조각인가('점심값 9천원 썼어', '택시비 나왔어').
final _pastSpend = RegExp(r'썼|샀|냈|결제했|나갔|나왔|나옴|긁었|먹었|마셨|지출했|계산했');

/// 지출 날짜 바로잡기 — 조각에 날짜 말이 없고 이미 쓴 돈인데 날짜가 미래면 오늘로.
///
/// "내일 오후 3시 치과 예약하고 점심값 9천원 썼어"에서 문장의 날짜 말('내일')이 하나라
/// 지출까지 내일로 들어갔다(10-06 전시 리허설 결함 1). 서버 응답 보정, 기기 모델의 조각
/// 날짜 물려받기, 규칙 파서가 같은 규칙을 쓴다. 날짜 말이 조각에 직접 있으면('내일 낼
/// 회비 3만원') 건드리지 않는다. 단 연도 없는 '3월 5일'은 날짜 규칙이 지난 날을 내년으로
/// 넘긴 것이므로, 이미 쓴 돈이면 지난 그 날(한 해 전)로 되돌린다.
String? clampPastSpendDate(String? date, String segment, DateTime now) {
  if (date == null) return null;
  if (!_pastSpend.hasMatch(segment)) return date;
  final today = ymd(now);
  if (date.compareTo(today) <= 0) return date;
  if (countKoreanDateExprs(segment) == 0) return today;
  final p = date.split('-').map(int.tryParse).toList();
  if (_monthDate.hasMatch(segment) &&
      !RegExp(r'\d{4}\s*년').hasMatch(segment) &&
      p.length == 3 &&
      !p.contains(null)) {
    final back = ymd(DateTime(p[0]! - 1, p[1]!, p[2]!));
    if (back.compareTo(today) <= 0) return back;
  }
  return date;
}

final _monthDate = RegExp(r'\d{1,2}\s*월\s*\d{1,2}\s*일');
