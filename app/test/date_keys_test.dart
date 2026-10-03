// 날짜·시각 키 — 서버로 보내는 'HH:MM'(상대 시각 알람의 기준).
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('hhmm — 두 자리, 24시간제', () {
    expect(hhmm(DateTime(2026, 10, 3, 9, 5)), '09:05');
    expect(hhmm(DateTime(2026, 10, 3, 21, 45)), '21:45');
    expect(hhmm(DateTime(2026, 10, 3)), '00:00');
    expect(nowHhmm(), matches(RegExp(r'^([01]\d|2[0-3]):[0-5]\d$')));
  });
}
