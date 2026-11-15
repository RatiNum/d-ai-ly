/// 대화 한 묶음 — 카톡·DM 스크린샷이나 붙여 넣은 대화를 메시지 단위로 복원한 것.
///
/// 입력창은 사용자가 직접 한 말을 읽지만, 대화는 여러 사람이 말하고 보낸 시각과 날짜
/// 구분선이 섞여 있다. 서버에는 이 구조(누가·언제·무엇을)를 그대로 보내되, 이름은 보내지
/// 않는다 — 말한 사람은 '나'와 A·B·C 꼬리표로만 바뀐다([toRequest]).
library;

import 'package:flutter/foundation.dart';

enum ChatSpeaker { me, other, unknown }

@immutable
class ChatMessage {
  const ChatMessage({
    required this.index,
    required this.speaker,
    required this.text,
    this.name,
    this.day,
    this.time,
  });

  /// 대화 안의 번호(0부터). 서버의 근거 번호가 이것을 가리킨다.
  final int index;
  final ChatSpeaker speaker;

  /// 대화에 적힌 이름(붙여 넣은 대화·단톡방 스크린샷). 기기 밖으로 보내지 않는다.
  final String? name;

  /// 메시지가 오간 날 YYYY-MM-DD — 날짜 구분선에서 왔다. 모르면 null.
  final String? day;

  /// 보낸 시각 HH:MM. 약속 시각이 아니다.
  final String? time;
  final String text;

  ChatMessage copyWith({ChatSpeaker? speaker, String? text, String? time}) =>
      ChatMessage(
        index: index,
        speaker: speaker ?? this.speaker,
        text: text ?? this.text,
        name: name,
        day: day,
        time: time ?? this.time,
      );

  @override
  String toString() =>
      'ChatMessage($index ${speaker.name}${name == null ? '' : ' $name'} '
      '${day ?? '-'} ${time ?? '-'}: $text)';
}

/// 어디서 왔나 — 스크린샷은 말풍선 좌우로 '나'를 알고, 붙여 넣은 글은 이름으로만 안다.
enum ChatOrigin { screenshot, text }

@immutable
class ChatTranscript {
  const ChatTranscript(this.messages, {required this.origin, this.trimmed = 0});

  final List<ChatMessage> messages;
  final ChatOrigin origin;

  /// [recent] 가 앞에서 버린 메시지 수.
  final int trimmed;

  bool get isEmpty => messages.isEmpty;

  /// 대화에 나온 이름들(처음 나온 순서).
  List<String> get names => [
    for (final n in {
      for (final m in messages)
        if (m.name != null) m.name!,
    })
      n,
  ];

  bool get hasMe => messages.any((m) => m.speaker == ChatSpeaker.me);

  /// 날짜 구분선이 하나도 없었나 — 그러면 상대 날짜를 기준 날짜로 계산한다.
  bool get hasDays => messages.any((m) => m.day != null);

  /// 이름이 둘 이상인데 누가 '나'인지 모른다 — 서버에 보내기 전에 묻는다.
  bool get needsMe => !hasMe && names.length >= 2;

  ChatMessage? at(int index) {
    for (final m in messages) {
      if (m.index == index) return m;
    }
    return null;
  }

  /// 서버가 한 번에 읽는 양(메시지 300개·10,000자, backend/schemas/chat_schema.py)에 맞춰
  /// 가장 최근 메시지만 남긴다. 대화방 전체를 내보낸 파일은 몇 달치라 이 상한을 넘는다.
  /// 번호는 0부터 다시 매긴다. 잘렸으면 [ChatTranscript.trimmed] 가 앞에서 버린 수다.
  ChatTranscript recent({int maxMessages = 300, int maxChars = 10000}) {
    var chars = 0;
    var start = messages.length;
    while (start > 0 &&
        messages.length - start < maxMessages &&
        chars + messages[start - 1].text.length <= maxChars) {
      start--;
      chars += messages[start].text.length;
    }
    if (start == 0) return this;
    return ChatTranscript(
      [
        for (var i = start; i < messages.length; i++)
          ChatMessage(
            index: i - start,
            speaker: messages[i].speaker,
            name: messages[i].name,
            day: messages[i].day,
            time: messages[i].time,
            text: messages[i].text,
          ),
      ],
      origin: origin,
      trimmed: trimmed + start,
    );
  }

  /// [name] 이 나다. 나머지 이름은 상대가 된다.
  ChatTranscript withMe(String? name) => ChatTranscript(
    [
      for (final m in messages)
        m.name == null
            ? m
            : m.copyWith(
                speaker: m.name == name ? ChatSpeaker.me : ChatSpeaker.other,
              ),
    ],
    origin: origin,
    trimmed: trimmed,
  );

  /// 이름 → 꼬리표(A, B, …). 나는 꼬리표가 없다.
  Map<String, String> get tags {
    final out = <String, String>{};
    for (final m in messages) {
      final n = m.name;
      if (n == null || m.speaker == ChatSpeaker.me || out.containsKey(n)) {
        continue;
      }
      out[n] = String.fromCharCode(0x41 + out.length % 26);
    }
    return out;
  }

  /// /chat/parse 요청 본문. 이름 대신 꼬리표만 실린다.
  Map<String, dynamic> toRequest({required String today}) {
    final t = tags;
    return {
      'today': today,
      'messages': [
        for (final m in messages)
          {
            'i': m.index,
            'who': m.speaker.name,
            if (m.speaker != ChatSpeaker.me && m.name != null) 'tag': t[m.name],
            if (m.day != null) 'day': m.day,
            if (m.time != null) 'time': m.time,
            'text': m.text,
          },
      ],
    };
  }
}
