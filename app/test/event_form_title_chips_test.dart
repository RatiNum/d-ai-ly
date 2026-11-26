// 일정 폼의 제목 칸 아래 자주 쓰는 제목 칩 — 누르면 제목을 채우고 평소 길이 칩도 따라온다.
// 추가 모드에만, 배운 것이 없으면 없다. 320dp·200% 에서도 넘치지 않는다.
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/clock_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _Calendar extends CalendarRepository {
  final inserted = <Map<String, Object?>>[];

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async {
    inserted.add({'title': title, 'time': time, 'end_time': endTime});
    return inserted.length;
  }
}

class _Titles extends EventTitlesLearning {
  const _Titles(this.titles);

  final List<String> titles;

  @override
  Future<List<String>> frequent() async => titles;
}

class _Lengths extends EventDurationLearning {
  const _Lengths(this.lengths);

  final EventLengths lengths;

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => lengths;
}

late _Calendar _cal;

Future<void> _open(
  WidgetTester tester, {
  List<String> titles = const ['팀 회의', '헬스', '치과'],
  EventLengths lengths = const EventLengths(),
  TimeOfDay? initialTime,
  Map<String, dynamic>? event,
  Size size = const Size(420, 1000),
  double textScale = 1,
  ThemeData? theme,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        calendarRepositoryProvider.overrideWithValue(_cal),
        eventTitlesLearningProvider.overrideWithValue(_Titles(titles)),
        eventDurationLearningProvider.overrideWithValue(_Lengths(lengths)),
      ],
      child: MaterialApp(
        theme: theme ?? AppTheme.light(),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(textScale)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => EventFormSheet.show(
                context,
                initialTime: initialTime,
                event: event,
              ),
              child: const Text('열기'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('열기'));
  await tester.pumpAndSettle();
}

Finder _chip(String label) => find.widgetWithText(ChoiceChip, label);

bool _selected(WidgetTester tester, String label) =>
    tester.widget<ChoiceChip>(_chip(label)).selected;

String _titleText(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).first).controller!.text;

void main() {
  setUp(() {
    _cal = _Calendar();
    appClock = () => DateTime(2026, 10, 7, 9);
  });

  tearDown(() => appClock = DateTime.now);

  testWidgets('제목 칸 아래의 칩을 누르면 제목이 채워지고, 친 제목과 같은 칩이 켜진다', (tester) async {
    await _open(tester);
    for (final t in ['팀 회의', '헬스', '치과']) {
      expect(_chip(t), findsOneWidget, reason: t);
      expect(_selected(tester, t), isFalse, reason: t);
    }
    expect(
      tester.getTopLeft(_chip('팀 회의')).dy,
      greaterThan(tester.getBottomLeft(find.byType(TextField).first).dy),
      reason: '칩은 제목 칸 바로 아래',
    );
    await tester.tap(_chip('헬스'));
    await tester.pumpAndSettle();
    expect(_titleText(tester), '헬스');
    expect(_selected(tester, '헬스'), isTrue);
    await tester.enterText(find.byType(TextField).first, '치과');
    await tester.pumpAndSettle();
    expect(_selected(tester, '치과'), isTrue);
    expect(_selected(tester, '헬스'), isFalse);
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(_cal.inserted.single['title'], '치과');
  });

  testWidgets('칩으로 채운 제목의 평소 길이로 끝이 맞춰진다', (tester) async {
    await _open(
      tester,
      initialTime: const TimeOfDay(hour: 7, minute: 0),
      lengths: const EventLengths(byTitle: {'헬스': 90}),
    );
    expect(find.text('~08:00'), findsOneWidget);
    await tester.tap(_chip('헬스'));
    await tester.pumpAndSettle();
    expect(_chip('평소 1시간 30분'), findsOneWidget);
    expect(find.text('~08:30'), findsOneWidget);
    await tester.tap(find.text('저장'));
    await tester.pumpAndSettle();
    expect(_cal.inserted.single, {
      'title': '헬스',
      'time': '07:00',
      'end_time': '08:30',
    });
  });

  testWidgets('배운 제목이 없으면 칩이 없고, 수정 모드에도 없다', (tester) async {
    await _open(tester, titles: const []);
    // 분류 칩(자동·분류마다·없음, 11-26)은 빼고 센다.
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is ChoiceChip &&
            !(w.key is ValueKey<String> &&
                (w.key! as ValueKey<String>).value.startsWith('cat-')),
      ),
      findsNWidgets(7),
      reason: '날짜 셋·반복 넷',
    );
    await _open(
      tester,
      event: const {
        'id': 3,
        'title': '팀 회의',
        'date': '2026-10-07',
        'time': null,
        'repeat': 'none',
        'alarm_yn': 0,
      },
    );
    expect(_chip('헬스'), findsNothing);
    expect(_chip('치과'), findsNothing);
  });

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '320dp·글자 200% ${palette.name} ${dark ? '다크' : '라이트'} 에서 긴 제목 칩도 넘치지 않는다',
        (tester) async {
          await _open(
            tester,
            titles: const ['주간 기획 회의 (마케팅팀과 함께)', '헬스', '치과 정기 검진'],
            size: const Size(320, 640),
            textScale: 2,
            theme: dark
                ? AppTheme.dark(palette: palette)
                : AppTheme.light(palette: palette),
          );
          expect(tester.takeException(), isNull);
          final chip = _chip('주간 기획 회의 (마케팅팀과 함께)');
          await tester.ensureVisible(chip);
          await tester.pumpAndSettle();
          await tester.tap(chip);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(_titleText(tester), '주간 기획 회의 (마케팅팀과 함께)');
          await tester.ensureVisible(find.text('저장'));
          await tester.pumpAndSettle();
          expect(find.text('저장').hitTestable(), findsOneWidget);
        },
      );
    }
  }
}
