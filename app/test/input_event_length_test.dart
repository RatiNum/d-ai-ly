// 입력바에서 '3시 팀 회의' — 평소 길이(1시간)로 끝을 채우고, 결과 문구가 밝히고,
// [끝 시각 빼기] 칩이 그 끝만 지운다(macOS 마우스).
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/input/data/applied_record.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => {
    'success': true,
    'message': '처리했어요.',
    'functions_called': [
      {
        'name': 'add_calendar',
        'arguments': {
          'title': '팀 회의',
          if (text.contains('3시')) 'time': '15:00',
          if (text.contains('5시까지')) 'end_time': '17:00',
        },
      },
    ],
  };
}

class _Connected extends ConnectivityService {
  @override
  Future<bool> isConnected() async => true;
}

class _NoModel implements OnDeviceLlm {
  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async => const [];
}

class _Calendar extends CalendarRepository {
  final rows = <int, Map<String, Object?>>{};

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
    final id = rows.length + 1;
    rows[id] = {'title': title, 'date': date, 'time': time, 'end': endTime};
    return id;
  }

  @override
  Future<void> setEndTime(int id, String? endTime) async =>
      rows[id]!['end'] = endTime;
}

/// 배운 길이 '회의' 1시간. [on] 이 거짓이면 꺼진 학습처럼 null.
class _Lengths extends EventDurationLearning {
  _Lengths({this.on = true});

  final bool on;
  final noted = <AppliedRecord>[];

  @override
  Future<EventLengths?> forSentence(String text) async =>
      !on || sentenceSaysLength(text)
      ? null
      : const EventLengths(byWord: {'회의': 60});

  @override
  Future<void> noteFilled(Iterable<AppliedRecord> applied) async =>
      noted.addAll(applied.where((r) => r.usualMinutes != null));
}

void main() {
  late _Calendar calendar;
  late _Lengths lengths;
  final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

  Future<void> pump(WidgetTester tester, {bool on = true}) async {
    SharedPreferences.setMockInitialValues({'input_suggestions': false});
    calendar = _Calendar();
    lengths = _Lengths(on: on);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(_Api()),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          calendarRepositoryProvider.overrideWithValue(calendar),
          eventDurationLearningProvider.overrideWithValue(lengths),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: const Scaffold(bottomNavigationBar: BottomInputBar()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> submit(WidgetTester tester, String text) async {
    await tester.enterText(find.byType(TextField), text);
    await tester.pump(); // 글자가 생겨야 마이크 자리가 보내기로 바뀐다
    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  testWidgets('평소처럼 1시간으로 넣었다고 말하고, [끝 시각 빼기]로 끝만 지운다', (tester) async {
    await pump(tester);
    await submit(tester, '3시 팀 회의');
    final row = calendar.rows[1]!;
    expect(row['time'], '15:00');
    expect(row['end'], '16:00');
    expect(
      find.text(keepAll('오늘 오후 3:00 팀 회의 일정을 평소처럼 1시간으로 넣었어요')),
      findsOneWidget,
    );
    expect(lengths.noted.single.id, 1, reason: '스스로 채운 끝은 학습에서 뺀다');

    await tester.tap(find.text('끝 시각 빼기'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(row['end'], isNull);
    expect(row['time'], '15:00');
    expect(find.text(keepAll('끝 시각을 뺐어요')), findsOneWidget);
    expect(find.text('끝 시각 빼기'), findsNothing);
    expect(find.text('내일로'), findsOneWidget, reason: '날짜 칩은 남는다');
    await tester.pumpAndSettle();
  }, variant: macOS);

  testWidgets('시작 시각이 없으면 끝도 시작도 만들지 않는다', (tester) async {
    await pump(tester);
    await submit(tester, '팀 회의');
    final row = calendar.rows[1]!;
    expect(row['time'], isNull);
    expect(row['end'], isNull);
    expect(find.text('끝 시각 빼기'), findsNothing);
    await tester.pumpAndSettle();
  }, variant: macOS);

  testWidgets('문장이 끝을 말했거나 학습이 꺼져 있으면 예전과 같다', (tester) async {
    await pump(tester);
    await submit(tester, '3시부터 5시까지 팀 회의');
    expect(calendar.rows[1]!['end'], '17:00');
    expect(find.textContaining('평소처럼'), findsNothing);
    expect(find.text('끝 시각 빼기'), findsNothing);
    await tester.pumpAndSettle();

    await pump(tester, on: false);
    await submit(tester, '3시 팀 회의');
    expect(calendar.rows[1]!['end'], isNull);
    expect(find.text(keepAll('오늘 오후 3:00 팀 회의 일정을 넣었어요')), findsOneWidget);
    expect(find.text('끝 시각 빼기'), findsNothing);
    await tester.pumpAndSettle();
  }, variant: macOS);
}
