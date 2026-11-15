import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show immutable, visibleForTesting;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart'
    show AppLifecycleListener, StringCharacters, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../chat/data/chat_text_parser.dart' show looksLikeChat;
import 'data/clipboard_suggest.dart';

/// 설정 > 복사한 문장 제안(기본 on). 토글하면 무효화한다.
final clipboardSuggestEnabledProvider = FutureProvider<bool>(
  (_) => const ClipboardSuggestPrefs().enabled(),
);

/// 묻는 문장이 어디서 왔나 — 복사해 둔 것인가, 다른 앱에서 공유받은 것인가.
enum ClipSource { clipboard, share }

/// 입력창 위에서 넣을지 묻는 문장 하나. 어디서 왔는지에 따라 앞말만 다르다
/// ("복사한 문장: '…'" / "공유한 문장: '…'").
@immutable
class ClipOffer {
  const ClipOffer(this.text, {this.source = ClipSource.clipboard, this.chat});

  final String text;
  final ClipSource source;

  /// 대화(여러 사람이 말한 줄)면 줄바꿈을 살린 원문 — 입력바로 넣지 않고 대화 읽기로
  /// 보낸다("복사한 대화: '…'" [대화에서 찾기]). 메모리에만 둔다.
  final String? chat;
}

/// 지금 입력창 위에 묻고 있는 문장 — "복사한 문장: '내일 7시 강남역 저녁'".
///
/// 클립보드는 앱이 앞에 있을 때만 읽는다 — 앱이 다시 앞으로 올 때(macOS 는 창이 활성화될
/// 때)와 입력창에 들어갈 때 한 번씩. 문장은 메모리에만 두고, 같은 문장을 두 번 묻지 않도록
/// 마지막으로 물은 문장의 지문만 기기 설정에 남긴다. 다른 앱에서 공유받은 문장도 같은 줄로
/// 묻는다([offerShared]).
final clipboardOfferProvider =
    NotifierProvider<ClipboardOfferController, ClipOffer?>(
      ClipboardOfferController.new,
    );

class ClipboardOfferController extends Notifier<ClipOffer?> {
  /// 앞으로 오기와 입력창 포커스가 겹쳐 오면 한 번만 읽는다(iOS 는 읽을 때마다 묻는다).
  /// 테스트는 실제 시계 대신 0 으로 둔다.
  @visibleForTesting
  static Duration minGap = const Duration(seconds: 1);

  /// 지난번에 읽은 문장의 지문 — 바뀌지 않았으면 다시 따지지 않는다.
  String? _lastSeen;

  /// 방금 입력바로 보낸 문장의 지문 — 사용자가 친 말을 도로 묻지 않는다.
  String? _lastSubmitted;
  DateTime? _lastRead;
  bool _reading = false;

  @override
  ClipOffer? build() {
    final lifecycle = AppLifecycleListener(onResume: () => unawaited(check()));
    ref.onDispose(lifecycle.dispose);
    return null;
  }

  bool get _sharing => state?.source == ClipSource.share;

  /// 클립보드를 한 번 읽어, 바뀌었고 기록처럼 보이고 처음 보는 문장이면 묻는다. 공유받은
  /// 문장을 묻는 동안에는 읽지 않는다(사용자가 골라 보낸 것이 먼저다).
  Future<void> check() async {
    final now = DateTime.now();
    final last = _lastRead;
    if (_sharing) return;
    if (_reading || (last != null && now.difference(last) < minGap)) return;
    _reading = true;
    _lastRead = now;
    try {
      const prefs = ClipboardSuggestPrefs();
      if (!await prefs.enabled()) return;
      // 글이 없으면 읽지 않는다(iOS 는 읽을 때마다 붙여넣기 허락을 묻는다).
      if (!await Clipboard.hasStrings()) return;
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final raw = data?.text ?? '';
      final text = normalizeClipText(raw);
      if (text.isEmpty) return;
      final hash = clipHash(text);
      if (hash == _lastSeen) return;
      _lastSeen = hash;
      // 대화는 길어도(기록 한 줄 길이를 넘어도) 대화 읽기로 묻는다.
      final chat = looksLikeChat(raw);
      if (hash == _lastSubmitted || (!chat && !looksLikeRecord(text))) return;
      if (await prefs.lastOffered() == hash) return;
      // 읽는 사이 공유받은 문장을 묻기 시작했으면 덮지 않고, 다음에 다시 따진다.
      if (_sharing) {
        _lastSeen = null;
        return;
      }
      await prefs.setLastOffered(hash);
      state = ClipOffer(text, chat: chat ? raw : null);
    } catch (e) {
      debugPrint('clipboard check skipped: $e');
    } finally {
      _reading = false;
    }
  }

  /// 다른 앱에서 공유받은 문장 — "공유한 문장: '…'" 으로 묻는다. 사용자가 골라 보낸
  /// 것이라 기록처럼 보이는지는 따지지 않고(복사한 문장 제안 설정과도 무관하다), 너무 길면
  /// 기록 한 줄 길이로 자른다. 문장은 메모리에만 두고 어디에도 저장하지 않는다.
  void offerShared(String raw) {
    final text = normalizeClipText(raw);
    if (text.isEmpty) return;
    if (looksLikeChat(raw)) {
      // 공유한 대화는 자르지 않는다 — 대화 읽기가 줄 단위로 읽는다.
      _lastSeen = clipHash(text);
      state = ClipOffer(text, source: ClipSource.share, chat: raw);
      return;
    }
    final chars = text.characters;
    final cut = chars.length > ClipboardRules.maxLength
        ? chars.take(ClipboardRules.maxLength).toString()
        : text;
    // 같은 문장이 클립보드에도 있으면 나중에 클립보드로 또 묻지 않는다.
    _lastSeen = clipHash(text);
    state = ClipOffer(cut, source: ClipSource.share);
  }

  /// 입력바가 문장을 보냈다 — 묻던 것은 내리고(넣었거나 넘어간 것이다), 그 문장은
  /// 나중에 클립보드에서 다시 묻지 않는다.
  void noteSubmitted(String text) {
    _lastSubmitted = clipHash(normalizeClipText(text));
    state = null;
  }

  /// [대화에서 찾기] — 묻던 대화의 원문을 꺼내고 내린다.
  String? takeChat() {
    final t = state?.chat;
    state = null;
    return t;
  }

  /// [넣기]·고쳐서 입력 — 묻던 문장을 꺼내고 내린다.
  String? take() {
    final t = state?.text;
    state = null;
    return t;
  }

  /// [×]·설정 끄기.
  void dismiss() => state = null;
}
