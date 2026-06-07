import 'package:flutter_test/flutter_test.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';

void main() {
  test('단일 목표는 전액 배분', () {
    final a = computeWaterfall([(id: 1, target: 1000, current: 0)], 300);
    expect(a.length, 1);
    expect(a.first.goalId, 1);
    expect(a.first.amount, 300);
  });

  test('waterfall: 첫 목표를 채우고 초과분은 다음으로', () {
    final a = computeWaterfall([
      (id: 1, target: 1000, current: 900), // room 100
      (id: 2, target: 5000, current: 0), // room 5000
    ], 300);
    expect(a, hasLength(2));
    expect(a[0].goalId, 1);
    expect(a[0].amount, 100);
    expect(a[1].goalId, 2);
    expect(a[1].amount, 200);
  });

  test('이미 가득 찬 목표는 건너뜀', () {
    final a = computeWaterfall([
      (id: 1, target: 1000, current: 1000), // room 0
      (id: 2, target: 5000, current: 0),
    ], 300);
    expect(a, hasLength(1));
    expect(a.first.goalId, 2);
  });

  test('남는 금액은 더 배분하지 않음(목표 초과 방지)', () {
    final a = computeWaterfall([(id: 1, target: 1000, current: 800)], 500);
    expect(a.first.amount, 200); // room 200 만큼만
  });
}
