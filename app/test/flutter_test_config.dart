import 'dart:async';

import 'package:daily_app/features/calendar/widgets/time_grid.dart';

/// 모든 테스트에 앞서 도는 설정(flutter_test 가 test/ 아래에서 찾아 부른다).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  // 시간표는 처음 열 때 지금 시각 1시간 반 앞부터 보인다. 테스트가 도는 시각에 따라 칸 자리가
  // 달라지지 않게 9:00 으로 고정한다 — 맨 위가 예전 고정 위치(7:30)와 같다.
  timeGridClock = () => DateTime(2026, 1, 1, 9);
  await testMain();
}
