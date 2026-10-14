import 'package:daily_app/shared/korean_josa.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('시각 뒤의 로/으로 — 정각은 시(로), 분이 있으면 분(으로)', () {
    expect(josaRoForTime('09:00'), '로');
    expect(josaRoForTime('21:00'), '로');
    expect(josaRoForTime('09:30'), '으로');
  });
}
