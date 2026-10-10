// 일정 사진 → 저장 후보: 격자면 기기에서, 아니면 텍스트만 서버로(서버는 가짜).
import 'package:daily_app/features/calendar/data/schedule_photo.dart';
import 'package:daily_app/features/calendar/data/timetable_grid.dart';
import 'package:daily_app/features/calendar/widgets/schedule_preview_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

List<OcrBox> _grid() {
  OcrBox at(String t, double cx, double top, {double w = 40}) =>
      OcrBox(t, cx - w / 2, top, w, 12);
  return [
    for (final (i, d) in ['월', '화', '수', '목', '금'].indexed)
      at(d, 100 + 80.0 * i, 10),
    for (var k = 0; k < 6; k++) at('${9 + k}', 30, 44 + 60.0 * k, w: 16),
    at('자료구조', 100, 54),
    at('공학관 301', 100, 68),
  ];
}

void main() {
  final wed = DateTime(2026, 10, 7);

  test('격자면 서버를 부르지 않고 매주 반복 호출을 만든다', () async {
    var called = false;
    final plan = await planSchedulePhoto(
      boxes: _grid(),
      text: '월 화 수 목 금\n9 자료구조',
      serverParse: (_) async {
        called = true;
        return {};
      },
      now: wed,
    );
    expect(called, isFalse);
    expect(plan.source, SchedulePhotoSource.grid);
    expect(plan.items.single.title, '자료구조');
    expect(plan.items.single.weekday, 1);
    expect((plan.calls.single['arguments'] as Map)['repeat'], 'weekly');
    expect((plan.calls.single['arguments'] as Map)['date'], '2026-10-12');
  });

  test('격자가 아니면 텍스트만 서버로 — add_calendar 만, 제목·날짜 없는 건 버림, 연도 보정', () async {
    String? sent;
    final plan = await planSchedulePhoto(
      boxes: const [OcrBox('2026 학술제', 0, 0, 100, 20)],
      text: '학술제 10월 15일 오후 2시\n중간고사 10/20~10/24',
      serverParse: (t) async {
        sent = t;
        return {
          'success': true,
          'functions_called': [
            {
              'name': 'add_calendar',
              'arguments': {
                'title': '학술제',
                'date': '2026-10-15',
                'time': '14:00',
              },
            },
            {
              'name': 'add_calendar',
              'arguments': {'title': '중간고사 기간', 'date': '2025-10-20'},
            },
            {
              'name': 'add_calendar',
              'arguments': {'title': '', 'date': '2026-10-21'},
            },
            {
              'name': 'add_expense',
              'arguments': {'amount': 5000},
            },
          ],
        };
      },
      now: wed,
    );
    expect(sent, contains('학술제'));
    expect(plan.source, SchedulePhotoSource.server);
    expect(plan.items.map((e) => '${e.title} ${e.date} ${e.start}'), [
      '학술제 2026-10-15 14:00',
      '중간고사 기간 2026-10-20 null',
    ]);
    expect(plan.pick([1]).single['arguments'], {
      'title': '중간고사 기간',
      'date': '2026-10-20',
    });
  });

  test('서버가 거절하거나 일정이 없으면 빈 계획과 안내 문구', () async {
    final rejected = await planSchedulePhoto(
      boxes: const [],
      text: '아무 글자',
      serverParse: (_) async => {
        'success': false,
        'message': '사진에서 일정을 읽지 못했어요.',
      },
    );
    expect(rejected.items, isEmpty);
    expect(rejected.message, '사진에서 일정을 읽지 못했어요.');
    final empty = await planSchedulePhoto(
      boxes: const [],
      text: '',
      serverParse: (_) async => fail('빈 텍스트는 보내지 않는다'),
    );
    expect(empty.source, SchedulePhotoSource.none);
  });

  testWidgets('미리보기: 고른 번호만 돌려주고, 시간 없는 수업을 알린다', (tester) async {
    List<int>? got;
    const plan = SchedulePhotoPlan(
      source: SchedulePhotoSource.grid,
      items: [
        SchedulePreviewItem(
          title: '소프트웨어공학',
          weekday: 1,
          start: '10:00',
          end: '12:00',
          detail: 'T0801',
        ),
        SchedulePreviewItem(title: '정보보안', weekday: 5, start: '14:00'),
      ],
      calls: [{}, {}],
      untimed: ['협상의기술'],
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  got = await SchedulePreviewSheet.show(context, plan),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('월 10:00~12:00 · T0801'), findsOneWidget);
    expect(find.text('금 14:00'), findsOneWidget);
    expect(find.textContaining(keepAll('협상의기술')), findsOneWidget);
    await tester.tap(find.text('정보보안'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1개 저장'));
    await tester.pumpAndSettle();
    expect(got, [0]);
  });

  testWidgets('날짜 일정은 월/일로 보인다', (tester) async {
    const plan = SchedulePhotoPlan(
      source: SchedulePhotoSource.server,
      items: [
        SchedulePreviewItem(
          title: '학술제',
          weekday: null,
          date: '2026-10-15',
          start: '14:00',
        ),
      ],
      calls: [{}],
    );
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => SchedulePreviewSheet.show(context, plan),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('사진에서 찾은 일정'), findsOneWidget);
    expect(find.text('10/15 14:00'), findsOneWidget);
  });

  test('linesText — 같은 줄은 왼쪽부터 이어 읽는다', () {
    expect(
      linesText(const [
        OcrBox('오후 2시', 120, 31, 60, 14),
        OcrBox('학술제', 0, 0, 60, 14),
        OcrBox('10월 15일', 0, 30, 80, 14),
      ]),
      '학술제\n10월 15일 오후 2시',
    );
  });
}
