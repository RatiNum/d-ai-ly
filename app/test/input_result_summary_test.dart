// 입력바 결과 문구 — 모델의 말이 아니라 저장된 값으로 "무엇이 저장됐는지"를 한 줄로.
//
// 예전엔 "처리했어요!" 뿐이라 알람 시각처럼 저장된 내용을 화면을 열어 봐야 알았다
// (10-06 리허설). 문구 조립은 빈 자리·중복 단어('지출 4,000원 지출')가 생기기 쉬워
// 종류마다 고정한다.
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/data/input_result_summary.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final ko = lookupAppLocalizations(const Locale('ko'));
  final en = lookupAppLocalizations(const Locale('en'));
  // 2026-10-10(토) 오전 9시 — 내일 10-11(일), 모레 10-12(월).
  final now = DateTime(2026, 10, 10, 9);

  String? sumKo(List<AppliedRecord> rs) =>
      summarizeApplied(rs, ko, korean: true, now: now);
  String? sumEn(List<AppliedRecord> rs) =>
      summarizeApplied(rs, en, korean: false, now: now);

  AppliedRecord cal(
    String title, {
    String? date,
    String? time,
    String? repeat,
  }) => AppliedRecord(
    kind: 'calendar',
    id: 1,
    title: title,
    date: date,
    time: time,
    repeat: repeat,
    undoable: repeat == null,
  );

  AppliedRecord alarm({
    String? title,
    String time = '07:00',
    String? date,
    String? repeat,
  }) => AppliedRecord(
    kind: 'alarm',
    id: 42,
    title: title,
    date: date,
    time: time,
    repeat: repeat,
  );

  group('일정 한 건', () {
    test('오늘·내일·모레는 말로', () {
      expect(
        sumKo([cal('치과', date: '2026-10-10', time: '15:00')]),
        '오늘 오후 3:00 치과 일정을 넣었어요',
      );
      expect(
        sumKo([cal('치과', date: '2026-10-11', time: '15:00')]),
        '내일 오후 3:00 치과 일정을 넣었어요',
      );
      expect(
        sumKo([cal('치과', date: '2026-10-12', time: '15:00')]),
        '모레 오후 3:00 치과 일정을 넣었어요',
      );
      expect(
        sumEn([cal('Dentist', date: '2026-10-11', time: '15:00')]),
        'Added Dentist tomorrow 3:00 PM',
      );
    });

    test('그 밖의 날은 월·일(요일), 다른 해면 연도까지', () {
      expect(
        sumKo([cal('면접', date: '2026-10-14', time: '10:30')]),
        '10월 14일(수) 오전 10:30 면접 일정을 넣었어요',
      );
      expect(
        sumKo([cal('신년회', date: '2027-01-05', time: '19:00')]),
        '2027년 1월 5일(화) 오후 7:00 신년회 일정을 넣었어요',
      );
      expect(
        sumEn([cal('Interview', date: '2026-10-14', time: '10:30')]),
        'Added Interview Oct 14 (Wed) 10:30 AM',
      );
      expect(
        sumEn([cal('Party', date: '2027-01-05', time: '19:00')]),
        'Added Party Jan 5 (Tue), 2027 7:00 PM',
      );
    });

    test('자정·정오는 12시로(0시·12시가 아니다)', () {
      expect(
        sumKo([cal('출발', date: '2026-10-11', time: '00:00')]),
        '내일 오전 12:00 출발 일정을 넣었어요',
      );
      expect(
        sumKo([cal('점심', date: '2026-10-11', time: '12:00')]),
        '내일 오후 12:00 점심 일정을 넣었어요',
      );
    });

    test('시각 없는(종일) 일정은 빈 자리 공백이 겹치지 않는다', () {
      expect(sumKo([cal('가족 모임', date: '2026-10-11')]), '내일 가족 모임 일정을 넣었어요');
      expect(
        sumEn([cal('Family day', date: '2026-10-11')]),
        'Added Family day tomorrow',
      );
    });

    test('반복 일정 — 매주 요일·매일·매달 날짜', () {
      expect(
        sumKo([
          cal('팀 회의', date: '2026-10-12', time: '09:00', repeat: 'weekly'),
        ]),
        '매주 월요일 오전 9:00 팀 회의 일정을 넣었어요',
      );
      expect(
        sumKo([
          cal('스트레칭', date: '2026-10-10', time: '07:00', repeat: 'daily'),
        ]),
        '매일 오전 7:00 스트레칭 일정을 넣었어요',
      );
      expect(
        sumKo([
          cal('월세', date: '2026-10-25', time: '10:00', repeat: 'monthly'),
        ]),
        '매달 25일 오전 10:00 월세 일정을 넣었어요',
      );
      expect(
        sumEn([
          cal('Team sync', date: '2026-10-12', time: '09:00', repeat: 'weekly'),
        ]),
        'Added Team sync every Mon 9:00 AM',
      );
      expect(
        sumEn([cal('Rent', date: '2026-10-25', repeat: 'monthly')]),
        'Added Rent monthly on day 25',
      );
    });
  });

  group('지출·수입', () {
    test('오늘 지출은 날짜를 말하지 않는다(date null·오늘 날짜 모두)', () {
      const r = AppliedRecord(
        kind: 'expense',
        id: 1,
        title: '스타벅스',
        amount: 4500,
      );
      expect(sumKo([r]), '스타벅스 4,500원 지출을 기록했어요');
      expect(
        sumKo([
          const AppliedRecord(
            kind: 'expense',
            id: 1,
            title: '스타벅스',
            date: '2026-10-10',
            amount: 4500,
          ),
        ]),
        '스타벅스 4,500원 지출을 기록했어요',
      );
      expect(sumEn([r]), 'Logged 스타벅스 ₩4,500 expense');
    });

    test('어제 지출은 어제라고 말한다', () {
      const r = AppliedRecord(
        kind: 'expense',
        id: 1,
        title: '편의점',
        date: '2026-10-09',
        amount: 12000,
      );
      expect(sumKo([r]), '어제 편의점 12,000원 지출을 기록했어요');
      expect(sumEn([r]), 'Logged 편의점 ₩12,000 expense yesterday');
    });

    test('사용처·분류가 없어도 "지출 … 지출"이 되지 않는다', () {
      const r = AppliedRecord(kind: 'expense', id: 1, amount: 4000);
      final s = sumKo([r])!;
      expect(s, '4,000원 지출을 기록했어요');
      expect('지출'.allMatches(s).length, 1);
      expect(sumEn([r]), 'Logged ₩4,000 expense');
    });

    test('수입 — 분류가 있으면 앞에, 없으면 금액만', () {
      expect(
        sumKo([
          const AppliedRecord(
            kind: 'income',
            id: 1,
            title: '월급',
            amount: 3000000,
          ),
        ]),
        '월급 3,000,000원 수입을 기록했어요',
      );
      expect(
        sumKo([const AppliedRecord(kind: 'income', id: 1, amount: 50000)]),
        '50,000원 수입을 기록했어요',
      );
      expect(
        sumEn([
          const AppliedRecord(
            kind: 'income',
            id: 1,
            title: 'Salary',
            amount: 3000000,
          ),
        ]),
        'Logged Salary ₩3,000,000 income',
      );
    });
  });

  group('알람', () {
    test('라벨 없음(기본 라벨)·라벨 있음', () {
      expect(sumKo([alarm()]), '오전 7:00 알람을 맞췄어요');
      expect(sumKo([alarm(title: '기상')]), "오전 7:00 '기상' 알람을 맞췄어요");
      expect(sumEn([alarm()]), 'Alarm set for 7:00 AM');
      expect(
        sumEn([alarm(title: 'Wake up')]),
        "Alarm 'Wake up' set for 7:00 AM",
      );
    });

    test('매일·평일·특정 요일', () {
      expect(sumKo([alarm(repeat: 'daily')]), '매일 오전 7:00 알람을 맞췄어요');
      expect(sumKo([alarm(repeat: 'weekdays')]), '평일 오전 7:00 알람을 맞췄어요');
      expect(sumKo([alarm(repeat: '월,수,금')]), '매주 월·수·금 오전 7:00 알람을 맞췄어요');
      // 한 요일이면 일정 반복과 같은 꼴.
      expect(sumKo([alarm(repeat: 'sat')]), '매주 토요일 오전 7:00 알람을 맞췄어요');
      expect(
        sumEn([alarm(repeat: 'daily')]),
        'Alarm set for every day 7:00 AM',
      );
      expect(
        sumEn([alarm(repeat: 'weekdays')]),
        'Alarm set for weekdays 7:00 AM',
      );
      expect(
        sumEn([alarm(repeat: 'mon,wed,fri')]),
        'Alarm set for every Mon/Wed/Fri 7:00 AM',
      );
    });

    test('날짜 있는 한 번짜리 알람은 그 날을 말한다', () {
      expect(
        sumKo([alarm(title: '면접 전날', date: '2026-10-19', time: '20:00')]),
        "10월 19일(월) 오후 8:00 '면접 전날' 알람을 맞췄어요",
      );
      expect(
        sumKo([alarm(date: '2026-10-11', time: '06:30')]),
        '내일 오전 6:30 알람을 맞췄어요',
      );
    });
  });

  group('기분·할 일·목표', () {
    test('기분', () {
      expect(sumKo([const AppliedRecord(kind: 'mood', id: 1)]), '오늘 기분을 기록했어요');
      expect(
        sumEn([const AppliedRecord(kind: 'mood', id: 1)]),
        "Logged today's mood",
      );
    });

    test('할 일 완료', () {
      const r = AppliedRecord(kind: 'task', id: 3, title: '스트레칭', goalId: 1);
      expect(sumKo([r]), "'스트레칭' 할 일을 완료로 표시했어요");
      expect(sumEn([r]), "Marked '스트레칭' as done");
    });

    test('목표만 있으면 null — 확정 시트가 이미 보여 줬다', () {
      const goal = AppliedRecord(
        kind: 'goal',
        title: '토익 800',
        undoable: false,
      );
      expect(sumKo([goal]), isNull);
      // 목표 + 한 건이면 그 한 건의 문장이다(여러 건 목록이 아니다).
      expect(
        sumKo([goal, const AppliedRecord(kind: 'mood', id: 1)]),
        '오늘 기분을 기록했어요',
      );
    });

    test('빈 목록은 null(호출부가 예전 문구를 쓴다)', () {
      expect(sumKo(const []), isNull);
      expect(sumEn(const []), isNull);
    });
  });

  group('여러 건', () {
    const expense = AppliedRecord(
      kind: 'expense',
      id: 2,
      title: '스타벅스',
      amount: 4500,
    );

    test('두 건은 건수와 짧은 목록', () {
      final rs = [cal('치과', date: '2026-10-11', time: '15:00'), expense];
      expect(sumKo(rs), '2건을 저장했어요 · 내일 오후 3:00 치과, 스타벅스 4,500원');
      expect(
        sumEn([cal('Dentist', date: '2026-10-11', time: '15:00'), expense]),
        'Saved 2 items · tomorrow 3:00 PM Dentist, 스타벅스 ₩4,500',
      );
    });

    test('다섯 건은 셋까지 보이고 "외 2건"', () {
      final rs = [
        cal('치과', date: '2026-10-11', time: '15:00'),
        expense,
        alarm(),
        const AppliedRecord(kind: 'mood', id: 4),
        const AppliedRecord(kind: 'task', id: 5, title: '독서'),
      ];
      expect(
        sumKo(rs),
        '5건을 저장했어요 · 내일 오후 3:00 치과, 스타벅스 4,500원, 오전 7:00 알람 외 2건',
      );
      expect(
        sumEn(rs),
        'Saved 5 items · tomorrow 3:00 PM 치과, 스타벅스 ₩4,500, alarm 7:00 AM +2 more',
      );
    });

    test('짧은 꼴 — 이름 없는 돈은 분류 이름, 기분·할 일·종일 일정', () {
      final rs = [
        const AppliedRecord(kind: 'expense', id: 1, amount: 4000),
        const AppliedRecord(kind: 'income', id: 2, amount: 50000),
        const AppliedRecord(kind: 'task', id: 3, title: '독서'),
      ];
      expect(sumKo(rs), '3건을 저장했어요 · 지출 4,000원, 수입 50,000원, 독서 완료');
      expect(
        sumKo([
          cal('가족 모임', date: '2026-10-11'),
          const AppliedRecord(kind: 'mood', id: 2),
        ]),
        '2건을 저장했어요 · 내일 가족 모임, 기분',
      );
    });

    test('목표는 목록과 건수에서 빠진다', () {
      final rs = [
        const AppliedRecord(kind: 'goal', title: '토익', undoable: false),
        cal('치과', date: '2026-10-11', time: '15:00'),
        expense,
      ];
      expect(sumKo(rs), '2건을 저장했어요 · 내일 오후 3:00 치과, 스타벅스 4,500원');
    });
  });

  group('canUndoAll — 전부 깨끗이 지울 수 있을 때만', () {
    test('보통 기록들은 되돌릴 수 있다', () {
      expect(
        canUndoAll([
          cal('치과', date: '2026-10-11', time: '15:00'),
          const AppliedRecord(kind: 'expense', id: 2, amount: 4500),
          alarm(),
          const AppliedRecord(kind: 'mood', id: 4),
        ]),
        isTrue,
      );
    });

    test('빈 목록은 되돌릴 것이 없다', () {
      expect(canUndoAll(const []), isFalse);
    });

    test('반복 일정이 하나라도 끼면 안 된다', () {
      expect(
        canUndoAll([
          cal('팀 회의', date: '2026-10-12', time: '09:00', repeat: 'weekly'),
        ]),
        isFalse,
      );
      expect(
        canUndoAll([
          const AppliedRecord(kind: 'mood', id: 1),
          cal('팀 회의', date: '2026-10-12', time: '09:00', repeat: 'weekly'),
        ]),
        isFalse,
      );
    });

    test('저축 목표에 배분된 수입·목표·id 모르는 기록', () {
      expect(
        canUndoAll([
          const AppliedRecord(
            kind: 'income',
            id: 1,
            amount: 3000000,
            undoable: false,
          ),
        ]),
        isFalse,
      );
      expect(
        canUndoAll([
          const AppliedRecord(kind: 'goal', title: '토익', undoable: false),
        ]),
        isFalse,
      );
      expect(
        canUndoAll([const AppliedRecord(kind: 'task', title: '독서')]),
        isFalse,
        reason: 'id 가 없으면 지울 행을 모른다',
      );
    });
  });

  group('리뷰에서 나온 경우', () {
    test('매달 받는 수입은 날을 함께 말한다', () {
      const r = AppliedRecord(
        kind: 'income',
        id: 1,
        title: '월급',
        amount: 3000000,
        recurDay: 25,
      );
      expect(sumKo([r]), '매달 25일 월급 3,000,000원 수입을 기록했어요');
    });

    test('여러 건 목록에서도 오늘이 아닌 지출은 날짜를 붙인다', () {
      expect(
        sumKo([
          const AppliedRecord(
            kind: 'expense',
            id: 1,
            amount: 50000,
            date: '2026-10-09',
          ),
          const AppliedRecord(kind: 'mood', id: 2),
        ]),
        '2건을 저장했어요 · 어제 지출 50,000원, 기분',
      );
    });
  });
}
