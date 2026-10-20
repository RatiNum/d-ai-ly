import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart' show AppLifecycleListener, debugPrint;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/clipboard_suggest.dart';

/// 설정 > 복사한 문장 제안(기본 on). 토글하면 무효화한다.
final clipboardSuggestEnabledProvider = FutureProvider<bool>(
  (_) => const ClipboardSuggestPrefs().enabled(),
);

/// 지금 입력창 위에 묻고 있는 복사한 문장 — "복사한 문장: '내일 7시 강남역 저녁'".
///
/// 클립보드는 앱이 앞에 있을 때만 읽는다 — 앱이 다시 앞으로 올 때(macOS 는 창이 활성화될
/// 때)와 입력창에 들어갈 때 한 번씩. 문장은 메모리에만 두고, 같은 문장을 두 번 묻지 않도록
/// 마지막으로 물은 문장의 지문만 기기 설정에 남긴다.
final clipboardOfferProvider =
    NotifierProvider<ClipboardOfferController, String?>(
      ClipboardOfferController.new,
    );

class ClipboardOfferController extends Notifier<String?> {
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
  String? build() {
    final lifecycle = AppLifecycleListener(onResume: () => unawaited(check()));
    ref.onDispose(lifecycle.dispose);
    return null;
  }

  /// 클립보드를 한 번 읽어, 바뀌었고 기록처럼 보이고 처음 보는 문장이면 묻는다.
  Future<void> check() async {
    final now = DateTime.now();
    final last = _lastRead;
    if (_reading || (last != null && now.difference(last) < minGap)) return;
    _reading = true;
    _lastRead = now;
    try {
      const prefs = ClipboardSuggestPrefs();
      if (!await prefs.enabled()) return;
      // 글이 없으면 읽지 않는다(iOS 는 읽을 때마다 붙여넣기 허락을 묻는다).
      if (!await Clipboard.hasStrings()) return;
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      final text = normalizeClipText(data?.text ?? '');
      if (text.isEmpty) return;
      final hash = clipHash(text);
      if (hash == _lastSeen) return;
      _lastSeen = hash;
      if (hash == _lastSubmitted || !looksLikeRecord(text)) return;
      if (await prefs.lastOffered() == hash) return;
      await prefs.setLastOffered(hash);
      state = text;
    } catch (e) {
      debugPrint('clipboard check skipped: $e');
    } finally {
      _reading = false;
    }
  }

  /// 입력바가 문장을 보냈다 — 묻던 것은 내리고(넣었거나 넘어간 것이다), 그 문장은
  /// 나중에 클립보드에서 다시 묻지 않는다.
  void noteSubmitted(String text) {
    _lastSubmitted = clipHash(normalizeClipText(text));
    state = null;
  }

  /// [넣기]·고쳐서 입력 — 묻던 문장을 꺼내고 내린다.
  String? take() {
    final t = state;
    state = null;
    return t;
  }

  /// [×]·설정 끄기.
  void dismiss() => state = null;
}
