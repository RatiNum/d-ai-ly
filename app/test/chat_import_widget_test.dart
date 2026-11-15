// 대화 읽기 화면 — 미리보기(근거 메시지·검증 문구·기준 날짜)와 '누가 나인가요' 흐름.
import 'package:daily_app/features/chat/data/chat_plan.dart';
import 'package:daily_app/features/chat/data/chat_prefs.dart';
import 'package:daily_app/features/chat/data/chat_transcript.dart';
import 'package:daily_app/features/chat/widgets/chat_import.dart';
import 'package:daily_app/features/chat/widgets/chat_preview_sheet.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Ports implements ChatImportPorts {
  ChatTranscript? sent;
  Map<String, dynamic> reply = {
    'success': true,
    'functions_called': [],
    'message': '',
  };

  @override
  Future<List<String>> pickScreenshots() async => const [];

  @override
  Future<ChatTranscript> readScreenshot(String path) async =>
      const ChatTranscript([], origin: ChatOrigin.screenshot);

  @override
  Future<Map<String, dynamic>> parse(ChatTranscript t) async {
    sent = t;
    return reply;
  }
}

Widget _app(
  Widget Function(BuildContext, WidgetRef) build, {
  List<Override> overrides = const [],
}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    locale: const Locale('ko'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    home: Consumer(
      builder: (context, ref, _) =>
          Scaffold(body: Center(child: build(context, ref))),
    ),
  ),
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  final undated = ChatTranscript(const [
    ChatMessage(
      index: 0,
      speaker: ChatSpeaker.other,
      name: '민지',
      text: '내일 3시 어때',
    ),
    ChatMessage(index: 1, speaker: ChatSpeaker.me, text: '좋아'),
    ChatMessage(
      index: 2,
      speaker: ChatSpeaker.other,
      name: '민지',
      text: '저녁 6만원 3명이니까 보내줘',
    ),
    ChatMessage(index: 3, speaker: ChatSpeaker.me, text: '보냈어'),
  ], origin: ChatOrigin.text);

  final response = {
    'success': true,
    'functions_called': [
      {
        'name': 'chat_event',
        'arguments': {
          'title': '카페',
          'date_phrase': '내일',
          'time': '18:00',
          'evidence': [0, 1],
        },
      },
      {
        'name': 'chat_money',
        'arguments': {
          'kind': 'expense',
          'amount': 20000,
          'title': '저녁 정산',
          'evidence': [2, 3],
        },
      },
    ],
  };

  testWidgets('미리보기는 근거 메시지와 검증 문구를 보여 주고, 고른 호출만 돌려준다', (tester) async {
    List<Map<String, dynamic>>? got;
    final asked = <String>[];
    await tester.pumpWidget(
      _app(
        (context, ref) => TextButton(
          onPressed: () async => got = await ChatPreviewSheet.show(
            context,
            transcript: undated,
            baseDay: '2026-11-15',
            replan: (day) {
              asked.add(day);
              return planFromChat(response, undated, baseDay: day);
            },
          ),
          child: const Text('open'),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    expect(find.text('대화에서 찾은 기록'), findsOneWidget);
    expect(find.text('11/16 종일'), findsOneWidget);
    expect(find.text('민지: 내일 3시 어때'), findsOneWidget);
    expect(find.text('나: 좋아'), findsOneWidget);
    expect(find.text(keepAll('대화에 없는 시각 18:00을 지우고 종일로 두었어요')), findsOneWidget);
    expect(find.text(keepAll('총 60,000원을 3명으로 나눈 몫이에요')), findsOneWidget);
    expect(find.text(keepAll('대화에 날짜가 없어 11/15을 기준으로 계산했어요.')), findsOneWidget);
    expect(asked, ['2026-11-15']);

    await tester.tap(find.text('저녁 정산'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('1개 저장'));
    await tester.pumpAndSettle();
    expect(got, [
      {
        'name': 'add_calendar',
        'arguments': {'title': '카페', 'date': '2026-11-16'},
      },
    ]);
  });

  testWidgets('이름이 여럿이면 누가 나인지 묻고, 고른 이름을 기억하며, 서버에는 꼬리표만 간다', (tester) async {
    final ports = _Ports();
    await tester.pumpWidget(
      _app(
        (context, ref) => TextButton(
          onPressed: () => importChatText(
            context,
            ref,
            '[민지] [오후 3:02] 내일 3시 어때\n[윤수] [오후 3:03] 좋아',
          ),
          child: const Text('go'),
        ),
        overrides: [chatImportPortsProvider.overrideWithValue(ports)],
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();

    expect(find.text('어느 쪽이 나인가요?'), findsOneWidget);
    await tester.tap(find.text('윤수'));
    await tester.pumpAndSettle();

    final sent = ports.sent!;
    expect(sent.messages[1].speaker, ChatSpeaker.me);
    final body = sent.toRequest(today: '2026-11-15').toString();
    expect(body.contains('민지'), isFalse);
    expect(body.contains('윤수'), isFalse);
    expect(await const ChatPrefs().myNames(), {'윤수'});
    // 찾은 것이 없으면 그렇다고 알린다.
    expect(find.text(keepAll('대화에서 기록할 약속이나 돈을 찾지 못했어요.')), findsOneWidget);
  });
}
