// 앱 아이콘 바로가기 — 지출 기록·일정 추가·검색을 앱 언어의 제목으로 걸고, 눌린 종류를
// 셸이 수행할 동작으로 바꿔 통로에 넣는다. 막 켜진 앱(셸 전)에 온 것도 버리지 않는다.
import 'package:daily_app/core/launch/app_actions.dart';
import 'package:daily_app/core/launch/quick_shortcuts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:quick_actions/quick_actions.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Fake implements ShortcutGateway {
  void Function(String type)? handler;
  List<ShortcutItem> items = const [];
  int initialized = 0;

  /// 바로가기로 켜졌을 때 — 플러그인은 초기화 직후 그 종류를 넘겨 준다.
  String? launchedWith;

  @override
  Future<void> initialize(void Function(String type) handler) async {
    initialized++;
    this.handler = handler;
    final launched = launchedWith;
    if (launched != null) handler(launched);
  }

  @override
  Future<void> setShortcutItems(List<ShortcutItem> items) async {
    this.items = items;
  }
}

void main() {
  late _Fake fake;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppActionBus.instance.debugReset();
    QuickShortcuts.debugReset();
    fake = _Fake();
    QuickShortcuts.debugGateway = fake;
    QuickShortcuts.debugSupportedOverride = true;
  });

  tearDown(() {
    QuickShortcuts.debugReset();
    AppActionBus.instance.debugReset();
  });

  test('바로가기 셋을 앱 언어의 제목으로 건다', () async {
    await QuickShortcuts.install();
    expect(fake.initialized, 1);
    expect(fake.items.map((i) => (i.type, i.localizedTitle)), [
      ('shortcut_expense', '지출 기록'),
      ('shortcut_event', '일정 추가'),
      ('shortcut_search', '검색'),
    ]);

    SharedPreferences.setMockInitialValues({'language_choice': 'en'});
    await QuickShortcuts.install();
    expect(fake.initialized, 1, reason: '핸들러는 한 번만');
    expect(fake.items.map((i) => i.localizedTitle), [
      'Log expense',
      'Add event',
      'Search',
    ]);
  });

  test('눌린 바로가기는 셸이 수행할 동작이 된다', () async {
    await QuickShortcuts.install();
    final got = <AppAction>[];
    AppActionBus.instance.addHandler((a) {
      got.add(a);
      return true;
    });
    fake.handler!('shortcut_expense');
    fake.handler!('shortcut_event');
    fake.handler!('shortcut_search');
    fake.handler!('shortcut_unknown');
    expect(got.map((a) => a.runtimeType), [
      OpenQuickMoney,
      OpenQuickEvent,
      OpenSearch,
    ]);
    expect((got.first as OpenQuickMoney).kind, 'expense');
  });

  test('바로가기로 막 켜진 앱 — 셸이 뜨기 전에 온 동작을 들고 있다', () async {
    fake.launchedWith = 'shortcut_event';
    await QuickShortcuts.install();
    expect(AppActionBus.instance.pending, [isA<OpenQuickEvent>()]);
  });

  test('바로가기가 없는 플랫폼(macOS·Windows)에서는 플러그인을 부르지 않는다', () async {
    QuickShortcuts.debugSupportedOverride = false;
    await QuickShortcuts.install();
    expect(fake.initialized, 0);
    expect(fake.items, isEmpty);
  });
}
