import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/ocr_box.dart';
import 'package:daily_app/core/services/ocr_word_merge.dart';
import 'package:daily_app/features/chat/data/chat_plan.dart';
import 'package:daily_app/features/chat/data/chat_screenshot_parser.dart';
import 'package:daily_app/features/chat/data/chat_text_parser.dart';
import 'package:daily_app/features/chat/data/chat_transcript.dart';
import 'package:flutter_test/flutter_test.dart';

// 2026-11-15 은 일요일, 11-14 는 토요일.
final _now = DateTime(2026, 11, 15, 10);

ChatTranscript _t(List<(ChatSpeaker, String, String?)> rows) => ChatTranscript([
  for (var i = 0; i < rows.length; i++)
    ChatMessage(
      index: i,
      speaker: rows[i].$1,
      text: rows[i].$2,
      day: rows[i].$3,
    ),
], origin: ChatOrigin.text);

Map<String, dynamic> _resp(List<Map<String, dynamic>> calls) => {
  'success': true,
  'functions_called': calls,
  'message': 'ok',
};

void main() {
  group('날짜 구분선', () {
    test('카톡·인스타그램 구분선을 읽고, 날짜가 든 메시지는 구분선이 아니다', () {
      expect(
        chatDaySeparator(
          '--------------- 2026년 11월 14일 토요일 ---------------',
          now: _now,
        ),
        '2026-11-14',
      );
      expect(chatDaySeparator('2026. 11. 13. (금)', now: _now), '2026-11-13');
      expect(chatDaySeparator('11월 14일 (토) 오후 3:02', now: _now), '2026-11-14');
      expect(chatDaySeparator('오늘 오후 3:02', now: _now), '2026-11-15');
      expect(chatDaySeparator('어제 오후 9:10', now: _now), '2026-11-14');
      expect(chatDaySeparator('11월 20일에 보자', now: _now), isNull);
      // 연도 없는 날짜가 미래면 작년 — 대화는 지나간 것을 캡처한다.
      expect(chatDaySeparator('12월 31일 (목)', now: _now), '2025-12-31');
    });

    test('보낸 시각', () {
      expect(chatClock('오후 3:02'), '15:02');
      expect(chatClock('오전 12:10'), '00:10');
      expect(chatClock('9:05'), '09:05');
    });
  });

  group('붙여 넣은 대화', () {
    test('카카오톡 PC 저장 꼴 — 구분선·이름·보낸 시각, 이어지는 줄', () {
      const raw = '''
민지 님과 카카오톡 대화
저장한 날짜 : 2026-11-15 10:21:33

--------------- 2026년 11월 14일 토요일 ---------------
[민지] [오후 3:02] 토요일 저녁 어때?
[윤수] [오후 3:03] 토요일은 안 돼
일요일은?
[민지] [오후 3:05] ㅇㅋ 일요일 7시 강남역
''';
      expect(looksLikeChat(raw), isTrue);
      final t = parseChatText(raw, now: _now);
      expect(t.messages.length, 3);
      expect(t.names, ['민지', '윤수']);
      expect(t.needsMe, isTrue);
      expect(t.messages[1].text, '토요일은 안 돼\n일요일은?');
      expect(t.messages[2].day, '2026-11-14');
      expect(t.messages[2].time, '15:05');

      final mine = t.withMe('윤수');
      expect(mine.messages[1].speaker, ChatSpeaker.me);
      expect(mine.messages[0].speaker, ChatSpeaker.other);
      expect(mine.needsMe, isFalse);
      // 기억해 둔 내 이름이면 처음부터 나다.
      expect(parseChatText(raw, now: _now, myNames: {'윤수'}).hasMe, isTrue);
    });

    test('카카오톡 모바일 내보내기(안드로이드·iOS)', () {
      const raw = '''
2026년 11월 13일 금요일
2026년 11월 13일 오후 9:40, 준호 : 내일 영화 볼래?
2026. 11. 13. 오후 9:41, 나 : 좋아 2시
''';
      final t = parseChatText(raw, now: _now);
      expect(t.messages.length, 2);
      expect(t.messages[0].name, '준호');
      expect(t.messages[0].day, '2026-11-13');
      expect(t.messages[0].time, '21:40');
      expect(t.messages[1].speaker, ChatSpeaker.me);
      expect(t.messages[1].name, isNull);
    });

    test('이름: 메시지 꼴과, 이름 없는 줄(인스타그램 복사)', () {
      final named = parseChatText('나: 내일 3시 어때\n지수: 콜', now: _now);
      expect(named.messages.map((m) => m.speaker), [
        ChatSpeaker.me,
        ChatSpeaker.other,
      ]);
      final bare = parseChatText('내일 3시 어때\n콜', now: _now);
      expect(bare.messages.map((m) => m.speaker), [
        ChatSpeaker.unknown,
        ChatSpeaker.unknown,
      ]);
      expect(looksLikeChat('내일 3시 강남역에서 저녁'), isFalse);
      expect(looksLikeChat('나: 내일 3시\n지수: 콜'), isTrue);
    });

    test('서버로는 이름 대신 꼬리표만 간다', () {
      final t = parseChatText(
        '[민지] [오후 3:02] 토요일 어때?\n[준호] [오후 3:03] 좋아\n[윤수] [오후 3:04] 콜',
        now: _now,
      ).withMe('윤수');
      final req = t.toRequest(today: '2026-11-15');
      final msgs = req['messages'] as List;
      expect(msgs[0], containsPair('tag', 'A'));
      expect(msgs[1], containsPair('tag', 'B'));
      expect(msgs[2]['who'], 'me');
      expect(msgs[2].containsKey('tag'), isFalse);
      expect(req.toString().contains('민지'), isFalse);
      expect(req.toString().contains('윤수'), isFalse);
    });
  });

  group('스크린샷', () {
    // 폭 1000, 높이 2000. 글자 높이 30, 이름·시각은 22.
    OcrBox box(String t, double l, double top, double w, {double h = 30}) =>
        OcrBox(t, l, top, w, h);

    final shot = [
      box('오후 3:10', 20, 20, 120, h: 22), // 상태 표시줄
      box('2026년 11월 14일 토요일', 330, 200, 340, h: 22),
      box('민지', 140, 260, 60, h: 22), // 단톡방 이름(작은 글씨)
      box('토요일 저녁 어때?', 150, 290, 300),
      box('오후 3:02', 470, 300, 90, h: 22),
      box('토요일은 안 돼', 600, 380, 350),
      box('일요일은?', 790, 415, 160),
      box('오후 3:03', 680, 425, 90, h: 22),
      box('1', 650, 425, 14, h: 22), // 읽음 수
      box('민지', 140, 470, 60, h: 22), // 내 말 다음이면 이름이 다시 붙는다
      box('ㅇㅋ 일요일 7시 강남역', 150, 500, 330),
      box('메시지 입력', 120, 1940, 200),
    ];

    test('말풍선 좌우로 나와 상대를 가르고, 구분선·이름·보낸 시각을 붙인다', () {
      final t = parseChatScreenshot(shot, width: 1000, height: 2000, now: _now);
      expect(t.messages.map((m) => m.text).toList(), [
        '토요일 저녁 어때?',
        '토요일은 안 돼 일요일은?',
        'ㅇㅋ 일요일 7시 강남역',
      ]);
      expect(t.messages.map((m) => m.speaker).toList(), [
        ChatSpeaker.other,
        ChatSpeaker.me,
        ChatSpeaker.other,
      ]);
      expect(t.messages[0].name, '민지');
      expect(t.messages[2].name, '민지');
      expect(t.messages[0].time, '15:02');
      expect(t.messages[1].time, '15:03');
      expect(t.messages.every((m) => m.day == '2026-11-14'), isTrue);
      expect(t.hasMe, isTrue);
    });

    test('여러 장은 겹친 메시지를 한 번만 두고 날짜를 잇는다', () {
      final a = parseChatScreenshot(shot, width: 1000, height: 2000, now: _now);
      final b = parseChatScreenshot(
        [box('ㅇㅋ 일요일 7시 강남역', 150, 300, 330), box('콜', 900, 380, 50)],
        width: 1000,
        height: 2000,
        now: _now,
      );
      final m = mergeScreenshots([a, b]);
      expect(m.messages.length, 4);
      expect(m.messages.last.text, '콜');
      expect(m.messages.last.speaker, ChatSpeaker.me);
      expect(m.messages.last.day, '2026-11-14');
      expect(m.messages.map((e) => e.index), [0, 1, 2, 3]);
    });
  });

  group('검증', () {
    final chat = _t([
      (ChatSpeaker.other, '토요일 저녁 어때?', '2026-11-14'),
      (ChatSpeaker.me, '토요일은 안 돼 일요일은?', '2026-11-14'),
      (ChatSpeaker.other, 'ㅇㅋ 일요일 7시 강남역', '2026-11-14'),
      (ChatSpeaker.me, '콜 내가 예약할게', '2026-11-14'),
      (ChatSpeaker.other, '어제 회식 6만원 나왔어 3명이니까 보내줘', '2026-11-14'),
      (ChatSpeaker.me, '보냈어', '2026-11-14'),
      (ChatSpeaker.other, '방금 15,000원 보냈어 저번 택시비', '2026-11-14'),
    ]);

    test("'방금'·'아까'는 그 메시지가 오간 날이다(모델 날짜를 쓰지 않는다)", () {
      final plan = planFromChat(
        _resp([
          {
            'name': 'chat_money',
            'arguments': {
              'kind': 'income',
              'amount': 15000,
              'title': '택시비',
              'date_phrase': '방금',
              'date': '2026-11-20', // 모델이 오늘 기준으로 잘못 계산
              'evidence': [6],
            },
          },
        ]),
        chat,
        now: DateTime(2026, 11, 20),
      );
      final m = plan.items.single;
      expect(m.date, '2026-11-14');
      expect(
        m.notes,
        contains(
          const ChatNote(ChatNoteKind.dateFromPhrase, '방금', '2026-11-14'),
        ),
      );
    });

    test('날짜는 메시지가 오간 날 기준으로 다시 계산하고, 본문에 있는 시각만 남긴다', () {
      final plan = planFromChat(
        _resp([
          {
            'name': 'chat_event',
            'arguments': {
              'title': '강남역 저녁',
              'date_phrase': '일요일',
              'date': '2026-11-22', // 모델이 오늘 기준으로 잘못 계산
              'time': '19:00',
              'evidence': [2, 3],
            },
          },
        ]),
        chat,
        now: DateTime(2026, 11, 20),
      );
      final e = plan.items.single;
      expect(e.date, '2026-11-15');
      expect(e.time, '19:00');
      expect(e.call, {
        'name': 'add_calendar',
        'arguments': {'title': '강남역 저녁', 'date': '2026-11-15', 'time': '19:00'},
      });
      expect(
        e.notes,
        contains(
          const ChatNote(ChatNoteKind.dateFromPhrase, '일요일', '2026-11-14'),
        ),
      );
    });

    test('본문에 없는 시각은 지우고 종일로 둔다', () {
      final plan = planFromChat(
        _resp([
          {
            'name': 'chat_event',
            'arguments': {
              'title': '저녁',
              'date_phrase': '토요일',
              'time': '18:00',
              'evidence': [0],
            },
          },
        ]),
        chat,
        now: _now,
      );
      final e = plan.items.single;
      expect(e.time, isNull);
      expect(
        e.notes,
        contains(const ChatNote(ChatNoteKind.timeRemoved, '18:00')),
      );
      expect((e.call['arguments'] as Map).containsKey('time'), isFalse);
    });

    test('나눈 몫은 적힌 총액과 인원으로 확인하고, 지어낸 금액은 버린다', () {
      final plan = planFromChat(
        _resp([
          {
            'name': 'chat_money',
            'arguments': {
              'kind': 'expense',
              'amount': 20000,
              'title': '회식 정산',
              'date_phrase': '',
              'evidence': [4, 5],
            },
          },
          {
            'name': 'chat_money',
            'arguments': {
              'kind': 'expense',
              'amount': 25000,
              'title': '지어낸 돈',
              'evidence': [5],
            },
          },
          {
            'name': 'chat_money',
            'arguments': {
              'kind': 'income',
              'amount': 15000,
              'title': '택시비',
              'evidence': [6],
            },
          },
        ]),
        chat,
        now: _now,
      );
      expect(plan.items.length, 2);
      expect(plan.droppedAmount, 1);
      final share = plan.items[0];
      expect(share.kind, ChatItemKind.expense);
      expect(share.amount, 20000);
      expect(share.date, '2026-11-14');
      expect(
        share.notes,
        contains(const ChatNote(ChatNoteKind.shareComputed, '60000', '3')),
      );
      expect(share.call['name'], 'add_expense');
      final income = plan.items[1];
      expect(income.call['name'], 'add_income');
      expect((income.call['arguments'] as Map)['date'], '2026-11-14');
    });

    test('대화에 없는 날짜 말은 쓰지 않고, 같은 약속은 한 번만', () {
      final plan = planFromChat(
        _resp([
          {
            'name': 'chat_event',
            'arguments': {
              'title': '강남역 저녁',
              'date_phrase': '다음 주 금요일',
              'evidence': [2],
            },
          },
          {
            'name': 'chat_event',
            'arguments': {
              'title': '강남역 저녁',
              'date_phrase': '',
              'evidence': [3],
            },
          },
          {
            'name': 'chat_event',
            'arguments': {
              'title': '없는 근거',
              'date_phrase': '토요일',
              'evidence': [42],
            },
          },
        ]),
        chat,
        now: _now,
      );
      expect(plan.items.length, 1);
      expect(plan.items.single.date, '2026-11-14');
      expect(plan.items.single.notes.first.kind, ChatNoteKind.dateIsMessageDay);
    });

    test('날짜 구분선이 없으면 기준 날짜(오늘 또는 고른 날)로 계산한다', () {
      final undated = _t([
        (ChatSpeaker.other, '내일 3시 어때', null),
        (ChatSpeaker.me, '좋아', null),
      ]);
      Map<String, dynamic> r() => _resp([
        {
          'name': 'chat_event',
          'arguments': {
            'title': '약속',
            'date_phrase': '내일',
            'time': '15:00',
            'evidence': [0, 1],
          },
        },
      ]);
      final today = planFromChat(r(), undated, now: _now).items.single;
      expect(today.date, '2026-11-16');
      expect(
        today.notes.first,
        const ChatNote(ChatNoteKind.baseDayAssumed, null, '2026-11-15'),
      );
      final picked = planFromChat(
        r(),
        undated,
        now: _now,
        baseDay: '2026-11-10',
      ).items.single;
      expect(picked.date, '2026-11-11');
    });
  });

  group('실제 스크린샷 (2026-11-25)', () {
    // 사용자가 준 카카오톡 밝은·어두운 화면과 인스타그램 DM 캡처의 글자 상자(이름은 바꿈).
    final doc =
        jsonDecode(
              File(
                '../docs/experiments/chat/screenshots/real_2026-11-25.json',
              ).readAsStringSync(),
            )
            as Map<String, dynamic>;
    final now = DateTime.parse(doc['now'] as String);
    Map<String, dynamic> caseOf(String name) => (doc['cases'] as List)
        .cast<Map<String, dynamic>>()
        .firstWhere((c) => c['name'] == name);
    ChatTranscript lines(String name) {
      final c = caseOf(name);
      return parseChatScreenshot(
        [
          for (final b in (c['lines'] as List).cast<Map<String, dynamic>>())
            OcrBox(
              b['text'] as String,
              (b['left'] as num).toDouble(),
              (b['top'] as num).toDouble(),
              (b['width'] as num).toDouble(),
              (b['height'] as num).toDouble(),
            ),
        ],
        width: (c['width'] as num).toDouble(),
        height: (c['height'] as num).toDouble(),
        now: now,
      );
    }

    // 웹 빌드가 실제로 읽은 Tesseract 낱말 → 앱과 같은 묶기(대화는 간격 1.0).
    ChatTranscript tesseract(String name) {
      final c = caseOf(name)['tesseract'] as Map<String, dynamic>;
      return parseChatScreenshot(
        mergeOcrWords([
          for (final w in c['words'] as List) OcrWord.fromMap(w as Map),
        ], joinGap: 1.0),
        width: (c['width'] as num).toDouble(),
        height: (c['height'] as num).toDouble(),
        now: now,
      );
    }

    const me = ChatSpeaker.me, other = ChatSpeaker.other;

    test('카카오톡: 끝에 > 가 붙은 구분선, 묶음마다 붙는 이름, 머리줄', () {
      final t = lines('kakao_light');
      expect(t.messages.map((m) => m.text).toList(), [
        'ㅎㅎ',
        '좋지',
        '방어 맛있겠네',
        'ㅇㅋ',
        '내일 뭐하노',
        '저녁은 약속있고 점심은 없으',
        '까비 아깝승',
        '점심은 바빠?',
        '아니 난 토요일 저녁이 편해서',
        'ㅇㅇ 그럼 다음주 토 저녁 고?',
        '흠',
        '좋도다',
        '바다회사랑 서교점',
      ]);
      expect(t.messages.map((m) => m.speaker).toList(), [
        other,
        me,
        me,
        other,
        me,
        other,
        me,
        other,
        me,
        other,
        me,
        me,
        other,
      ]);
      // 'ㅇㅋ' 는 이름이 아니고, 이름은 그 아래 메시지에 붙는다.
      expect(
        [
          for (final m in t.messages)
            if (m.name != null) m.text,
        ],
        ['ㅇㅋ', '저녁은 약속있고 점심은 없으', '점심은 바빠?', 'ㅇㅇ 그럼 다음주 토 저녁 고?'],
      );
      expect(t.names, ['지훈씨']);
      expect(t.messages.take(4).every((m) => m.day == null), isTrue);
      expect(t.messages.skip(4).every((m) => m.day == '2026-11-20'), isTrue);
      expect(t.messages[9].time, '18:11');
      expect(t.messages[6].time, '18:02');
    });

    test('카카오톡 어두운 화면도 같은 대화로 읽는다', () {
      final light = lines('kakao_light').messages.skip(1).map((m) => m.text);
      final dark = lines('kakao_dark');
      expect(dark.messages.map((m) => m.text).take(12), light);
      expect(dark.messages.last.text, '4.0 (1)'); // 장소 카드의 별점
      expect(dark.messages[9].speaker, me); // 흠
      expect(dark.messages[3].day, '2026-11-20');
    });

    test('인스타그램: 머리줄·답장 알림·인용을 버리고, 두 줄짜리 내 링크는 한 메시지', () {
      final t = lines('insta_dm');
      expect(t.messages.map((m) => m.text).toList(), [
        'kakaomap',
        '[카카오맵] 아웃닭 이대점 https://kko.to/ Ab3Cd4Ef5G',
        '이게 제 최선입니다',
        '흠',
        '이게 좋아보이는구나',
        '시간은 18시?',
        '죠습니다 죠습니다',
        '월요일 저녁 기대되네요',
        '음하하',
      ]);
      expect(t.messages.map((m) => m.speaker).toList(), [
        other,
        me,
        me,
        other,
        other,
        other,
        me,
        me,
        other,
      ]);
      expect(t.names, isEmpty);
      expect(t.hasDays, isFalse); // 구분선이 없어 기준 날짜로 계산한다
    });

    test('웹 글자 인식이 잘못 읽은 구분선도 월·요일로 날짜를 되살린다', () {
      for (final name in ['kakao_light', 'kakao_dark']) {
        final t = tesseract(name);
        final ask = t.messages.firstWhere((m) => m.text.contains('뭐하노'));
        expect(ask.day, '2026-11-20', reason: name);
        expect(ask.speaker, me, reason: name);
      }
    });

    test('웹 글자 인식: 띄어쓰기로 말풍선이 쪼개지지 않고, 답장 알림은 이름이 아니다', () {
      final k = tesseract('kakao_light');
      expect(
        k.messages.where((m) => m.text.contains('까비')).single.text,
        contains('아깝'),
      );
      final i = tesseract('insta_dm');
      expect(i.messages.any((m) => m.text.contains('답장')), isFalse);
      expect(i.names, isEmpty);
      expect(i.messages.where((m) => m.text.contains('최선')).single.speaker, me);
    });

    test('잘못 읽은 구분선은 그 달의 그 요일 중 하나로만 정해질 때 날짜다', () {
      expect(
        fuzzyDaySeparator('202649 11 월 202 금요일 >', now: now),
        '2026-11-20',
      );
      expect(fuzzyDaySeparator('11월 13 금요일', now: now), '2026-11-13');
      // 연도가 없으면 지난 날짜로: 2026-12 에는 5 가 든 금요일이 없고, 2025-12-05 는 금요일.
      expect(fuzzyDaySeparator('12월 5 금요일', now: now), '2025-12-05');
      // 숫자에 맞는 금요일이 없거나, 날짜 말고 다른 말이 있으면 아니다.
      expect(fuzzyDaySeparator('11 월 2 금요일', now: now), isNull);
      expect(fuzzyDaySeparator('11월 20일 금요일에 보자', now: now), isNull);
      expect(chatDaySeparator('2026년 11월 20일 금요일 >', now: now), '2026-11-20');
    });
  });

  group('합성 스크린샷', () {
    // docs/experiments/fixtures/tools/make_chat_shots.js 가 그린 카카오톡(새·예전 디자인,
    // 밝은·어두운 화면, 1:1·단톡방)과 인스타그램 DM(밝은·어두운 화면, 답장 인용) 7장.
    const dir = '../docs/experiments/chat/screenshots/synthetic';
    final doc =
        jsonDecode(File('$dir/synthetic.json').readAsStringSync())
            as Map<String, dynamic>;
    final web =
        (jsonDecode(File('$dir/synthetic_tesseract.json').readAsStringSync())
                as Map<String, dynamic>)['scenes']
            as Map<String, dynamic>;
    final now = DateTime.parse(doc['now'] as String);
    final scenes = (doc['scenes'] as List).cast<Map<String, dynamic>>();
    String sq(String s) => s.replaceAll(RegExp(r'\s+'), '');

    for (final s in scenes) {
      final id = s['id'] as String;
      final gold = (s['messages'] as List).cast<Map<String, dynamic>>();

      test('$id: 줄 상자로 말한 사람·이름·날짜·보낸 시각을 모두 맞힌다', () {
        final t = parseChatScreenshot(
          [
            for (final b in (s['lines'] as List).cast<Map<String, dynamic>>())
              OcrBox(
                b['text'] as String,
                (b['left'] as num).toDouble(),
                (b['top'] as num).toDouble(),
                (b['width'] as num).toDouble(),
                (b['height'] as num).toDouble(),
              ),
          ],
          width: (s['width'] as num).toDouble(),
          height: (s['height'] as num).toDouble(),
          now: now,
        );
        expect(
          [
            for (final m in t.messages)
              '${m.speaker.name}|${m.name}|${m.day}|${m.time}|${sq(m.text)}',
          ],
          [
            for (final g in gold)
              '${g['who']}|${g['name']}|${g['day']}|${g['time']}|${sq(g['text'] as String)}',
          ],
        );
      });

      test('$id: 웹 글자 인식으로도 대화한 날을 안다', () {
        final r = web[id] as Map<String, dynamic>;
        final t = parseChatScreenshot(
          mergeOcrWords([
            for (final w in r['words'] as List) OcrWord.fromMap(w as Map),
          ], joinGap: 1.0),
          width: (r['width'] as num).toDouble(),
          height: (r['height'] as num).toDouble(),
          now: now,
        );
        final wantDays = {for (final g in gold) g['day']};
        final gotDays = {for (final m in t.messages) m.day};
        expect(
          gotDays.containsAll(wantDays.whereType<String>()),
          isTrue,
          reason: 'want $wantDays got $gotDays',
        );
        // 날짜 띠 아래의 첫 메시지에 그 날짜가 붙는다.
        expect(
          t.messages.where((m) => m.day == null).length,
          lessThanOrEqualTo(gold.where((g) => g['day'] == null).length + 3),
        );
      });
    }

    test('콜론을 놓친 인스타그램 시각 줄', () {
      expect(fuzzyDaySeparator('오늘 오후 105', now: now), '2026-11-25');
      expect(fuzzyDaySeparator('어제 오전 9:30', now: now), '2026-11-24');
      expect(fuzzyDaySeparator('오늘 저녁 7시에 보자', now: now), isNull);
    });
  });
}
