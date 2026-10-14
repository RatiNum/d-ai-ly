// 원탭 정정 스낵바 — 입력바와 하루 한 줄 일기가 함께 쓴다.
//
// 일기 시트는 저장하자마자 닫힌다. 스낵바 액션은 그 뒤에 눌리므로 시트의 ref 가
// 아니라 컨테이너로 정정해야 한다. 시트를 닫은 뒤 [오전으로] 를 눌러 레코드가
// 뒤집히는지 본다.
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/input/data/ampm_correction.dart';
import 'package:daily_app/features/input/widgets/ampm_correction_snack.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeCalendar extends CalendarRepository {
  final updates = <(int, String?)>[];

  @override
  Future<void> updateEvent(
    int id, {
    String? title,
    String? date,
    String? time,
    bool clearTime = false,
    int? alarmYn,
    String? repeat,
    String? memo,
  }) async {
    updates.add((id, time));
  }
}

class _FakeInteractions extends InteractionRepository {
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => 1;
}

void main() {
  testWidgets('시트가 닫힌 뒤에도 [오전으로] 가 일정을 뒤집는다', (tester) async {
    final calendar = _FakeCalendar();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ampmCorrectionServiceProvider.overrideWithValue(
            AmpmCorrectionService(
              calendar: calendar,
              interactions: _FakeInteractions(),
            ),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  builder: (sheet) => TextButton(
                    onPressed: () {
                      final messenger = ScaffoldMessenger.of(sheet);
                      final container = ProviderScope.containerOf(
                        sheet,
                        listen: false,
                      );
                      final l = AppLocalizations.of(sheet)!;
                      Navigator.of(sheet).pop();
                      showAmpmCorrection(
                        messenger: messenger,
                        container: container,
                        l: l,
                        korean: true,
                        ambiguous: const [
                          AmbiguousTime(
                            kind: 'calendar',
                            id: 7,
                            time: '21:00',
                            label: '회의 준비',
                          ),
                        ],
                        inputText: '내일 9시 회의 준비 좀 힘들다',
                      );
                    },
                    child: const Text('save'),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    expect(find.text('save'), findsNothing, reason: '시트는 닫혔다');
    expect(find.text(keepAll('9시를 오후로 등록했어요')), findsOneWidget);

    await tester.tap(find.text('오전으로'));
    await tester.pumpAndSettle();
    expect(calendar.updates, [(7, '09:00')]);
    expect(find.textContaining(keepAll('09:00')), findsOneWidget);
  });

  testWidgets('알람을 다시 맞추지 못하면 바꿨다고 하지 않고 오류를 알린다', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          ampmCorrectionServiceProvider.overrideWithValue(
            AmpmCorrectionService(
              calendar: _FakeCalendar(),
              interactions: _FakeInteractions(),
              scheduleAlarm:
                  ({
                    required id,
                    required label,
                    required time,
                    repeat,
                  }) async => false,
              scheduleAlarmOnce:
                  ({required id, required label, required when}) async => false,
            ),
          ),
        ],
        child: MaterialApp(
          locale: const Locale('ko'),
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showAmpmCorrection(
                  messenger: ScaffoldMessenger.of(context),
                  container: ProviderScope.containerOf(context, listen: false),
                  l: AppLocalizations.of(context)!,
                  korean: true,
                  ambiguous: const [
                    AmbiguousTime(
                      kind: 'alarm',
                      id: 9,
                      time: '20:00',
                      label: '면접 전날',
                      date: '2099-10-19',
                    ),
                  ],
                  inputText: '하루 전 8시에 알림',
                ),
                child: const Text('save'),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('save'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('오전으로'));
    await tester.pumpAndSettle();
    expect(find.textContaining('바꿨어요'), findsNothing);
    expect(find.text(keepAll('오류가 발생했어요. 다시 시도해 주세요.')), findsOneWidget);
  });
}
