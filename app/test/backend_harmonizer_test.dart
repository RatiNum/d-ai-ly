// 백엔드 응답에 앱의 결정적 규칙을 덧입히는 후처리 — 클라우드 경로와 온디바이스
// 경로가 같은 날짜·시각 규칙을 지나야 한다(리허설에서 갈라졌던 두 사례를 고정).
import 'package:daily_app/features/input/data/backend_harmonizer.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final sunday = DateTime(2026, 9, 27); // 일요일 — 월요일 시작 주의 마지막 날

  Map<String, dynamic> call(String name, Map<String, dynamic> args) =>
      {'name': name, 'arguments': args};

  group('harmonizeBackendCalls — 날짜', () {
    test('다음주 목요일: 모델이 다다음 주로 계산해도 돌아오는 목요일로 덮어쓴다', () {
      final out = harmonizeBackendCalls(
        [call('add_calendar', {'title': '회의', 'date': '2026-10-08', 'time': '15:00'})],
        '다음주 목요일 오후 3시 회의 잡아줘',
        now: sunday,
      );
      expect(out.single['arguments']['date'], '2026-10-01');
      expect(out.single['arguments']['time'], '15:00');
      expect(out.single['arguments']['ampm_inferred'], isNull, reason: '명시 시각');
    });

    test('날짜 표현이 없거나 둘 이상이면 모델 값을 둔다', () {
      final none = harmonizeBackendCalls(
        [call('add_calendar', {'title': '회의', 'date': '2026-10-08'})],
        '3일 뒤에 회의',
        now: sunday,
      );
      expect(none.single['arguments']['date'], '2026-10-08');
      final two = harmonizeBackendCalls(
        [call('add_calendar', {'title': '회의', 'date': '2026-09-28'})],
        '내일이나 모레 회의',
        now: sunday,
      );
      expect(two.single['arguments']['date'], '2026-09-28');
    });

    test('호출이 둘 이상이면 손대지 않는다(절 경계를 모른다)', () {
      final calls = [
        call('add_calendar', {'title': '치과', 'date': '2026-09-28', 'time': '15:00'}),
        call('add_expense', {'amount': 9000}),
      ];
      expect(
        harmonizeBackendCalls(calls, '내일 오후 3시 치과 예약하고 점심값 9천원 썼어', now: sunday),
        same(calls),
      );
    });
  });

  group('harmonizeBackendCalls — 오전/오후 표식', () {
    test('9시 회의: 서버가 표식 없이 시각만 주면 규칙 기본값(오후) + 표식을 붙인다', () {
      final out = harmonizeBackendCalls(
        [call('add_calendar', {'title': '회의', 'date': '2026-09-29', 'time': '09:00'})],
        '모레 9시 회의 잡아줘',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '21:00');
      expect(out.single['arguments']['ampm_inferred'], 1);
    });

    test('알람은 오전 기본값 + 표식', () {
      final out = harmonizeBackendCalls(
        [call('set_alarm', {'label': '알람', 'time': '20:00'})],
        '8시에 알람 맞춰줘',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '08:00');
      expect(out.single['arguments']['ampm_inferred'], 1);
    });

    test('서버가 이미 표식을 붙였으면 서버 값을 존중한다', () {
      final out = harmonizeBackendCalls(
        [call('add_calendar', {'title': '회의', 'time': '09:00', 'ampm_inferred': 1})],
        '모레 9시 회의 잡아줘',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '09:00');
      expect(out.single['arguments']['ampm_inferred'], 1);
    });

    test('명시 단서가 있으면 규칙 시각으로 맞추되 표식은 없다', () {
      final out = harmonizeBackendCalls(
        [call('add_calendar', {'title': '회의', 'time': '09:00'})],
        '내일 저녁 9시 회의',
        now: sunday,
      );
      expect(out.single['arguments']['time'], '21:00');
      expect(out.single['arguments']['ampm_inferred'], isNull);
    });

    test('금액·다른 함수는 건드리지 않는다', () {
      final calls = [call('add_expense', {'amount': 9000, 'date': '2026-09-27'})];
      final out = harmonizeBackendCalls(calls, '커피 4500원 두 잔 샀어', now: sunday);
      expect(out.single['arguments']['amount'], 9000);
    });
  });
}
