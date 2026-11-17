// 같은 대화를 다시 넣었을 때 — 이미 저장된 기록과 겹치는 후보는 '이미 있어요'로 두고 선택을 푼다
// (11-17 리허설 관찰 2: 관람객마다 같은 대화로 저장하면 강남역 약속이 쌓였다).
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/chat/data/chat_plan.dart';
import 'package:daily_app/features/chat/data/chat_transcript.dart';
import 'package:daily_app/features/chat/widgets/chat_import.dart';
import 'package:daily_app/features/chat/widgets/chat_preview_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

final _chat = ChatTranscript(const [
  ChatMessage(
    index: 0,
    speaker: ChatSpeaker.other,
    name: '민지',
    day: '2026-11-16',
    text: 'ㅇㅋ 일요일 7시 강남역',
  ),
  ChatMessage(index: 1, speaker: ChatSpeaker.me, day: '2026-11-16', text: '콜'),
  ChatMessage(
    index: 2,
    speaker: ChatSpeaker.other,
    name: '민지',
    day: '2026-11-16',
    text: '어제 저녁 6만원 나왔어 3명이니까 보내줘',
  ),
  ChatMessage(
    index: 3,
    speaker: ChatSpeaker.me,
    day: '2026-11-16',
    text: '보냈어!',
  ),
], origin: ChatOrigin.text);

final _response = {
  'success': true,
  'functions_called': [
    {
      'name': 'chat_event',
      'arguments': {
        'title': '강남역 약속',
        'date_phrase': '일요일',
        'time': '19:00',
        'evidence': [0, 1],
      },
    },
    {
      'name': 'chat_money',
      'arguments': {
        'kind': 'expense',
        'amount': 20000,
        'title': '저녁 더치페이',
        'date_phrase': '',
        'evidence': [2, 3],
      },
    },
  ],
};

void main() {
  final plan = planFromChat(_response, _chat, now: DateTime(2026, 11, 17));

  test('같은 날·같은 시각·같은 것을 가리키는 제목의 일정, 같은 날·같은 금액의 지출은 이미 있다', () {
    expect(plan.items.map((e) => e.date), ['2026-11-22', '2026-11-16']);
    // 스크린샷으로 넣어 제목이 '강남역 저녁'이었어도 같은 약속이다.
    expect(
      existingItems(
        plan,
        events: [
          {'title': '강남역 저녁', 'date': '2026-11-22', 'time': '19:00'},
        ],
        expenses: [
          {'amount': 20000.0, 'date': '2026-11-16'},
        ],
      ),
      {0, 1},
    );
  });

  test('시각·날짜·금액이 다르거나 다른 일정이면 이미 있는 것이 아니다', () {
    expect(
      existingItems(
        plan,
        events: [
          {'title': '강남역 약속', 'date': '2026-11-22', 'time': '18:00'},
          {'title': '치과', 'date': '2026-11-22', 'time': '19:00'},
          {'title': '강남역 약속', 'date': '2026-11-23', 'time': '19:00'},
        ],
        expenses: [
          {'amount': 20000.0, 'date': '2026-11-15'},
          {'amount': 25000.0, 'date': '2026-11-16'},
        ],
        incomes: [
          {'amount': 20000.0, 'date': '2026-11-16'}, // 수입은 지출과 따로 본다
        ],
      ),
      isEmpty,
    );
  });

  testWidgets('미리보기는 이미 있는 후보를 표시하고 선택을 풀어, 다시 저장하지 않게 한다', (tester) async {
    List<Map<String, dynamic>>? got;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => got = await ChatPreviewSheet.show(
                context,
                transcript: _chat,
                baseDay: '2026-11-17',
                replan: (day) => planFromChat(_response, _chat, baseDay: day),
                findExisting: (p) async => {0},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('이미 있어요'), findsOneWidget);
    expect(
      find.text(keepAll('이미 저장된 1개는 선택을 풀어 두었어요. 다시 넣으려면 골라 주세요.')),
      findsOneWidget,
    );
    await tester.tap(find.text('1개 저장'));
    await tester.pumpAndSettle();
    expect(got!.single['name'], 'add_expense');
  });

  group('기기 기록과 맞대기', () {
    setUpAll(() {
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
    });
    setUp(() async {
      SharedPreferences.setMockInitialValues({});
      await DatabaseHelper.resetForTest();
    });

    test('저장한 약속과 지출을 읽어 같은 대화의 후보를 이미 있다고 본다', () async {
      final c = ProviderContainer();
      addTearDown(c.dispose);
      final lookup = c.read(chatExistingLookupProvider);
      expect(await lookup(plan), isEmpty);

      await c
          .read(calendarRepositoryProvider)
          .insertEvent(title: '강남역 저녁', date: '2026-11-22', time: '19:00');
      expect(await lookup(plan), {0});
      await c
          .read(expensesRepositoryProvider)
          .insertExpense(amount: 20000, date: '2026-11-16', source: 'chat');
      expect(await lookup(plan), {0, 1});
    });
  });
}
