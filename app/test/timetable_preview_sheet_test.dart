// 시간표 미리보기 시트 — 기본 전부 선택, 해제한 수업은 돌려주지 않는다.
import 'package:daily_app/features/calendar/data/timetable_grid.dart';
import 'package:daily_app/features/calendar/widgets/timetable_preview_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('고른 수업만 돌려주고, 요일·시각·강의실을 보여 준다', (tester) async {
    List<TimetableEntry>? got;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async {
                got = await TimetablePreviewSheet.show(context, const [
                  TimetableEntry(
                    title: '자료구조',
                    weekday: 1,
                    start: '09:00',
                    detail: '공학관 301',
                  ),
                  TimetableEntry(title: '운영체제', weekday: 2, start: '10:30'),
                ]);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('월 09:00 · 공학관 301'), findsOneWidget);
    expect(find.text('2개 저장'), findsOneWidget);
    await tester.tap(find.text('운영체제'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1개 저장'));
    await tester.pumpAndSettle();
    expect(got!.map((e) => e.title), ['자료구조']);
  });
}
