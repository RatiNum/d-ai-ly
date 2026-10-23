import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel;

import '../../core/launch/app_actions.dart';
import '../../core/platform/platform_caps.dart';
import '../suggestions/clipboard_offer.dart';

/// 다른 앱의 '공유'로 받은 것 하나 — 글, 또는 사진(앱 캐시에 복사한 파일 경로).
typedef SharedItem = ({String? text, String? imagePath});

/// MainActivity 의 `daily/share` 채널. 테스트가 가짜로 바꿔 끼운다.
abstract class ShareGateway {
  /// 들고 있던 공유를 꺼내고 비운다. 없으면 null.
  Future<SharedItem?> takeShared();
}

class _ChannelGateway implements ShareGateway {
  static const _channel = MethodChannel('daily/share');

  @override
  Future<SharedItem?> takeShared() async {
    final m = await _channel.invokeMapMethod<String, Object?>('takeShared');
    if (m == null) return null;
    final text = m['text'];
    final path = m['imagePath'];
    return (
      text: text is String ? text : null,
      imagePath: path is String ? path : null,
    );
  }
}

/// 공유 받기 — 다른 앱에서 '공유 → D-AI-LY' 로 보낸 글·사진을 앱이 뜨거나 돌아올 때 한 번
/// 꺼낸다. 글은 입력창 위에서 "공유한 문장: '…'" 으로 넣을지 묻고(문장은 저장하지 않는다),
/// 사진은 셸이 영수증·일정 사진 중 무엇으로 읽을지 묻는다([ReadSharedImage]).
///
/// Android 만 받는다. iOS 는 공유 확장(별도 Xcode 타깃)이 있어야 해서 아직 없다.
class ShareReceiver {
  ShareReceiver._();

  /// 테스트가 채널을 가짜로, 지원 판정을 고정으로 바꾼다.
  @visibleForTesting
  static ShareGateway? debugGateway;
  @visibleForTesting
  static bool? debugSupportedOverride;

  static bool _polling = false;

  @visibleForTesting
  static void debugReset() {
    debugGateway = null;
    debugSupportedOverride = null;
    _polling = false;
  }

  /// 받은 것이 있으면 글은 [offers] 의 묻기 줄로, 사진은 셸로 넘긴다. 시작과 복귀가
  /// 겹쳐 와도 한 번만 꺼낸다.
  static Future<void> poll(ClipboardOfferController offers) async {
    if (_polling || !(debugSupportedOverride ?? PlatformCaps.shareTarget)) {
      return;
    }
    _polling = true;
    try {
      final item = await (debugGateway ?? _ChannelGateway()).takeShared();
      final path = item?.imagePath;
      final text = item?.text?.trim();
      if (path != null && path.isNotEmpty) {
        AppActionBus.instance.dispatch(ReadSharedImage(path));
      } else if (text != null && text.isNotEmpty) {
        offers.offerShared(text);
      }
    } catch (e) {
      // 공유 받기는 부가 기능 — 실패해도 앱 흐름을 막지 않는다.
      debugPrint('shared item unavailable: $e');
    } finally {
      _polling = false;
    }
  }
}
