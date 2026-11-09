// 근거 보기의 밑줄 자리 — 날짜·시각·금액 표현을 원문 자리와 값으로 찾는다.
// 값 계산은 korean_datetime 이 맡고(골든으로 묶여 있다), 여기서는 자리만 옮겨 왔다.
import 'package:daily_app/core/services/evidence_spans.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final monday = DateTime(2026, 11, 9);

  List<String> texts(List<ExprSpan> s) => [for (final e in s) e.text];

  group('날짜', () {
    test("'내일' — 자리와 기기 시계로 계산한 날", () {
      final s = dateExprSpans('내일 오후 3시 치과', now: monday).single;
      expect((s.start, s.end, s.text), (0, 2, '내일'));
      expect(s.value, '2026-11-10');
    });

    test("'이번주 금욜' 은 한 덩이(맨 요일보다 긴 표현이 이긴다)", () {
      final s = dateExprSpans('이번주 금욜 저녁 회식 있음', now: monday).single;
      expect(s.text, '이번주 금욜');
      expect(s.value, '2026-11-13');
    });

    test("'다음 주 목요일'·'10월 3일'·'3일 뒤'", () {
      expect(texts(dateExprSpans('다음 주 목요일 회의, 3일 뒤 병원', now: monday)), [
        '다음 주 목요일',
        '3일 뒤',
      ]);
      final md = dateExprSpans('12월 3일 저녁 약속', now: monday).single;
      expect((md.text, md.value), ('12월 3일', '2026-12-03'));
    });

    test('반복 규칙 안의 요일은 날짜가 아니라 반복이다', () {
      const t = '매주 월요일 9시 팀 회의';
      expect(dateExprSpans(t, now: monday), isEmpty);
      expect(texts(repeatExprSpans(t)), ['매주 월요일']);
    });
  });

  group('시각', () {
    test("'오후 3시' 는 때 말까지 한 덩이, 값은 15시", () {
      final s = timeExprSpans('내일 오후 3시 치과').single;
      expect((s.text, s.value), ('오후 3시', 15));
    });

    test("고유어 수사 '세시 반'·'열한시 반'", () {
      expect(texts(timeExprSpans('세시 반에 회의')), ['세시 반']);
      expect(timeExprSpans('세시 반에 회의').single.value, 3);
      final late = timeExprSpans('금요일 밤 열한시 반 야근 끝').single;
      expect(late.text, '밤 열한시 반');
    });

    test("'7시 30분'·'15:00'·'정오'", () {
      expect(texts(timeExprSpans('7시 30분 출근')), ['7시 30분']);
      expect(timeExprSpans('15:00 회의').single.value, 15);
      expect(timeExprSpans('정오에 점심').single.value, 12);
    });

    test("'2시간'·'1시간 뒤'는 시각이 아니다 — 상대 시각은 따로 잡는다", () {
      expect(timeExprSpans('2시간 운동'), isEmpty);
      expect(timeExprSpans('1시간 뒤에 깨워줘'), isEmpty);
      final rel = relativeTimeSpan('1시간 뒤에 깨워줘')!;
      expect((rel.text, rel.value), ('1시간 뒤', 60));
    });

    test("시각 없이 때만 말한 자리 — '저녁 회식'의 '저녁'", () {
      expect(texts(periodSpans('이번주 금욜 저녁 회식 있음')), ['저녁']);
      expect(periodSpans('저녁 7시 회식'), isEmpty, reason: '시각의 일부');
    });
  });

  group('금액', () {
    ({String text, Object? value}) one(String t) {
      final s = amountExprSpans(t).single;
      return (text: s.text, value: s.value);
    }

    test("'9천원'·'3만 5천원'·'4,500원'·'45만원'", () {
      expect(one('점심값 9천원 썼어'), (text: '9천원', value: 9000));
      expect(one('회비 3만 5천원 냈어'), (text: '3만 5천원', value: 35000));
      expect(one('커피 4,500원'), (text: '4,500원', value: 4500));
      expect(one('월세 45만원'), (text: '45만원', value: 450000));
    });

    test("한글 수사 '만오천원'·'삼만 원'", () {
      expect(one('택시 만오천원 나옴'), (text: '만오천원', value: 15000));
      expect(one('회비 삼만 원'), (text: '삼만 원', value: 30000));
    });

    test("단위 없는 숫자 '15000' 도 금액 후보, 시각·수량은 아니다", () {
      expect(one('택시비 15000 썼어'), (text: '15000', value: 15000));
      expect(amountExprSpans('3000보 걷기'), isEmpty);
    });

    test('한자어 수사 읽기', () {
      expect(sinoKoreanNumber('만오천'), 15000);
      expect(sinoKoreanNumber('이천오백원'), 2500);
      expect(sinoKoreanNumber('십이만'), 120000);
      expect(sinoKoreanNumber('삼삼'), isNull);
    });
  });

  test('띄어쓰기를 가리지 않고 낱말 자리를 찾는다', () {
    final s = phraseSpan('내일 팀회의 잡아줘', '팀 회의')!;
    expect((s.start, s.end, s.text), (3, 6, '팀회의'));
    expect(phraseSpan('내일 치과', '회의'), isNull);
    expect(phraseSpan('내일 치과', null), isNull);
  });
}
