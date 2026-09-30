// 공휴일 표 무결성 + **데이터 만료 트립와이어**.
//
// 이 표는 음력 환산·대체공휴일 규칙·선거일 지정 때문에 런타임 계산이 불가능해
// 검증된 날짜를 하드코딩한다. 그 대가로 해마다 사람이 갱신해야 하고, 갱신을
// 잊으면 **조용히 틀린다** — 표에 없는 연도는 '공휴일 없음'으로 그려져서
// 사용자에겐 검증된 결과와 구분되지 않는다.
//
// 그래서 마지막 수록 연도에 도달하면 테스트가 실패하게 해 둔다. 시한폭탄 테스트는
// 보통 나쁜 습관이지만, **연 1회 갱신이 요구사항인 데이터**에는 이것이 맞는 장치다.
import 'package:daily_app/core/constants/korean_holidays.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('모든 키가 YYYY-MM-DD 이고 실재하는 날짜다', () {
    for (final key in koreanHolidays.keys) {
      expect(RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(key), isTrue, reason: key);
      final parsed = DateTime.parse(key);
      // 2월 30일 같은 값은 DateTime.parse 가 다음 달로 넘겨 버린다 — 되돌려 확인.
      expect(
        '${parsed.year.toString().padLeft(4, '0')}-'
        '${parsed.month.toString().padLeft(2, '0')}-'
        '${parsed.day.toString().padLeft(2, '0')}',
        key,
        reason: '존재하지 않는 날짜: $key',
      );
      expect(koreanHolidays[key], isNotEmpty, reason: '$key 이름 비어 있음');
    }
  });

  test('수록 연도가 연속이다(중간 연도 누락 없음)', () {
    final years =
        koreanHolidays.keys
            .map((k) => int.parse(k.substring(0, 4)))
            .toSet()
            .toList()
          ..sort();
    for (var i = 1; i < years.length; i++) {
      expect(years[i] - years[i - 1], 1, reason: '${years[i - 1]} 다음 연도 누락');
    }
  });

  test('연도마다 고정 공휴일이 빠짐없이 있다', () {
    final years = koreanHolidays.keys
        .map((k) => int.parse(k.substring(0, 4)))
        .toSet();
    // 날짜가 고정이라 누락되면 명백한 실수인 것들.
    const fixed = [
      '01-01',
      '03-01',
      '05-05',
      '06-06',
      '08-15',
      '10-03',
      '10-09',
      '12-25',
    ];
    for (final y in years) {
      for (final md in fixed) {
        expect(
          koreanHolidays.containsKey('$y-$md'),
          isTrue,
          reason: '$y-$md 누락',
        );
      }
    }
  });

  test('holidayName 은 표에 있는 날만 이름을 준다', () {
    expect(holidayName('2026-08-15'), '광복절');
    expect(holidayName('2026-08-16'), isNull);
  });

  test('커버리지 질의가 수록 범위와 일치한다', () {
    expect(isHolidayDataCovered(holidayDataLastYear), isTrue);
    expect(isHolidayDataCovered(holidayDataLastYear + 1), isFalse);
  });

  test('⏰ 공휴일 데이터 만료 트립와이어 — 마지막 수록 연도에 닿기 전에 갱신할 것', () {
    final now = DateTime.now().year;
    expect(
      holidayDataLastYear,
      greaterThan(now),
      reason:
          '공휴일 표가 $holidayDataLastYear 년까지만 있습니다. '
          '${holidayDataLastYear + 1} 년 이후를 관보/네이버·구글 캘린더로 '
          '교차검증해 korean_holidays.dart 에 추가하세요. '
          '(갱신하지 않으면 그 해는 화면에 "공휴일 없음"으로 조용히 표시됩니다)',
    );
  });
}
