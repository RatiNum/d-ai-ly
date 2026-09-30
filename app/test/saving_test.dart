import 'package:flutter_test/flutter_test.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';

void main() {
  test('waterfall: 단일 목표는 전액 배분', () {
    final a = computeWaterfall([
      (id: 1, target: 1000, current: 0, weight: 1),
    ], 300);
    expect(a.single.goalId, 1);
    expect(a.single.amount, 300);
  });

  test('waterfall: 첫 목표를 채우고 초과분은 다음으로', () {
    final a = computeWaterfall([
      (id: 1, target: 1000, current: 900, weight: 1), // room 100
      (id: 2, target: 5000, current: 0, weight: 1),
    ], 300);
    expect(a, hasLength(2));
    expect(a[0].amount, 100);
    expect(a[1].amount, 200);
  });

  test('waterfall: 가득 찬 목표는 건너뜀', () {
    final a = computeWaterfall([
      (id: 1, target: 1000, current: 1000, weight: 1),
      (id: 2, target: 5000, current: 0, weight: 1),
    ], 300);
    expect(a.single.goalId, 2);
  });

  test('ratio: 가중치 비율로 분배', () {
    final a = computeRatio([
      (id: 1, target: 10000, current: 0, weight: 3),
      (id: 2, target: 10000, current: 0, weight: 1),
    ], 400);
    expect(a.firstWhere((x) => x.goalId == 1).amount, 300);
    expect(a.firstWhere((x) => x.goalId == 2).amount, 100);
  });

  test('ratio: room 초과분은 버림', () {
    final a = computeRatio([
      (id: 1, target: 100, current: 0, weight: 1),
      (id: 2, target: 10000, current: 0, weight: 1),
    ], 400);
    // 각 200씩 배분되나 1번은 room 100 까지만
    expect(a.firstWhere((x) => x.goalId == 1).amount, 100);
    expect(a.firstWhere((x) => x.goalId == 2).amount, 200);
  });

  test('even(균등) = 가중치 동일 비율', () {
    final a = allocateByStrategy(AllocStrategy.even, [
      (id: 1, target: 10000, current: 0, weight: 5),
      (id: 2, target: 10000, current: 0, weight: 1),
    ], 400);
    expect(a.firstWhere((x) => x.goalId == 1).amount, 200);
    expect(a.firstWhere((x) => x.goalId == 2).amount, 200);
  });

  test('manual 은 빈 배분', () {
    final a = allocateByStrategy(AllocStrategy.manual, [
      (id: 1, target: 1000, current: 0, weight: 1),
    ], 300);
    expect(a, isEmpty);
  });
}
