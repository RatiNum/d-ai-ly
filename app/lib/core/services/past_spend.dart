import '../utils/date_keys.dart';
import 'korean_datetime.dart';

/// 이미 쓴 돈을 말하는 조각인가('점심값 9천원 썼어', '택시비 나왔어').
final _pastSpend = RegExp(r'썼|샀|냈|결제했|나갔|나왔|나옴|긁었|먹었|마셨|지출했|계산했');

/// 지출 날짜 바로잡기 — 조각에 날짜 말이 없고 이미 쓴 돈인데 날짜가 미래면 오늘로.
///
/// "내일 오후 3시 치과 예약하고 점심값 9천원 썼어"에서 문장의 날짜 말('내일')이 하나라
/// 지출까지 내일로 들어갔다(10-06 전시 리허설 결함 1). 서버 응답 보정, 기기 모델의 조각
/// 날짜 물려받기, 규칙 파서가 같은 규칙을 쓴다. 날짜 말이 조각에 직접 있으면('내일 낼
/// 회비 3만원') 건드리지 않는다.
String? clampPastSpendDate(String? date, String segment, DateTime now) {
  if (date == null) return null;
  if (countKoreanDateExprs(segment) > 0) return date;
  if (!_pastSpend.hasMatch(segment)) return date;
  final today = ymd(now);
  return date.compareTo(today) > 0 ? today : date;
}
