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
import '../../../core/utils/date_keys.dart';
import 'chat_text_parser.dart';
import 'chat_transcript.dart';

final _onlyClock = RegExp(r'^(오전|오후|AM|PM|am|pm)?\s*\d{1,2}:\d{2}$');
// 읽음 수('1')와 머리줄의 안 읽은 대화 수('999+').
final _readCount = RegExp(r'^\d{1,3}$|^\d{1,4}\+$');
// 웹 글자 인식은 한글 낱말 사이 띄어쓰기를 자주 빼먹어서 공백은 있어도 없어도 된다.
final _chrome = RegExp(
  r'^(메시지\s*입력|메시지\s*보내기|메시지\.\.\.|메시지…|Message\.\.\.|Message…|검색|전송|'
  r'활동\s*중|최근\s*활동|Active now|Active \d|Seen|읽음|입력\s*중|Typing|새\s*메시지|'
  r'안\s*읽은\s*메시지)',
);
// 인스타그램 머리줄의 이름 바로 아래 줄 — 이 줄 위의 이름도 머리줄이다.
final _presence = RegExp(r'^(활동\s*중|최근\s*활동|Active now|Active \d)');
final _system = RegExp(
  r'님이\s*(들어왔|나갔|초대)|님을\s*초대|삭제된\s*메시지|메시지를\s*삭제|'
  r'답장을\s*보냈습니다|님에게\s*답장|replied to you|You replied',
);
// 인스타그램 답장 알림. 그 바로 아래 말풍선은 답장한 원래 메시지의 인용이다.
final _reply = RegExp(r'답장을\s*보냈습니다|님에게\s*답장|replied to you|You replied');
// 'ㅇㅋ'·'ㅎㅎ' 처럼 자모만 있는 말은 이름이 아니라 메시지다.
final _jamoOnly = RegExp(r'^[ㄱ-ㅎㅏ-ㅣ\s.,!?~]+$');
final _letter = RegExp(r'[가-힣A-Za-z]');
final _weekdayWord = RegExp(r'([월화수목금토일])\s*요일');
final _monthWord = RegExp(r'(?<!\d)(\d{1,2})\s*월');

/// 글자 인식이 '2026년 11월 20일 금요일'을 '202649 11월 202 금요일'처럼 잘못 읽은
/// 가운데 줄에서 날짜를 되살린다. 월과 요일이 읽혔고, 그 달에서 그 요일인 날짜 중
/// 월 뒤의 숫자에 들어 있는 것이 하나뿐일 때만 날짜로 본다(11월의 금요일 6·13·20·27 중
/// '202'에 든 것은 20). 날짜 말고 다른 글자가 남으면 메시지다.
String? fuzzyDaySeparator(String line, {DateTime? now}) {
  final today = now ?? DateTime.now();
  // 인스타그램 시각 줄 '오늘 오후 1:05' 의 콜론을 놓친 것('오늘 오후 105').
  final rel = RegExp(
    r'^(오늘|어제)\s*(오전|오후)?\s*[\d:.\s]{3,6}$',
  ).firstMatch(line.trim());
  if (rel != null) {
    return ymd(
      rel.group(1) == '오늘' ? today : today.subtract(const Duration(days: 1)),
    );
  }
  final wd = _weekdayWord.firstMatch(line);
  final mo = _monthWord.firstMatch(line);
  if (wd == null || mo == null) return null;
  final month = int.parse(mo.group(1)!);
  if (month < 1 || month > 12) return null;
  final rest = line
      .replaceAll(RegExp(r'\d'), '')
      .replaceAll(RegExp(r'[년월일]|요일|[화수목금토]|[\s.,:;()<>›〉❯»|_\-]'), '');
  if (rest.length > 1) return null;
  final digits = RegExp(
    r'\d+',
  ).allMatches(line.substring(mo.end)).map((m) => m.group(0)!).toList();
  if (digits.isEmpty) return null;
  final yearHit = RegExp(r'(20\d{2})').firstMatch(line.substring(0, mo.start));
  final weekday = '월화수목금토일'.indexOf(wd.group(1)!) + 1;
  String? pick(int year) {
    final days = <int>[
      for (var d = 1; d <= DateTime(year, month + 1, 0).day; d++)
        if (DateTime(year, month, d).weekday == weekday &&
            digits.any((s) => s.contains('$d')))
          d,
    ];
    // '20' 이 맞으면 '2' 는 그 안에 든 것이다 — 가장 긴 것 하나만 남긴다.
    final longest = days.where(
      (d) => !days.any((o) => o != d && '$o'.contains('$d')),
    );
    return longest.length == 1
        ? ymd(DateTime(year, month, longest.first))
        : null;
  }

  if (yearHit != null) return pick(int.parse(yearHit.group(1)!));
  // 연도가 없으면 오늘에 가장 가까운 지난 날짜(대화는 지나간 것을 캡처한다).
  final thisYear = pick(today.year);
  if (thisYear != null && !DateTime.parse(thisYear).isAfter(today)) {
    return thisYear;
  }
  return pick(today.year - 1);
}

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

  // 인스타그램 머리줄은 이름 바로 아래에 '최근 활동'이 붙는다 — 그 위의 이름 줄도 버린다.
  final header = <OcrBox>{};
  for (final p in sorted) {
    if (p.cy > h * 0.15 || !_presence.hasMatch(p.text.trim())) continue;
    for (final q in sorted) {
      if (!identical(q, p) &&
          q.bottom <= p.top + lineH * 0.3 &&
          p.top - q.bottom < lineH * 1.2 &&
          (q.left - p.left).abs() < w * 0.1) {
        header.add(q);
      }
    }
  }
  // 카카오톡은 1:1 대화에서도 상대 말풍선 묶음마다 이름을 다시 붙인다. 이름 글씨가 본문보다
  // 아주 작지는 않아서 크기만으로는 놓치므로, 여러 번 나온 짧은 줄도 이름 후보로 센다.
  final repeats = <String, int>{};
  for (final b in sorted) {
    final t = b.text.trim();
    repeats[t] = (repeats[t] ?? 0) + 1;
  }
  bool looksLikeName(String t) =>
      t.length <= 12 &&
      _letter.hasMatch(t) &&
      !_jamoOnly.hasMatch(t) &&
      !RegExp(r'[.?!~]$').hasMatch(t);
  // 이름 아래의 말풍선 글자는 이름보다 안쪽(오른쪽)에서 시작한다.
  bool nameAbove(OcrBox b) {
    for (final n in sorted) {
      if (identical(n, b) || n.top < b.bottom - lineH * 0.3) continue;
      // 이름과 말풍선 글자 사이에는 말풍선 안쪽 여백이 있다(카카오톡 실측 약 1.3줄).
      if (n.top - b.bottom > lineH * 2) break;
      if (_onlyClock.hasMatch(n.text.trim())) continue;
      if (n.left / w < (w - n.right) / w) {
        return n.left - b.left > lineH * 0.4;
      }
    }
    return false;
  }

  String? day = startDay;
  final lines =
      <({_Line? line, String? day, String? clock, String? name, bool sep})>[];
  _Line? lastMsg;
  final replyAt = <double>[];
  for (final b in sorted) {
    final t = b.text.trim();
    if (t.isEmpty || header.contains(b)) continue;
    // 상태 표시줄(맨 위)과 입력창(맨 아래).
    if (b.cy < h * 0.05 || b.cy > h * 0.95) continue;
    // 머리줄의 대화방 이름: 1:1 이면 말풍선 위 이름과 같고(예전 카카오톡은 왼쪽 정렬),
    // 단톡방이면 '동기 모임 4' 처럼 사람 수가 붙는다.
    if (b.cy < h * 0.12 &&
        looksLikeName(t) &&
        ((repeats[t] ?? 0) >= 2 ||
            RegExp(r'^\S.{0,20}\s\d{1,3}$').hasMatch(t))) {
      continue;
    }
    if (_chrome.hasMatch(t) || _readCount.hasMatch(t) || _system.hasMatch(t)) {
      if (_reply.hasMatch(t)) replyAt.add(b.bottom);
      continue;
    }
    final leftGap = b.left / w;
    final rightGap = (w - b.right) / w;
    final centered =
        (b.cx / w - 0.5).abs() < 0.12 && leftGap > 0.15 && rightGap > 0.15;
    if (centered) {
      final sep =
          chatDaySeparator(t, now: now) ?? fuzzyDaySeparator(t, now: now);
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
      // 머리줄 가운데의 대화방 이름.
      if (b.cy < h * 0.13) continue;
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
    var side = rightGap < 0.09 && rightGap < leftGap
        ? ChatSpeaker.me
        : (leftGap < rightGap || rightGap >= 0.09)
        ? ChatSpeaker.other
        : ChatSpeaker.unknown;
    // 바로 위 줄과 왼쪽 끝이 맞고 줄 간격이 좁으면 같은 말풍선의 다음 줄이다. 내 말풍선도
    // 글자는 왼쪽 정렬이라, 짧은 마지막 줄('dtXxDU1BiE')은 오른쪽 여백만 보면 상대 쪽이 된다.
    final prev = lastMsg;
    final continues =
        prev != null &&
        b.top - prev.box.bottom < lineH * 0.75 &&
        b.top > prev.box.top + lineH * 0.5 &&
        (b.left - prev.box.left).abs() < lineH * 0.6;
    if (continues && prev.side == ChatSpeaker.me) side = ChatSpeaker.me;
    // 상대 쪽의 작은 글씨 한 줄 = 말풍선 위에 붙는 이름(단톡방, 카카오톡은 1:1 도).
    final small = b.height < lineH * 0.82;
    if (side == ChatSpeaker.other &&
        !continues &&
        looksLikeName(t) &&
        (small || ((repeats[t] ?? 0) >= 2 && nameAbove(b)))) {
      lines.add((line: null, day: day, clock: null, name: t, sep: false));
      continue;
    }
    lastMsg = _Line(b, side);
    lines.add((line: lastMsg, day: day, clock: null, name: null, sep: false));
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
                  b.right > prev.right - lineH ||
                  // 내 말풍선 안의 글자도 왼쪽 정렬이라 짧은 다음 줄은 왼쪽 끝만 맞는다.
                  (b.left - prev.left).abs() < lineH * 0.6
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

  String textOf(int i) => msgs[i].boxes.map((b) => b.text.trim()).join(' ');
  String squash(String s) =>
      s.replaceAll(RegExp(r'\s+'), '').replaceAll(RegExp(r'(\.\.\.|…)$'), '');
  // 답장 알림 바로 아래에서, 앞에 나온 메시지와 같은 글이면 인용이다 — 같은 말을 두 번 세지 않는다.
  final quotes = <int>{};
  for (final y in replyAt) {
    final i = msgs.indexWhere((m) => m.boxes.first.top >= y - 2);
    if (i <= 0) continue;
    final q = squash(textOf(i));
    if (q.length >= 2 &&
        [
          for (var j = 0; j < i; j++) squash(textOf(j)),
        ].any((t) => t.contains(q))) {
      quotes.add(i);
    }
  }
  final kept = [
    for (var i = 0; i < msgs.length; i++)
      if (!quotes.contains(i)) i,
  ];
  return ChatTranscript([
    for (var k = 0; k < kept.length; k++)
      ChatMessage(
        index: k,
        speaker: msgs[kept[k]].side,
        name: msgs[kept[k]].name,
        day: msgs[kept[k]].day,
        time: msgs[kept[k]].time,
        text: textOf(kept[k]),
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
