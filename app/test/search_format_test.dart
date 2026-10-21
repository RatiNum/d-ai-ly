// 검색 결과 표시 — 금액은 '50,000원', 날짜는 '10월 5일 (월)'·오늘/어제/내일, 일정은 시각까지,
// 목표는 상태 이름으로. 한국어와 영어 둘 다.
import 'package:daily_app/features/search/data/search_repository.dart';
import 'package:daily_app/features/search/presentation/search_format.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';

void main() {
  setUpAll(() async {
    await initializeDateFormatting('ko');
    await initializeDateFormatting('en');
  });

  final ko = lookupAppLocalizations(const Locale('ko'));
  final en = lookupAppLocalizations(const Locale('en'));
  // 2026-10-21 (수)
  final today = DateTime(2026, 10, 21);

  String sub(AppLocalizations l, SearchHit h, String locale) =>
      searchHitSubtitle(l, h, today: today, locale: locale);

  test('날짜 — 오늘·어제·내일은 말로, 그 밖은 짧은 날짜, 올해가 아니면 연도까지', () {
    String ko1(String d) => searchDateLabel(ko, d, today: today, locale: 'ko');
    String en1(String d) => searchDateLabel(en, d, today: today, locale: 'en');
    expect(ko1('2026-10-21'), '오늘');
    expect(ko1('2026-10-20'), '어제');
    expect(ko1('2026-10-22'), '내일');
    expect(ko1('2026-10-05'), '10월 5일 (월)');
    expect(ko1('2025-12-31'), '2025년 12월 31일 (수)');
    expect(en1('2026-10-21'), 'Today');
    expect(en1('2026-10-20'), 'Yesterday');
    expect(en1('2026-10-22'), 'Tomorrow');
    expect(en1('2026-10-05'), 'Mon, Oct 5');
    expect(en1('2025-12-31'), 'Wed, Dec 31, 2025');
  });

  test('지출·수입 — 부호 붙은 금액 · 날짜 · 분류(이름이 분류면 한 번만)', () {
    const expense = SearchHit(
      kind: SearchKind.expense,
      id: 1,
      title: '스타벅스 강남점',
      date: '2026-10-05',
      amount: 50000,
      category: '카페',
    );
    expect(sub(ko, expense, 'ko'), '-50,000원 · 10월 5일 (월) · 카페');
    expect(sub(en, expense, 'en'), '-₩50,000 · Mon, Oct 5 · 카페');

    const salary = SearchHit(
      kind: SearchKind.income,
      id: 2,
      title: '월급',
      date: '2026-10-20',
      amount: 3000000,
      category: '월급',
    );
    expect(sub(ko, salary, 'ko'), '+3,000,000원 · 어제');
    expect(sub(en, salary, 'en'), '+₩3,000,000 · Yesterday');

    // 메모·분류가 모두 없으면 이름은 종류 이름.
    const bare = SearchHit(kind: SearchKind.income, id: 3, title: '');
    expect(searchHitTitle(ko, bare), '수입');
    expect(searchHitTitle(en, bare), 'Income');
  });

  // 영어 시각의 AM/PM 앞은 intl 이 넣는 좁은 띄어쓰기(U+202F)다.
  test('일정 — 날짜와 시각(오후 3:00), 종일이면 날짜만', () {
    const meeting = SearchHit(
      kind: SearchKind.event,
      id: 1,
      title: '팀 회의',
      date: '2026-10-28',
      time: '15:00',
    );
    expect(sub(ko, meeting, 'ko'), '10월 28일 (수) 오후 3:00');
    expect(sub(en, meeting, 'en'), 'Wed, Oct 28, 3:00\u202fPM');

    const todayMorning = SearchHit(
      kind: SearchKind.event,
      id: 2,
      title: '병원',
      date: '2026-10-21',
      time: '09:30',
    );
    expect(sub(ko, todayMorning, 'ko'), '오늘 오전 9:30');
    expect(sub(en, todayMorning, 'en'), 'Today, 9:30\u202fAM');

    const allDay = SearchHit(
      kind: SearchKind.event,
      id: 3,
      title: '한글날',
      date: '2026-10-09',
    );
    expect(sub(ko, allDay, 'ko'), '10월 9일 (금)');
  });

  test('목표 — 유형 · 상태 이름(진행 중/완료/시작 전)', () {
    SearchHit goal(String status) => SearchHit(
      kind: SearchKind.goal,
      id: 1,
      title: '정보처리기사 합격',
      status: status,
      goalType: 'project',
    );
    expect(sub(ko, goal('active'), 'ko'), '프로젝트 · 진행 중');
    expect(sub(ko, goal('completed'), 'ko'), '프로젝트 · 완료');
    expect(sub(ko, goal('not_started'), 'ko'), '프로젝트 · 시작 전');
    expect(sub(en, goal('active'), 'en'), 'Project · In progress');
    expect(sub(en, goal('not_started'), 'en'), 'Project · Not started');
  });

  test('할 일 — 예정일 · 완료 · 목표 이름', () {
    const done = SearchHit(
      kind: SearchKind.task,
      id: 1,
      title: '기출문제 1회 풀기',
      date: '2026-10-22',
      goalTitle: '정보처리기사 합격',
      done: true,
    );
    expect(sub(ko, done, 'ko'), '내일 · 완료 · 정보처리기사 합격');
    expect(sub(en, done, 'en'), 'Tomorrow · Completed · 정보처리기사 합격');

    const undated = SearchHit(
      kind: SearchKind.task,
      id: 2,
      title: '교재 고르기',
      goalTitle: '정보처리기사 합격',
    );
    expect(sub(ko, undated, 'ko'), '정보처리기사 합격');
  });

  test('찾은 말 강조 — 대소문자 무시, 여러 번, 없으면 그대로', () {
    const mark = TextStyle(fontWeight: FontWeight.w800);
    List<(String, bool)> spans(String text, String q) => [
      for (final s in highlightMatches(text, q, highlight: mark))
        (s.text!, s.style == mark),
    ];
    expect(spans('스타벅스 강남점', '스타벅'), [('스타벅', true), ('스 강남점', false)]);
    expect(spans('GS25 역삼점', 'gs'), [('GS', true), ('25 역삼점', false)]);
    expect(spans('용돈 받은 용돈', '용돈'), [
      ('용돈', true),
      (' 받은 ', false),
      ('용돈', true),
    ]);
    expect(spans('월급', '편의'), [('월급', false)]);
  });
}
