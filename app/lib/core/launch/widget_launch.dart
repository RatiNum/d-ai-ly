import 'dart:async' show StreamSubscription;

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:home_widget/home_widget.dart';

import '../../features/expenses/data/quick_money_catalog.dart';
import '../../l10n/app_localizations.dart';
import '../platform/platform_caps.dart';
import 'app_actions.dart';

/// 홈 위젯 버튼의 두 신호 — 버튼으로 막 켜졌을 때의 주소와, 앱이 떠 있는 동안 눌린 주소.
/// 테스트가 가짜로 바꿔 끼운다.
abstract class WidgetLaunchGateway {
  Future<Uri?> initialUri();

  Stream<Uri?> clicks();
}

class _PluginGateway implements WidgetLaunchGateway {
  @override
  Future<Uri?> initialUri() => HomeWidget.initiallyLaunchedFromHomeWidget();

  @override
  Stream<Uri?> clicks() => HomeWidget.widgetClicked;
}

/// 홈 위젯 아래 줄 버튼 → 간편 입력. 버튼마다 `daily://quick?kind=expense&category=식비`
/// 주소로 앱을 켜고(DailyWidgetProvider 의 HomeWidgetLaunchIntent), 앱은 그 주소를
/// [OpenQuickMoney] 로 바꿔 [AppActionBus] 에 넣는다 — 셸이 그 분류의 금액 단계로 연다.
class WidgetLaunch {
  WidgetLaunch._();

  static const scheme = 'daily';
  static const quickHost = 'quick';

  /// 테스트가 플러그인을 가짜로, 지원 판정을 고정으로 바꾼다.
  @visibleForTesting
  static WidgetLaunchGateway? debugGateway;
  @visibleForTesting
  static bool? debugSupportedOverride;

  static bool _installed = false;
  static StreamSubscription<Uri?>? _clicks;

  @visibleForTesting
  static void debugReset() {
    _clicks?.cancel();
    _clicks = null;
    _installed = false;
    debugGateway = null;
    debugSupportedOverride = null;
  }

  /// 간편 입력을 여는 주소. [category] 는 분류 이름(미분류는 열쇠 'other'), 없으면 1단계.
  static Uri quickUri({String? category}) => Uri(
    scheme: scheme,
    host: quickHost,
    queryParameters: {'kind': 'expense', 'category': ?category},
  );

  /// 위젯에서 온 주소 → 셸 동작. 위젯 본문 탭(빈 주소)·모르는 주소는 null.
  static AppAction? actionFor(Uri? uri) {
    if (uri == null || uri.scheme != scheme || uri.host != quickHost) {
      return null;
    }
    final q = uri.queryParameters;
    final category = q['category']?.trim();
    return OpenQuickMoney(
      kind: q['kind'] == 'income' ? 'income' : 'expense',
      category: category == null || category.isEmpty ? null : category,
    );
  }

  /// 셸이 뜰 때 — 버튼으로 막 켜졌으면 그 주소를, 떠 있는 동안 눌린 버튼은 그때마다 받는다.
  /// 켤 때의 주소는 프로세스마다 한 번만 읽는다(앱을 다시 만들어도 같은 시트를 또 열지 않게).
  static Future<void> install() async {
    if (_installed || !(debugSupportedOverride ?? PlatformCaps.homeWidget)) {
      return;
    }
    _installed = true;
    final gateway = debugGateway ?? _PluginGateway();
    try {
      _clicks = gateway.clicks().listen(
        _dispatch,
        onError: (Object e) => debugPrint('widget click skipped: $e'),
      );
      _dispatch(await gateway.initialUri());
    } catch (e) {
      // 위젯은 부가 기능 — 실패해도 앱 흐름을 막지 않는다.
      debugPrint('widget launch unavailable: $e');
    }
  }

  static void _dispatch(Uri? uri) {
    final action = actionFor(uri);
    if (action != null) AppActionBus.instance.dispatch(action);
  }
}

/// 위젯 버튼의 그림 글자. 위젯(RemoteViews)은 앱의 아이콘 글꼴을 그릴 수 없어 분류마다
/// 이모지를 쓴다 — 오래된 기기에서도 보이도록 대부분 Unicode 6~7 의 것으로 골랐다.
const _quickEmoji = <String, String>{
  'meal': '🍚',
  'cafe': '☕',
  'snack': '🍦',
  'delivery': '🛵',
  'convenience': '🏪',
  'grocery': '🛒',
  'drinks': '🍺',
  'transit': '🚌',
  'taxi': '🚕',
  'fuel': '⛽',
  'car': '🚗',
  'shopping': '🛍️',
  'beauty': '💄',
  'electronics': '💻',
  'household': '📦',
  'rent': '🏠',
  'utilities': '💡',
  'phone': '📱',
  'subscription': '📺',
  'medical': '🏥',
  'pharmacy': '💊',
  'fitness': '🏋️',
  'culture': '🎬',
  'travel': '✈️',
  'hobby': '🎨',
  'games': '🎮',
  'education': '🎓',
  'books': '📚',
  'occasions': '🎉',
  'gifts': '🎁',
  'dating': '💕',
  'pets': '🐾',
  'insurance': '🛡️',
  'tax': '🏛️',
  'donation': '💝',
};

/// 목록에 없는 분류(미분류 포함)의 그림 글자.
const _quickEmojiFallback = '💸';

/// 위젯 아래 줄 버튼 수 — 분류 셋 + 더보기.
const widgetQuickSlots = 4;

/// 위젯 아래 줄 버튼 데이터 — 간편 입력에 보이는 지출 분류 앞의 셋([visible] 순서) +
/// 더보기. 키는 DailyWidgetProvider.kt 와 1:1(`widget_quick{0..3}_{text,desc,uri}`).
/// 보이는 분류가 셋보다 적으면 그 칸은 빈 값이라 위젯이 숨긴다.
Map<String, String> widgetQuickButtons(
  AppLocalizations l,
  List<QuickCategory> visible,
) {
  final data = <String, String>{};
  void slot(int i, {String text = '', String desc = '', Uri? uri}) {
    data['widget_quick${i}_text'] = text;
    data['widget_quick${i}_desc'] = desc;
    data['widget_quick${i}_uri'] = uri?.toString() ?? '';
  }

  for (var i = 0; i < widgetQuickSlots - 1; i++) {
    if (i >= visible.length) {
      slot(i);
      continue;
    }
    final c = visible[i];
    final name = c.name ?? l.otherCategory;
    slot(
      i,
      text: '${_quickEmoji[c.id] ?? _quickEmojiFallback} $name',
      desc: l.widgetQuickDesc(name),
      uri: WidgetLaunch.quickUri(category: c.name ?? c.id),
    );
  }
  slot(
    widgetQuickSlots - 1,
    text: l.widgetQuickMore,
    desc: l.quickEntry,
    uri: WidgetLaunch.quickUri(),
  );
  return data;
}
