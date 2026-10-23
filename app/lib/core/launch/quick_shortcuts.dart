import 'package:flutter/foundation.dart'
    show debugPrint, listEquals, visibleForTesting;
import 'package:quick_actions/quick_actions.dart';

import '../../l10n/app_localizations.dart';
import '../platform/platform_caps.dart';
import 'app_actions.dart';

/// 바로가기 플러그인의 두 호출 — 테스트가 가짜로 바꿔 끼운다.
abstract class ShortcutGateway {
  /// 바로가기로 켜졌거나(초기화 때 한 번) 앞으로 올 때마다 [handler] 가 그 종류를 받는다.
  Future<void> initialize(void Function(String type) handler);

  Future<void> setShortcutItems(List<ShortcutItem> items);
}

class _PluginGateway implements ShortcutGateway {
  static const _plugin = QuickActions();

  @override
  Future<void> initialize(void Function(String type) handler) =>
      _plugin.initialize(handler);

  @override
  Future<void> setShortcutItems(List<ShortcutItem> items) =>
      _plugin.setShortcutItems(items);
}

/// 앱 아이콘을 길게 눌렀을 때 뜨는 바로가기 — 지출 기록·일정 추가·검색.
///
/// 셸이 뜰 때 [install] 한다. 바로가기로 켜지면 플러그인이 그 종류를 넘겨 주고(막 켜진
/// 앱도 초기화가 끝나면 넘겨 준다), [AppActionBus] 가 셸이 뜰 때까지 들고 있다가
/// 수행한다. 제목은 화면 언어를 따른다 — 설정에서 언어를 바꾸면 다시 건다.
class QuickShortcuts {
  QuickShortcuts._();

  static const expense = 'shortcut_expense';
  static const event = 'shortcut_event';
  static const search = 'shortcut_search';

  /// 테스트가 플러그인을 가짜로, 지원 판정을 고정으로 바꾼다.
  @visibleForTesting
  static ShortcutGateway? debugGateway;
  @visibleForTesting
  static bool? debugSupportedOverride;

  /// 핸들러는 프로세스마다 한 번만 건다 — 다시 걸면 켜질 때 받은 바로가기를 또 받는다.
  static bool _initialized = false;

  /// 마지막으로 건 제목 — 같으면 다시 걸지 않는다.
  static List<String>? _titles;

  @visibleForTesting
  static void debugReset() {
    _initialized = false;
    _titles = null;
    debugGateway = null;
    debugSupportedOverride = null;
  }

  /// 바로가기 종류 → 셸이 수행할 동작. 모르는 종류(옛 버전이 남긴 것)는 null.
  static AppAction? actionFor(String type) => switch (type) {
    expense => const OpenQuickMoney(),
    event => const OpenQuickEvent(),
    search => const OpenSearch(),
    _ => null,
  };

  /// 바로가기를 [l] 의 제목으로 건다(처음 한 번은 받을 준비도 한다).
  static Future<void> install(AppLocalizations l) async {
    if (!(debugSupportedOverride ?? PlatformCaps.appShortcuts)) return;
    final gateway = debugGateway ?? _PluginGateway();
    final titles = [l.shortcutExpense, l.shortcutEvent, l.shortcutSearch];
    try {
      if (!_initialized) {
        _initialized = true;
        await gateway.initialize(_onShortcut);
      }
      if (listEquals(titles, _titles)) return;
      _titles = titles;
      await gateway.setShortcutItems([
        ShortcutItem(type: expense, localizedTitle: titles[0]),
        ShortcutItem(type: event, localizedTitle: titles[1]),
        ShortcutItem(type: search, localizedTitle: titles[2]),
      ]);
    } catch (e) {
      _titles = null; // 다음에 다시 건다
      // 바로가기는 부가 기능 — 실패해도 앱 흐름을 막지 않는다.
      debugPrint('quick shortcuts unavailable: $e');
    }
  }

  static void _onShortcut(String type) {
    final action = actionFor(type);
    if (action != null) AppActionBus.instance.dispatch(action);
  }
}
