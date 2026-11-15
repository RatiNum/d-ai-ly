/// 대화 스크린샷의 글자 상자 → [ChatTranscript].
///
/// 카카오톡·인스타그램 DM·문자는 모두 내 말풍선을 오른쪽, 상대 말풍선을 왼쪽에 둔다.
/// 그래서 줄 텍스트로 합치기 전에 상자 좌표로 말한 사람을 가른다.
///   · 오른쪽 여백이 좁고 왼쪽 여백보다 작으면 나, 아니면 상대
///   · 가운데 놓인 날짜 줄('2026년 11월 14일 토요일', '오늘 오후 3:02')은 날짜 구분선
///   · '오후 3:02' 처럼 시각만 있는 작은 상자는 옆 말풍선의 보낸 시각
///   · 상대 말풍선 위의 작은 글씨(단톡방의 이름)는 그 아래 메시지들의 이름
///   · 상태 표시줄·입력창·읽음 수 같은 화면 장식은 버린다
/// 같은 쪽에서 줄 간격이 좁게 이어지는 상자는 한 말풍선(한 메시지)이다.
/// 스크린샷 여러 장은 [mergeScreenshots] 가 겹치는 메시지를 지우며 잇는다.
library;

import 'dart:math' as math;

import '../../../core/services/ocr_box.dart';
import 'chat_text_parser.dart';
import 'chat_transcript.dart';

final _onlyClock = RegExp(r'^(오전|오후|AM|PM|am|pm)?\s*\d{1,2}:\d{2}$');
final _readCount = RegExp(r'^\d{1,3}$');
final _chrome = RegExp(
  r'^(메시지 입력|메시지 보내기|메시지\.\.\.|메시지…|Message\.\.\.|Message…|검색|전송|'
  r'활동 중|Active now|Seen|읽음|입력 중|Typing|새 메시지|안 읽은 메시지)',
);
final _system = RegExp(r'님이 (들어왔|나갔|초대)|님을 초대|삭제된 메시지|메시지를 삭제');

class _Line {
  _Line(this.box, this.side);
  final OcrBox box;
  ChatSpeaker side;
}

ChatTranscript parseChatScreenshot(
  List<OcrBox> boxes, {
  double? width,
  double? height,
  DateTime? now,
  String? startDay,
}) {
  if (boxes.isEmpty) {
    return const ChatTranscript([], origin: ChatOrigin.screenshot);
  }
  final w = width ?? boxes.map((b) => b.right).reduce(math.max);
  final h = height ?? boxes.map((b) => b.bottom).reduce(math.max);
  final sorted = [...boxes]..sort((a, b) => a.top.compareTo(b.top));
  final heights = [
    for (final b in sorted)
      if (!_onlyClock.hasMatch(b.text.trim())) b.height,
  ]..sort();
  final lineH = heights.isEmpty ? 20.0 : heights[heights.length ~/ 2];

  String? day = startDay;
  final lines =
      <({_Line? line, String? day, String? clock, String? name, bool sep})>[];
  for (final b in sorted) {
    final t = b.text.trim();
    if (t.isEmpty) continue;
    // 상태 표시줄(맨 위)과 입력창(맨 아래).
    if (b.cy < h * 0.05 || b.cy > h * 0.95) continue;
    if (_chrome.hasMatch(t) || _readCount.hasMatch(t) || _system.hasMatch(t)) {
      continue;
    }
    final leftGap = b.left / w;
    final rightGap = (w - b.right) / w;
    final centered =
        (b.cx / w - 0.5).abs() < 0.12 && leftGap > 0.15 && rightGap > 0.15;
    if (centered) {
      final sep = chatDaySeparator(t, now: now);
      if (sep != null) {
        day = sep;
        lines.add((
          line: null,
          day: sep,
          clock: chatClock(t),
          name: null,
          sep: true,
        ));
        continue;
      }
    }
    if (_onlyClock.hasMatch(t)) {
      lines.add((
        line: _Line(b, ChatSpeaker.unknown),
        day: day,
        clock: chatClock(t),
        name: null,
        sep: false,
      ));
      continue;
    }
    final side = rightGap < 0.09 && rightGap < leftGap
        ? ChatSpeaker.me
        : (leftGap < rightGap || rightGap >= 0.09)
        ? ChatSpeaker.other
        : ChatSpeaker.unknown;
    // 상대 쪽의 작은 글씨 한 줄 = 단톡방에서 말풍선 위에 붙는 이름.
    final small = b.height < lineH * 0.82;
    if (side == ChatSpeaker.other &&
        small &&
        t.length <= 12 &&
        !RegExp(r'[.?!~]$').hasMatch(t)) {
      lines.add((line: null, day: day, clock: null, name: t, sep: false));
      continue;
    }
    lines.add((
      line: _Line(b, side),
      day: day,
      clock: null,
      name: null,
      sep: false,
    ));
  }

  // 말풍선 묶기와 시각 붙이기.
  final msgs =
      <
        ({
          ChatSpeaker side,
          String? name,
          String? day,
          String? time,
          List<OcrBox> boxes,
        })
      >[];
  String? name;
  OcrBox? prev;
  ChatSpeaker? prevSide;
  for (final e in lines) {
    if (e.sep) {
      prev = null;
      continue;
    }
    if (e.name != null) {
      name = e.name;
      prev = null;
      continue;
    }
    final l = e.line!;
    if (e.clock != null) {
      // 가장 가까운(아래 끝이 비슷한) 메시지에 붙인다.
      var best = -1;
      var bestD = double.infinity;
      for (var i = msgs.length - 1; i >= 0 && i >= msgs.length - 4; i--) {
        final d = (msgs[i].boxes.last.bottom - l.box.bottom).abs();
        if (d < bestD) {
          bestD = d;
          best = i;
        }
      }
      if (best >= 0 && bestD < lineH * 1.6 && msgs[best].time == null) {
        final m = msgs[best];
        msgs[best] = (
          side: m.side,
          name: m.name,
          day: m.day,
          time: e.clock,
          boxes: m.boxes,
        );
      }
      continue;
    }
    final b = l.box;
    final gap = prev == null ? double.infinity : b.top - prev.bottom;
    final sameBubble =
        prev != null &&
        prevSide == l.side &&
        gap < lineH * 0.75 &&
        (l.side == ChatSpeaker.me
            ? (b.right - prev.right).abs() < lineH * 1.5 ||
                  b.right > prev.right - lineH
            : (b.left - prev.left).abs() < lineH * 1.5);
    if (sameBubble) {
      final m = msgs.removeLast();
      msgs.add((
        side: m.side,
        name: m.name,
        day: m.day,
        time: m.time,
        boxes: [...m.boxes, b],
      ));
    } else {
      if (l.side == ChatSpeaker.me) name = null;
      msgs.add((
        side: l.side,
        name: l.side == ChatSpeaker.other ? name : null,
        day: e.day,
        time: null,
        boxes: [b],
      ));
    }
    prev = b;
    prevSide = l.side;
  }

  return ChatTranscript([
    for (var i = 0; i < msgs.length; i++)
      ChatMessage(
        index: i,
        speaker: msgs[i].side,
        name: msgs[i].name,
        day: msgs[i].day,
        time: msgs[i].time,
        text: msgs[i].boxes.map((b) => b.text.trim()).join(' '),
      ),
  ], origin: ChatOrigin.screenshot);
}

/// 스크린샷 여러 장 → 한 대화. 앞 장의 끝과 뒷 장의 처음이 겹치면(같은 쪽·같은 글)
/// 겹친 메시지를 한 번만 둔다. 날짜 구분선이 없는 뒷 장은 앞 장의 마지막 날짜를 잇는다.
ChatTranscript mergeScreenshots(List<ChatTranscript> shots) {
  final out = <ChatMessage>[];
  for (final shot in shots) {
    var skip = 0;
    // 뒷 장의 처음 k 개가 앞 장의 끝 k 개와 같으면 겹친 것.
    for (var k = math.min(shot.messages.length, out.length); k > 0; k--) {
      var same = true;
      for (var j = 0; j < k; j++) {
        final a = out[out.length - k + j];
        final b = shot.messages[j];
        if (a.speaker != b.speaker || a.text != b.text) {
          same = false;
          break;
        }
      }
      if (same) {
        skip = k;
        break;
      }
    }
    final carry = out.isEmpty ? null : out.last.day;
    for (final m in shot.messages.skip(skip)) {
      out.add(
        ChatMessage(
          index: out.length,
          speaker: m.speaker,
          name: m.name,
          day: m.day ?? carry,
          time: m.time,
          text: m.text,
        ),
      );
    }
  }
  return ChatTranscript(out, origin: ChatOrigin.screenshot);
}
