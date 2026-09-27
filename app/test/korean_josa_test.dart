import 'package:daily_app/shared/korean_josa.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('로/으로 — 받침 없음·ㄹ 받침은 로, 그 외 으로', () {
    expect(josaRo('오후'), '로'); // '오후으로' 가 리허설에서 나온 오류
    expect(josaRo('오전'), '으로');
    expect(josaRo('서울'), '로');
    expect(josaRo('집'), '으로');
    expect(josaRo('09:00'), '로'); // 한글 아님 → 받침 없음으로 본다
  });

  test('을/를 · 이/가 · 은/는', () {
    expect(josaEul('회의'), '를');
    expect(josaEul('약속'), '을');
    expect(josaI('회의'), '가');
    expect(josaI('약속'), '이');
    expect(josaEun('회의'), '는');
    expect(josaEun('약속'), '은');
  });

  test('시각 뒤의 로/으로 — 정각은 시(로), 분이 있으면 분(으로)', () {
    expect(josaRoForTime('09:00'), '로');
    expect(josaRoForTime('21:00'), '로');
    expect(josaRoForTime('09:30'), '으로');
  });
}
