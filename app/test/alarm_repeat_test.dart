// set_alarm 반복 주기 해석 — 흔한 표기가 엉뚱한 요일·매일로 걸리지 않는다.
import 'package:daily_app/core/services/notification_service.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // 2026-10-14 는 수요일.
  final wednesday = DateTime(2026, 10, 14, 9);

  final cases = <String?, AlarmRepeat>{
    null: AlarmRepeat.once,
    '': AlarmRepeat.once,
    'none': AlarmRepeat.once,
    'NONE': AlarmRepeat.once,
    'once': AlarmRepeat.once,
    '없음': AlarmRepeat.once,
    '반복 없음': AlarmRepeat.once,
    'daily': AlarmRepeat.daily,
    'everyday': AlarmRepeat.daily,
    '매일': AlarmRepeat.daily,
    'monthly': AlarmRepeat.monthly,
    '매월': AlarmRepeat.monthly,
    '매달': AlarmRepeat.monthly,
    'weekdays': AlarmRepeat.weekly([1, 2, 3, 4, 5]),
    '평일': AlarmRepeat.weekly([1, 2, 3, 4, 5]),
    '주말': AlarmRepeat.weekly([6, 7]),
    'weekends': AlarmRepeat.weekly([6, 7]),
    '월~금': AlarmRepeat.weekly([1, 2, 3, 4, 5]),
    '월요일~금요일': AlarmRepeat.weekly([1, 2, 3, 4, 5]),
    'mon-fri': AlarmRepeat.weekly([1, 2, 3, 4, 5]),
    'monday - wednesday': AlarmRepeat.weekly([1, 2, 3]),
    '금~월': AlarmRepeat.weekly([1, 5, 6, 7]),
    '토~일': AlarmRepeat.weekly([6, 7]),
    'mon,wed,fri': AlarmRepeat.weekly([1, 3, 5]),
    '월,수,금': AlarmRepeat.weekly([1, 3, 5]),
    '월요일': AlarmRepeat.weekly([1]),
    '일요일': AlarmRepeat.weekly([7]),
    'sat': AlarmRepeat.weekly([6]),
    'weekly': AlarmRepeat.weekly([3]),
    '매주': AlarmRepeat.weekly([3]),
    '매주 화요일': AlarmRepeat.weekly([2]),
    'every 2 days': AlarmRepeat.daily, // 모르는 반복은 매일
  };

  for (final entry in cases.entries) {
    test('${entry.key ?? 'null'} → ${entry.value}', () {
      expect(parseAlarmRepeat(entry.key, now: wednesday), entry.value);
    });
  }
}
