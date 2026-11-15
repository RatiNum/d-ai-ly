// 대화 읽기의 다른 입구 — 카카오톡 대화 내보내기 파일(CSV·TXT), 긴 대화 자르기,
// 끌어다 놓은 파일 고르기, 입력 시트.
import 'dart:convert';

import 'package:daily_app/features/chat/data/chat_text_parser.dart';
import 'package:daily_app/features/chat/data/chat_transcript.dart';
import 'package:daily_app/features/chat/widgets/chat_import.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('카카오톡 PC 대화 내보내기 CSV — 따옴표 안의 쉼표·줄바꿈, 날짜·시각은 Date 칸에서', () {
    final csv = [
      '\uFEFFDate,User,Message',
      '2026-11-14 15:02:11,"민지","토요일 저녁 어때?"',
      '2026-11-14 15:03:40,"윤수","토요일은 안 돼, 일요일은?\n7시 어때"',
      '2026-11-14 15:05:02,"민지","ㅇㅋ ""강남역"""',
      '',
    ].join('\n');
    final text = decodeChatFile(utf8.encode(csv));
    expect(isKakaoCsv(text), isTrue);
    final t = parseChatText(text, myNames: {'윤수'});
    expect(t.messages.length, 3);
    expect(t.messages[1].text, '토요일은 안 돼, 일요일은?\n7시 어때');
    expect(t.messages[1].speaker, ChatSpeaker.me);
    expect(t.messages[0].name, '민지');
    expect(t.messages[0].day, '2026-11-14');
    expect(t.messages[0].time, '15:02');
    expect(t.messages[2].text, 'ㅇㅋ "강남역"');
    expect(isKakaoCsv('민지: 안녕'), isFalse);
  });

  test('카카오톡 TXT 내보내기(BOM, 저장한 날짜 머리)도 읽는다', () {
    final txt = [
      '\uFEFF민지 님과 카카오톡 대화',
      '저장한 날짜 : 2026. 11. 15. 오전 10:21',
      '',
      '2026년 11월 14일 토요일',
      '2026. 11. 14. 오후 3:02, 민지 : 일요일 7시 강남역',
      '2026. 11. 14. 오후 3:03, 윤수 : 콜',
    ].join('\r\n');
    final t = parseChatText(decodeChatFile(utf8.encode(txt)));
    expect(t.messages.map((m) => m.text), ['일요일 7시 강남역', '콜']);
    expect(t.messages.every((m) => m.day == '2026-11-14'), isTrue);
    expect(t.names, ['민지', '윤수']);
  });

  test('길면 서버가 읽는 양에 맞춰 최근 메시지만 남기고 번호를 다시 매긴다', () {
    final long = ChatTranscript([
      for (var i = 0; i < 400; i++)
        ChatMessage(index: i, speaker: ChatSpeaker.other, text: '메시지 $i'),
    ], origin: ChatOrigin.text);
    final r = long.recent();
    expect(r.messages.length, 300);
    expect(r.trimmed, 100);
    expect(r.messages.first.text, '메시지 100');
    expect(r.messages.first.index, 0);
    expect(r.withMe(null).trimmed, 100);
    final byChars = long.recent(maxChars: 50);
    expect(byChars.messages.length, lessThan(10));
    expect(byChars.messages.last.text, '메시지 399');
    final short = ChatTranscript(const [
      ChatMessage(index: 0, speaker: ChatSpeaker.me, text: '좋아'),
    ], origin: ChatOrigin.text);
    expect(identical(short.recent(), short), isTrue);
  });

  test('끌어다 놓은 파일 — 대화 파일이 먼저, 아니면 이미지만', () {
    expect(sortDropped(['/a/x.png', '/a/Talk.csv']).chatFile, '/a/Talk.csv');
    final imgs = sortDropped(['/a/1.PNG', '/a/2.jpg', '/a/notes.pdf']);
    expect(imgs.chatFile, isNull);
    expect(imgs.images, ['/a/1.PNG', '/a/2.jpg']);
    expect(sortDropped(['C:\\Users\\a\\doc.pdf']).images, isEmpty);
  });

  testWidgets('입력 시트 — 붙여 넣은 대화를 찾기로 돌려주고, 대화 파일 열기 버튼이 있다', (tester) async {
    ChatInput? got;
    await tester.pumpWidget(
      MaterialApp(
        locale: const Locale('ko'),
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async =>
                  got = await showModalBottomSheet<ChatInput>(
                    context: context,
                    isScrollControlled: true,
                    builder: (_) =>
                        const ChatInputSheet(initial: '나: 내일 3시\n지수: 콜'),
                  ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('대화 파일 열기'), findsOneWidget);
    await tester.tap(find.text('찾기'));
    await tester.pumpAndSettle();
    expect(got, isA<ChatInputText>());
    expect((got! as ChatInputText).text, '나: 내일 3시\n지수: 콜');
  });
}
