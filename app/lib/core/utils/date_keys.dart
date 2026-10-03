/// DB·프로바이더 키로 쓰는 날짜 문자열 생성기.
///
/// 같은 포맷이 5가지 이름·2가지 구현(substring/padLeft)으로 흩어져 있어
/// 한곳으로 모은다. 로컬 DateTime 기준이라 substring 방식과 결과가 같고,
/// padLeft 는 UTC 여부·연도 자릿수에 흔들리지 않아 이쪽으로 통일한다.
library;

/// 'YYYY-MM-DD'.
String ymd(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

/// 'YYYY-MM'.
String ym(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}';

/// 오늘 'YYYY-MM-DD'.
String todayYmd() => ymd(DateTime.now());

/// 이번 달 'YYYY-MM'.
String todayYm() => ym(DateTime.now());

/// 'HH:MM'(24시간제).
String hhmm(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

/// 지금 'HH:MM' — 서버가 상대 시각('30분 뒤')을 계산하는 기준.
String nowHhmm() => hhmm(DateTime.now());

/// [from](기본 오늘)에서 [target]까지 남은 일수. 지난 날짜면 음수.
///
/// UTC 자정 기준으로 빼야 DST 전환이 있는 타임존에서도 일수 절삭이 없다.
int daysUntil(DateTime target, {DateTime? from}) {
  final base = from ?? DateTime.now();
  return DateTime.utc(
    target.year,
    target.month,
    target.day,
  ).difference(DateTime.utc(base.year, base.month, base.day)).inDays;
}
