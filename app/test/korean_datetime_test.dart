import 'package:daily_app/core/services/korean_datetime.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('extractKoreanDate — 상대 날짜', () {
    final base = DateTime(2026, 8, 11);

    test('오늘/내일/모레/어제/그저께', () {
      expect(extractKoreanDate('오늘 회의 잡아줘', now: base), '2026-08-11');
      expect(extractKoreanDate('내일 병원 예약', now: base), '2026-08-12');
      expect(extractKoreanDate('모레 출장 감', now: base), '2026-08-13');
      expect(extractKoreanDate('어제 커피값 기록', now: base), '2026-08-10');
      expect(extractKoreanDate('그저께 저녁값', now: base), '2026-08-09');
    });

    test("'그제'는 '어제'보다 먼저 매칭된다", () {
      expect(extractKoreanDate('그제 쓴 돈 기록해줘', now: base), '2026-08-09');
    });

    test('연말 롤오버 — 12/31의 내일은 이듬해 1/1 (모델이 틀리던 케이스)', () {
      final eve = DateTime(2026, 12, 31);
      expect(extractKoreanDate('내일 신년회 일정', now: eve), '2027-01-01');
      expect(extractKoreanDate('모레 첫 출근', now: eve), '2027-01-02');
    });

    test('월말 롤오버 — 1/31의 내일은 2/1', () {
      expect(
        extractKoreanDate('내일 월세 내야 해', now: DateTime(2026, 1, 31)),
        '2026-02-01',
      );
    });

    test('표현 없으면 null', () {
      expect(extractKoreanDate('점심값 8000원 기록', now: base), isNull);
    });

    test('그 날 밤 자정을 넘긴 시각은 다음 날이다(새벽은 그 날)', () {
      expect(extractKoreanDate('오늘 밤 12시까지 과제 제출', now: base), '2026-08-12');
      expect(extractKoreanDate('오늘 자정에 출시 알림', now: base), '2026-08-12');
      expect(
        extractKoreanDate('금요일 밤 1시 알람', now: base),
        '2026-08-15',
        reason: '8/14(금) 밤 1시 = 8/15 01:00',
      );
      expect(extractKoreanDate('내일 새벽 2시 알람', now: base), '2026-08-12');
      expect(extractKoreanDate('오늘 밤 11시 회의', now: base), '2026-08-11');
    });
  });

  group('extractKoreanDate — 한국식 주 계산(월요일 시작)', () {
    final sunday = DateTime(2026, 9, 27); // 일요일: 이번 주는 9/21(월)~9/27(일)

    test('일요일에 말한 다음주 목요일은 다다음 주가 아니라 돌아오는 목요일', () {
      expect(extractKoreanDate('다음주 목요일 3시 회의 잡아줘', now: sunday), '2026-10-01');
      expect(
        extractKoreanDate('다음 주 금요일 저녁 7시 동창회', now: sunday),
        '2026-10-02',
      );
      expect(extractKoreanDate('담주 수요일 14시 면담', now: sunday), '2026-09-30');
    });

    test('이번주·다다음주·지난주', () {
      expect(extractKoreanDate('이번주 월요일 9시 출근', now: sunday), '2026-09-21');
      expect(extractKoreanDate('이번 주 일요일 등산', now: sunday), '2026-09-27');
      expect(extractKoreanDate('다다음주 화요일 치과', now: sunday), '2026-10-06');
      expect(extractKoreanDate('지난주 화요일 커피값 4500원', now: sunday), '2026-09-15');
    });

    test('평일에 말해도 같은 규칙 — 수요일 기준 다음주 월요일', () {
      final wednesday = DateTime(2026, 9, 23);
      expect(extractKoreanDate('다음주 월요일 회의', now: wednesday), '2026-09-28');
      expect(extractKoreanDate('이번주 금요일 회식', now: wednesday), '2026-09-25');
    });

    test('접두어 없는 요일은 오늘 이후 가장 가까운 그 요일(오늘 포함)', () {
      final wednesday = DateTime(2026, 9, 23);
      expect(extractKoreanDate('목요일에 병원 예약', now: wednesday), '2026-09-24');
      expect(extractKoreanDate('월요일 아침 9시 팀 회의', now: wednesday), '2026-09-28');
      expect(extractKoreanDate('수요일 저녁 약속', now: wednesday), '2026-09-23');
    });

    test("'주' 없는 지난·저번 요일은 가장 최근에 지나간 그 요일", () {
      final wednesday = DateTime(2026, 9, 23);
      expect(extractKoreanDate('지난 금요일 회의', now: wednesday), '2026-09-18');
      expect(extractKoreanDate('지난 월요일 회의', now: wednesday), '2026-09-21');
      expect(
        extractKoreanDate('저번 수요일 커피값', now: wednesday),
        '2026-09-16',
        reason: '오늘이 그 요일이면 7일 전',
      );
      expect(extractKoreanDate('지난 금욜 회식', now: sunday), '2026-09-25');
    });

    test("'주' 없는 다음 요일은 오늘을 뺀 가장 가까운 그 요일", () {
      final wednesday = DateTime(2026, 9, 23);
      expect(extractKoreanDate('다음 금요일 회의', now: wednesday), '2026-09-25');
      expect(
        extractKoreanDate('다음 수요일 회의', now: wednesday),
        '2026-09-30',
        reason: '오늘이 그 요일이면 일주일 뒤',
      );
      expect(extractKoreanDate('다다음 금요일 회의', now: wednesday), '2026-10-02');
      expect(
        extractKoreanDate('이번 금요일 회의', now: wednesday),
        '2026-09-25',
        reason: '이번은 접두어 없는 요일과 같다',
      );
    });

    test("'주' 없는 접두어 요일도 날짜 하나로 세고 제목에서 벗긴다", () {
      expect(countKoreanDateExprs('지난 금요일 회의'), 1);
      expect(countKoreanDateExprs('다음 수요일 회의하고 목요일 회식'), 2);
      expect(koreanTitleFallback('지난 금요일 회의 기록해줘'), '회의');
      expect(koreanTitleFallback('다음 수요일 저녁 7시 동창회'), '동창회');
    });

    test('매주 X요일은 반복 규칙이라 날짜가 아니다', () {
      expect(extractKoreanDate('매주 월요일 아침 9시 팀 회의', now: sunday), isNull);
      expect(countKoreanDateExprs('매주 월요일 아침 9시 팀 회의'), 0);
    });

    test('오늘·내일 같은 상대어가 함께 있으면 그쪽이 우선', () {
      expect(extractKoreanDate('내일 목요일 회의', now: sunday), '2026-09-28');
    });

    test('개수 — 접두어+요일은 1, 접두어 없는 요일은 요일 수', () {
      expect(countKoreanDateExprs('다음주 목요일 회의'), 1);
      expect(countKoreanDateExprs('목요일이나 금요일 회의'), 2);
      expect(countKoreanDateExprs('다음주 목요일하고 내일 회의'), 2);
    });
  });

  group('extractKoreanDate — 말일·N일 뒤·다음 달 N일·주말·줄임말(compare_50)', () {
    final wed = DateTime(2026, 9, 30); // 수요일이자 말일

    test('이번 달 말일은 기준일이 말일이면 오늘, 다음 달 말일은 10/31', () {
      expect(extractKoreanDate('이번 달 말일 오후 5시 월세 송금', now: wed), '2026-09-30');
      expect(
        extractKoreanDate('말일에 월세', now: DateTime(2026, 9, 10)),
        '2026-09-30',
      );
      expect(extractKoreanDate('다음 달 월말 결산', now: wed), '2026-10-31');
      expect(
        extractKoreanDate('이달 말일', now: DateTime(2026, 2, 3)),
        '2026-02-28',
      );
    });

    test('다음 달 N일 · 이번 달 N일', () {
      expect(extractKoreanDate('다음 달 1일 아침 9시 출근', now: wed), '2026-10-01');
      expect(extractKoreanDate('담달 15일 회의', now: wed), '2026-10-15');
      expect(
        extractKoreanDate('이번 달 5일 회비', now: DateTime(2026, 9, 3)),
        '2026-09-05',
      );
      expect(
        extractKoreanDate('다음 달 31일', now: DateTime(2026, 1, 20)),
        '2026-02-28',
        reason: '없는 날은 말일로',
      );
      expect(
        extractKoreanDate('다음 달 3일', now: DateTime(2026, 12, 20)),
        '2027-01-03',
      );
    });

    test('N일 뒤 · 일주일 뒤 · N주 뒤', () {
      expect(extractKoreanDate('3일 뒤 오후 2시 병원', now: wed), '2026-10-03');
      expect(extractKoreanDate('5일 후 검진', now: wed), '2026-10-05');
      expect(extractKoreanDate('일주일 뒤 저녁 8시 동창회', now: wed), '2026-10-07');
      expect(extractKoreanDate('2주 뒤 회의', now: wed), '2026-10-14');
    });

    test('주말은 돌아오는 토요일, 일요일에 말하면 오늘', () {
      expect(extractKoreanDate('주말에 등산', now: wed), '2026-10-03');
      expect(
        extractKoreanDate('주말에 등산', now: DateTime(2026, 10, 3)),
        '2026-10-03',
      );
      expect(
        extractKoreanDate('주말에 등산', now: DateTime(2026, 10, 4)),
        '2026-10-04',
      );
    });

    test('지난 주말·다음 주말은 월요일 시작 주의 지난주·다음 주 토요일', () {
      expect(extractKoreanDate('지난 주말에 등산', now: wed), '2026-09-26');
      expect(extractKoreanDate('저번 주말 영화', now: wed), '2026-09-26');
      expect(extractKoreanDate('다음 주말에 등산', now: wed), '2026-10-10');
      expect(extractKoreanDate('다음주 주말 캠핑', now: wed), '2026-10-10');
      expect(extractKoreanDate('이번 주말 등산', now: wed), '2026-10-03');
      final saturday = DateTime(2026, 10, 3);
      expect(extractKoreanDate('다음 주말 등산', now: saturday), '2026-10-10');
      expect(extractKoreanDate('지난 주말 등산', now: saturday), '2026-09-26');
      final sunday = DateTime(2026, 10, 4);
      expect(extractKoreanDate('지난 주말 등산', now: sunday), '2026-09-26');
      expect(extractKoreanDate('다음 주말 등산', now: sunday), '2026-10-10');
      expect(countKoreanDateExprs('다음 주말에 등산'), 1);
      expect(koreanTitleFallback('다음 주말에 등산'), '등산');
    });

    test('금욜·담주·낼·낼모레', () {
      expect(extractKoreanDate('이번주 금욜 저녁 회식 있음', now: wed), '2026-10-02');
      expect(extractKoreanDate('담주 화욜 세시에 미팅ㅇㅇ', now: wed), '2026-10-06');
      expect(extractKoreanDate('낼 저녁 7시 반 친구랑 밥', now: wed), '2026-10-01');
      expect(extractKoreanDate('낼모레 점심 12시 약속 ㅇㅋ', now: wed), '2026-10-02');
      expect(
        extractKoreanDate('2025년 10월 6일 동창회 기록', now: wed),
        '2025-10-06',
        reason: '연도를 말했으면 그대로',
      );
      expect(
        extractKoreanDate('보낼 자료 정리', now: wed),
        isNull,
        reason: "어미 안의 '낼'",
      );
    });

    test('개수도 같이 센다', () {
      expect(countKoreanDateExprs('이번 달 말일 월세'), 1);
      expect(countKoreanDateExprs('3일 뒤 병원'), 1);
      expect(countKoreanDateExprs('다음 달 1일 출근'), 1);
      expect(countKoreanDateExprs('주말에 등산'), 1);
      expect(countKoreanDateExprs('낼 회의, 금욜 회식'), 2);
      expect(countKoreanDateExprs('이번 주 금요일 저녁 회식하고 토요일 아침 10시 헬스'), 2);
      expect(countKoreanDateExprs('매주 월요일 회의'), 0);
      expect(countKoreanDateExprs('다음 주 화요일 동창회'), 1);
      expect(countKoreanDateExprs('보낼 자료'), 0);
    });
  });

  group('한글 수사 시각·정오·자정', () {
    test('세시·열시·열한시 반', () {
      expect(extractKoreanTime('담주 화욜 세시에 미팅'), '15:00');
      expect(extractKoreanTime('오전 열시 발표'), '10:00');
      expect(extractKoreanTime('밤 열한시 반 야근 끝'), '23:30');
      expect(extractKoreanTime('정오에 점심 약속'), '12:00');
      expect(extractKoreanTime('자정에 알람'), '00:00');
    });

    test("'두 시간'은 시각이 아니다", () {
      expect(extractKoreanTime('두 시간 뒤에 회의'), isNull);
      expect(countKoreanTimeExprs('두 시간 뒤에 회의'), 0);
      expect(countKoreanTimeExprs('세시에 미팅'), 1);
    });

    test("숫자 'N시간'도 시각이 아니고 제목을 먹지 않는다", () {
      expect(extractKoreanTime('내일 2시간 등산'), isNull);
      expect(countKoreanTimeExprs('내일 2시간 등산'), 0);
      expect(textMentionsHour('내일 2시간 등산', '14:00'), isFalse);
      expect(koreanTitleFallback('내일 2시간 등산'), '2시간 등산');
      expect(
        extractKoreanTime('5시간 자고 아침 6시 반에 기상'),
        '06:30',
        reason: '기간 뒤의 진짜 시각을 읽는다',
      );
    });

    test('textMentionsHour — 문장에 그 시가 있는가(오전/오후 무관)', () {
      expect(textMentionsHour('저녁 7시 회식', '19:00'), isTrue);
      expect(textMentionsHour('7시 회식', '07:00'), isTrue);
      expect(textMentionsHour('저녁엔 영화 예매', '19:00'), isFalse);
      expect(textMentionsHour('오전 열시 발표', '10:00'), isTrue);
      expect(textMentionsHour('15:00 회의', '15:00'), isTrue);
      expect(textMentionsHour('회의', '깨짐'), isFalse);
    });
  });

  group('sanitizeYear — 모델이 돌려준 연도 바로잡기', () {
    final wed = DateTime(2026, 9, 30);
    test('한 해 떨어진 같은 월일은 오늘에 가까운 해로', () {
      expect(
        sanitizeYear('2025-10-06', '월요일 아침 9시 회의', now: wed),
        '2026-10-06',
      );
      expect(
        sanitizeYear('2024-01-03', '1월 3일 회의', now: DateTime(2026, 12, 20)),
        '2027-01-03',
      );
    });
    test('연도·작년을 말했거나 형식이 아니면 그대로', () {
      expect(
        sanitizeYear('2025-10-06', '2025년 10월 6일', now: wed),
        '2025-10-06',
      );
      expect(sanitizeYear('2025-12-25', '작년 크리스마스 지출', now: wed), '2025-12-25');
      expect(sanitizeYear('내일', '내일', now: wed), '내일');
    });

    test("포스터에 적힌 연도('2027. 6. 20', '2027학년도')는 그대로", () {
      final oct = DateTime(2026, 10, 14);
      expect(
        sanitizeYear('2027-06-20', '신입생 오리엔테이션 2027. 6. 20(일)', now: oct),
        '2027-06-20',
      );
      expect(
        sanitizeYear('2027-03-02', '2027학년도 1학기 개강 3월 2일', now: oct),
        '2027-03-02',
      );
      expect(
        sanitizeYear('2027-05-20', '축제 2027-05-20 오후 6시', now: oct),
        '2027-05-20',
      );
    });

    test("적힌 월·일은 '지났으면 내년' 규칙 그대로 — 롤오버를 되돌리지 않는다", () {
      final may = DateTime(2026, 5, 1);
      expect(sanitizeYear('2027-03-05', '3월 5일 건강검진', now: may), '2027-03-05');
      expect(
        sanitizeYear('2026-03-05', '3월 5일 건강검진', now: may),
        '2027-03-05',
        reason: 'extractKoreanDate 와 같은 해',
      );
      expect(extractKoreanDate('3월 5일 건강검진', now: may), '2027-03-05');
      expect(
        sanitizeYear('2026-06-20', '개강 6. 20', now: DateTime(2026, 10, 14)),
        '2027-06-20',
        reason: '반년 넘게 남은 포스터 일정을 지난 날짜로 두지 않는다',
      );
    });
  });

  group('intentSegments — 복합 의도 조각(compare_50 D 유형)', () {
    test('동사 없는 명사구 둘도 연결 표지로 자른다', () {
      expect(intentSegments('내일 2시 병원 가고 저녁엔 영화 예매'), [
        '내일 2시 병원',
        '저녁엔 영화 예매',
      ]);
      expect(intentSegments('내일 오전 10시 치과, 오후 3시 은행'), [
        '내일 오전 10시 치과',
        '오후 3시 은행',
      ]);
      expect(intentSegments('이번 주 금요일 저녁 회식하고 토요일 아침 10시 헬스'), [
        '이번 주 금요일 저녁 회식',
        '토요일 아침 10시 헬스',
      ]);
      expect(intentSegments('모레 아침 8시 출근 알람이랑 저녁 7시 요가'), [
        '모레 아침 8시 출근 알람',
        '저녁 7시 요가',
      ]);
      expect(intentSegments('다음 주 화요일 저녁 7시 동창회 넣고 6시 반 알람도'), [
        '다음 주 화요일 저녁 7시 동창회',
        '6시 반 알람',
      ]);
      expect(intentSegments('10월 20일 오후 2시 면접 넣고 하루 전 저녁 8시에 알림'), [
        '10월 20일 오후 2시 면접',
        '하루 전 저녁 8시에 알림',
      ]);
      expect(intentSegments('월요일 아침 9시 회의 잡고 점심값 만 원 기록'), [
        '월요일 아침 9시 회의',
        '점심값 만 원 기록',
      ]);
      expect(intentSegments('내일 오후 3시 치과 예약하고 점심값 9천원 썼어'), [
        '내일 오후 3시 치과 예약',
        '점심값 9천원 썼어',
      ]);
    });

    test('내용 없는 꼬리 조각은 앞에 붙고, 단일 의도는 원문 1개', () {
      expect(
        intentSegments('오늘 오후 3시에 중고로 판 자전거값 8만원 입금됐더라. 수입으로 넣어줘').length,
        1,
      );
      expect(intentSegments('내일 오후 3시 치과'), ['내일 오후 3시 치과']);
      expect(intentSegments('월요일 아침 9시 주간회의'), ['월요일 아침 9시 주간회의']);
    });

    test('relativeToPrevDate — 하루 전·같은 날', () {
      expect(relativeToPrevDate('하루 전 저녁 8시에 알림', '2026-10-20'), '2026-10-19');
      expect(relativeToPrevDate('이틀 전 알림', '2026-10-20'), '2026-10-18');
      expect(relativeToPrevDate('3일 전에 알림', '2026-10-20'), '2026-10-17');
      expect(relativeToPrevDate('같은 날 저녁 식사', '2026-10-20'), '2026-10-20');
      expect(relativeToPrevDate('저녁 7시 요가', '2026-10-20'), isNull);
      expect(relativeToPrevDate('하루 전 알림', null), isNull);
    });
  });

  group('koreanTitleFallback · looksLikeChatter', () {
    test('날짜·시각·어미를 벗긴 명사구', () {
      expect(koreanTitleFallback('10월 31일 저녁 6시 핼러윈 파티'), '핼러윈 파티');
      expect(koreanTitleFallback('이번 주 일요일 오후 4시 축구'), '축구');
      expect(koreanTitleFallback('이번주 금욜 저녁 회식 있음'), '회식');
      expect(koreanTitleFallback('담주 화욜 세시에 미팅ㅇㅇ'), '미팅');
      expect(koreanTitleFallback('낼 저녁 7시 반 친구랑 밥'), '친구랑 밥');
      expect(koreanTitleFallback('낼모레 점심 12시 약속 ㅇㅋ'), '약속');
      expect(koreanTitleFallback('다다음 주 월요일 오전 10시 발표'), '발표');
      expect(koreanTitleFallback('내일 3시 치과ㄱㄱ'), '치과');
      expect(koreanTitleFallback('이번 달 말일 오후 5시 월세 송금'), '월세 송금');
      expect(koreanTitleFallback('지난주 화요일 저녁 7시 회식 기록해줘'), '회식');
      expect(koreanTitleFallback('다음 주 화요일 오후 2시 교수님 면담 일정 잡아주세요'), '교수님 면담');
      expect(koreanTitleFallback('주말에 등산'), '등산');
      expect(koreanTitleFallback('내일 오후 3시'), isNull);
    });

    test('잡담·질문 판별', () {
      expect(looksLikeChatter('오늘 점심 뭐 먹지'), isTrue);
      expect(looksLikeChatter('내일 뭐 하지'), isTrue);
      expect(looksLikeChatter('3시라는 숫자가 좋아'), isTrue);
      expect(looksLikeChatter('오늘 날씨 진짜 좋다'), isTrue);
      expect(looksLikeChatter('내일 오후 3시 치과'), isFalse);
      expect(looksLikeChatter('금요일 7시 회식'), isFalse);
    });

    test('존댓말 -습니다·-ㅂ니다 요청은 잡담이 아니다', () {
      expect(looksLikeChatter('내일 오후 3시 치과 예약 부탁드립니다'), isFalse);
      expect(looksLikeChatter('금요일 오전 10시 회의 잡아 주시기 바랍니다'), isFalse);
      expect(looksLikeChatter('내일 오후 2시에 회의가 있습니다'), isFalse);
      expect(looksLikeChatter('오늘 회의 끝났다'), isTrue, reason: '반말 서술은 그대로');
      expect(looksLikeChatter('그건 내가 하지'), isTrue);
      expect(koreanTitleFallback('내일 오후 3시 치과 예약 부탁드립니다'), '치과 예약');
      expect(koreanTitleFallback('금요일 오전 10시 회의 잡아 주시기 바랍니다'), '회의');
    });
  });

  group('extractKoreanDate — N월 N일', () {
    final base = DateTime(2026, 8, 11);

    test('미래 날짜는 올해로', () {
      expect(extractKoreanDate('12월 25일 크리스마스 파티', now: base), '2026-12-25');
      expect(extractKoreanDate('8월 11일 기념일', now: base), '2026-08-11');
    });

    test('지난 날짜는 내년으로 롤오버', () {
      expect(extractKoreanDate('3월 5일에 건강검진', now: base), '2027-03-05');
      expect(extractKoreanDate('8월 10일 회의', now: base), '2027-08-10');
    });

    test('공백 변형 허용', () {
      expect(extractKoreanDate('9월15일 약속', now: base), '2026-09-15');
    });
  });

  group('extractKoreanTime', () {
    test('오전/오후/저녁/밤 변환', () {
      expect(extractKoreanTime('오후 3시에 회의'), '15:00');
      expect(extractKoreanTime('오전 7시 알람'), '07:00');
      expect(extractKoreanTime('저녁 9시 저녁 약속'), '21:00');
      expect(extractKoreanTime('밤 11시까지'), '23:00');
    });

    test('오후 12시는 +12 하지 않는다', () {
      expect(extractKoreanTime('오후 12시 점심'), '12:00');
    });

    test('밤·새벽 12시와 자정은 0시, 밤 1~4시는 자정 넘은 새벽(명시라 추정 아님)', () {
      expect(extractKoreanTimeInfo('밤 12시에 알람'), (
        time: '00:00',
        inferred: false,
      ));
      expect(extractKoreanTime('새벽 12시 알람'), '00:00');
      expect(extractKoreanTime('밤 자정에 알람'), '00:00');
      expect(extractKoreanTime('밤 열두시 반 야식'), '00:30');
      expect(extractKoreanTimeInfo('밤 1시에 깨워줘'), (
        time: '01:00',
        inferred: false,
      ));
      expect(extractKoreanTime('밤 4시 반 알람'), '04:30');
      expect(extractKoreanTime('밤 11시 야근 끝'), '23:00');
      expect(extractKoreanTime('밤 9시 영화'), '21:00');
      expect(extractKoreanTime('새벽 3시 알람'), '03:00');
    });

    test("단서와 시 사이의 조사('오후에 9시')도 명시 단서다", () {
      expect(extractKoreanTimeInfo('오후에 9시 회의'), (
        time: '21:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('오전에 10시 회의 잡아줘'), (
        time: '10:00',
        inferred: false,
      ));
      expect(extractKoreanTime('저녁엔 7시 약속'), '19:00');
      expect(koreanTitleFallback('내일 오후에 9시 회의'), '회의');
    });

    test('반/분 처리', () {
      expect(extractKoreanTime('7시 반 기상'), '07:30');
      expect(extractKoreanTime('아침 8시 30분 출근'), '08:30');
      expect(extractKoreanTime('오후 2시 15분 미팅'), '14:15');
    });

    test('24시간 표기·범위 밖', () {
      expect(extractKoreanTime('15시 회의'), '15:00');
      expect(extractKoreanTime('25시라는 건 없다'), isNull);
      expect(extractKoreanTime('시각 언급 없음'), isNull);
    });
  });

  group('extractKoreanTimeInfo — 오전/오후 단서 없는 시각(3계층 중 1층)', () {
    test('명시 단서·24시간 표기는 추정이 아니다', () {
      expect(extractKoreanTimeInfo('오후 3시 회의'), (
        time: '15:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('새벽 5시 알람'), (
        time: '05:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('낮 2시 미팅'), (
        time: '14:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('15시 회의'), (time: '15:00', inferred: false));
    });

    test('12시는 낮, 1~6시는 오후 — 모호로 보지 않는다', () {
      expect(extractKoreanTimeInfo('12시 점심 약속'), (
        time: '12:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('3시 미팅 등록'), (
        time: '15:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('6시 알람'), (
        time: '18:00',
        inferred: true,
      ), reason: '알람의 1~6시는 기본값(오후)을 두되 정정을 띄운다');
    });

    test('7~11시는 단어 단서로 가른다', () {
      expect(extractKoreanTimeInfo('8시 약속 잡아줘'), (
        time: '20:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('7시 회식 잡아줘'), (
        time: '19:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('10시 수업 일정 등록해줘'), (
        time: '10:00',
        inferred: false,
      ));
      expect(extractKoreanTimeInfo('7시 반 기상'), (
        time: '07:30',
        inferred: false,
      ));
    });

    test('단서가 없으면 일정은 오후, 알람은 오전 + inferred', () {
      expect(extractKoreanTimeInfo('내일 9시 회의 잡아줘'), (
        time: '21:00',
        inferred: true,
      ));
      expect(extractKoreanTimeInfo('8시 알람 맞춰줘'), (
        time: '08:00',
        inferred: true,
      ));
      expect(extractKoreanTimeInfo('내일 10시 30분 병원 예약 잡아줘'), (
        time: '22:30',
        inferred: true,
      ));
    });

    test('intent 를 주면 문장 추정보다 우선한다', () {
      expect(extractKoreanTimeInfo('9시', intent: TimeIntent.alarm), (
        time: '09:00',
        inferred: true,
      ));
      expect(extractKoreanTimeInfo('9시', intent: TimeIntent.calendar), (
        time: '21:00',
        inferred: true,
      ));
    });

    test('timeIntentOf — 알람 어휘만 alarm', () {
      expect(timeIntentOf('8시 알람 맞춰줘'), TimeIntent.alarm);
      expect(timeIntentOf('7시에 깨워줘'), TimeIntent.alarm);
      expect(timeIntentOf('내일 9시 회의'), TimeIntent.calendar);
    });

    test('ampmInferredFor — 시각 함수·단일 호출·시각 표현 1개일 때만', () {
      expect(
        ampmInferredFor('add_calendar', '내일 9시 회의', totalCalls: 1),
        isTrue,
      );
      expect(ampmInferredFor('set_alarm', '8시 알람', totalCalls: 1), isTrue);
      expect(ampmInferredFor('add_calendar', '8시 약속', totalCalls: 1), isFalse);
      expect(ampmInferredFor('add_expense', '9시에 5천원', totalCalls: 1), isFalse);
      expect(
        ampmInferredFor('add_calendar', '내일 9시 회의', totalCalls: 2),
        isFalse,
      );
      expect(
        ampmInferredFor('add_calendar', '9시 회의하고 11시 미팅', totalCalls: 1),
        isFalse,
      );
    });

    test('flipAmPm 은 12시간 이동, 형식이 아니면 그대로', () {
      expect(flipAmPm('21:00'), '09:00');
      expect(flipAmPm('08:30'), '20:30');
      expect(flipAmPm('12:00'), '00:00');
      expect(flipAmPm('깨짐'), '깨짐');
    });
  });

  group('countKoreanDateExprs / countKoreanTimeExprs', () {
    test('상대어와 N월 N일을 함께 센다', () {
      expect(countKoreanDateExprs('내일 회의, 어제 지출'), 2);
      expect(countKoreanDateExprs('12월 25일 파티'), 1);
      expect(countKoreanDateExprs('날짜 없음'), 0);
    });

    test('시각 표현 개수', () {
      expect(countKoreanTimeExprs('오후 3시에 회의하고 7시에 저녁'), 2);
      expect(countKoreanTimeExprs('시각 없음'), 0);
    });
  });

  group('extractKoreanAmount — 압축 금액 결정적 파싱', () {
    test('만+천 복합(만 앞 생략 포함)', () {
      expect(extractKoreanAmount('만 2천원 나옴'), 12000);
      expect(extractKoreanAmount('3만 5천원 결제'), 35000);
      expect(extractKoreanAmount('1만 2천원'), 12000);
    });

    test('만원·천원 단위', () {
      expect(extractKoreanAmount('45만원 꽂힘'), 450000);
      expect(extractKoreanAmount('월급 280만원'), 2800000);
      expect(extractKoreanAmount('점심값 8천원'), 8000);
      expect(extractKoreanAmount('만원 썼다'), 10000);
    });

    test('숫자 표기·콤마', () {
      expect(extractKoreanAmount('커피 4500원'), 4500);
      expect(extractKoreanAmount('4,500원 결제'), 4500);
    });

    test('소수 만·천 금액', () {
      expect(extractKoreanAmount('택시비 1.5만원 썼어'), 15000);
      expect(extractKoreanAmount('2.5천원 결제'), 2500);
      expect(koreanAmountValues('1.5만원 나왔어'), {15000});
      expect(countKoreanAmountExprs('1.5만원'), 1);
    });

    test('한글 수사는 모델 담당(null) — 오파싱 방지', () {
      expect(extractKoreanAmount('오만원 냈어'), isNull);
      expect(extractKoreanAmount('천오백원'), isNull);
      expect(extractKoreanAmount('금액 없음'), isNull);
    });

    test('개수 세기 — 방해 문장 가드용', () {
      expect(countKoreanAmountExprs('점심 8000원 저녁 12000원'), 2);
      expect(countKoreanAmountExprs('만 2천원 나옴'), 1);
      expect(countKoreanAmountExprs('45만원'), 1);
      expect(countKoreanAmountExprs('숫자 없음'), 0);
    });
  });

  group('단위 없는 숫자 금액 · 문장 끝 금액 · 반복일', () {
    test('세 자리 이상이고 단위가 붙지 않은 숫자는 금액 후보', () {
      expect(bareKoreanAmount('택시비 15000 썼어'), 15000);
      expect(bareKoreanAmount('커피 4,500'), 4500);
      expect(bareKoreanAmount('커피 4500'), 4500);
    });

    test('시각·기간·수량·연도·소수·짧은 숫자는 금액이 아니다', () {
      expect(bareKoreanAmount('3000보 걷기'), isNull);
      expect(bareKoreanAmount('15:00 회의'), isNull);
      expect(bareKoreanAmount('2026년 계획'), isNull);
      expect(bareKoreanAmount('120분 운동'), isNull);
      expect(bareKoreanAmount('7016번 버스'), isNull);
      expect(bareKoreanAmount('1.5 킬로 달리기'), isNull);
      expect(bareKoreanAmount('팔굽혀펴기 50'), isNull);
      expect(bareKoreanAmount('내일 3시 회의'), isNull);
    });

    test('textHasAmount 는 단위 없는 금액도 금액으로 본다', () {
      expect(textHasAmount('택시비 15000 썼어'), isTrue);
      expect(textHasAmount('커피 4500'), isTrue);
      expect(textHasAmount('월세 송금'), isFalse);
      expect(textHasAmount('3000보 걷기'), isFalse);
    });

    test('문장 끝 금액과 그 앞말', () {
      expect(trailingKoreanAmount('커피 4500'), (amount: 4500, head: '커피'));
      expect(trailingKoreanAmount('점심 9000원'), (amount: 9000, head: '점심'));
      expect(trailingKoreanAmount('어제 택시 15000.'), (
        amount: 15000,
        head: '어제 택시',
      ));
      expect(trailingKoreanAmount('택시비 15000 썼어'), isNull);
      expect(trailingKoreanAmount('4500 커피'), isNull);
    });

    test('매월 N일 반복일', () {
      expect(monthlyRecurDay('매월 25일 월급 300만원'), 25);
      expect(monthlyRecurDay('매달 10일에 용돈 들어와'), 10);
      expect(monthlyRecurDay('25일에 월급'), isNull);
      expect(monthlyRecurDay('매월 32일'), isNull);
    });
  });

  group('splitKoreanClauses', () {
    test('멀티 의도 문장을 절로 분할', () {
      final clauses = splitKoreanClauses(
        '내일 오후 2시에 병원 예약 잡고 어제 약값 12000원도 기록해줘',
      );
      expect(clauses, hasLength(2));
      expect(clauses[0], contains('병원 예약'));
      expect(clauses[1], contains('약값'));
    });

    test('의도 신호 없는 조각은 앞 절에 병합', () {
      final clauses = splitKoreanClauses('내일 3시에 회의 잡아줘, 꼭 좀 부탁해');
      expect(clauses, hasLength(1));
    });

    test('분할 불가면 원문 1개', () {
      expect(splitKoreanClauses('오늘 날씨 진짜 좋다'), hasLength(1));
    });
  });

  group('actionClauses — 선행 조각 병합', () {
    test('행동 동사 없는 조각은 뒤 절에 붙어 시각·날짜가 보존된다', () {
      final cl = actionClauses(
        '밤 11시 반에 약 먹으라고 매일 울리는 알람 만들어주고, '
        '오늘 편의점에서 산 감기약 8천원도 지출로 기록해',
      );
      expect(cl, hasLength(2));
      // 시각이 알람 절에 남아 있어야 코드 보정(23:30)이 살아난다
      expect(cl[0], contains('11시'));
      expect(cl[0], contains('알람'));
      expect(cl[1], contains('8천원'));
    });

    test('행동 절 없이 끝나는 꼬리 조각은 버린다(미끼 필터)', () {
      expect(actionClauses('오늘 날씨 진짜 좋다'), isEmpty);
      expect(actionClauses('친구는 커피가 5000원이래'), isEmpty);
    });

    test('행동 절이 2개면 2개로 분리된다', () {
      final cl = actionClauses('내일 오후 2시에 병원 예약 잡고 어제 약값 12000원도 기록해줘');
      expect(cl, hasLength(2));
    });
  });

  group('clauseQualifies — 미끼 절 필터', () {
    test('행동 동사가 있는 절만 자격', () {
      expect(clauseQualifies('어제 약값 12000원도 기록해줘'), isTrue);
      expect(clauseQualifies('내일 오후 2시에 병원 예약 잡고'), isTrue);
      // 의도 신호(원)는 있지만 행동 동사가 없는 서술 절
      expect(clauseQualifies('친구는 커피가 5000원이래'), isFalse);
      // 의도 신호 자체가 없는 잡담
      expect(clauseQualifies('오늘 날씨 진짜 좋다'), isFalse);
    });
  });

  group('koreanAmountValues — 본문 금액 근거 집합', () {
    test('여러 금액 표현을 모두 값으로 변환', () {
      expect(koreanAmountValues('45,000원짜리를 31,500원에 샀어'), {45000, 31500});
      expect(koreanAmountValues('총 36,000원 나왔는데 내 몫 만 2천원'), {36000, 12000});
    });

    test('금액 표현이 없으면 빈 집합 — 시각은 금액이 아니다', () {
      expect(koreanAmountValues('오후 3시에 갔다가 5시에 나온 미용실'), isEmpty);
    });
  });

  group('clauseHasContent — 재지시 꼬리 절 판별', () {
    test('금액·시각·날짜가 있으면 내용 절', () {
      expect(clauseHasContent('어제 약값 12000원도 기록해줘'), isTrue);
      expect(clauseHasContent('내일 오후 2시에 병원 예약 잡고'), isTrue);
    });

    test('앞 절을 다시 지시하기만 하는 절은 내용 없음', () {
      // 이런 절을 개별 파싱하면 근거 없는 금액의 유령 호출이 나온다.
      expect(clauseHasContent('실제 결제한 금액으로 가계부에 올려줘'), isFalse);
      expect(clauseHasContent('수입으로 넣어줘'), isFalse);
    });
  });
}
