import 'package:flutter/material.dart';

/// 공휴일 표시 점 — 날짜 칸의 오른쪽 위 모서리에 둔다.
///
/// 공휴일을 빨간 숫자(colorScheme.error)로만 알리면 색으로만 구분하게 된다. 청황색약
/// (tritan)에서는 토요일 색(primary)과 공휴일 빨강이 거의 같아 보여, 토요일인 공휴일이나
/// 평일 공휴일을 놓친다. 점은 모양으로 알려 준다. 일정 점(숫자 아래 가운데)과 자리가
/// 달라 섞이지 않는다. 화면 낭독기에는 공휴일 이름을 읽어 준다.
class HolidayDot extends StatelessWidget {
  const HolidayDot({super.key, required this.name, this.color});

  /// 공휴일 이름(낭독용).
  final String name;

  /// 점 색. 없으면 공휴일 숫자와 같은 error.
  final Color? color;

  static const double size = 5;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: name,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color ?? Theme.of(context).colorScheme.error,
        ),
      ),
    );
  }
}
