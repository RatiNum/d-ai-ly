// 홈 위젯 아래 줄 버튼 — 간편 입력에 보이는 지출 분류 앞의 셋 + 더보기를 위젯 데이터로
// 만들고, 버튼이 연 주소(daily://quick?kind=expense&category=…)를 간편 입력 동작으로 바꾼다.
// 버튼으로 막 켜진 앱(셸 전)에 온 주소도 버리지 않는다.
import 'dart:async';
import 'dart:io';
import 'dart:ui' show Locale;

import 'package:daily_app/core/launch/app_actions.dart';
import 'package:daily_app/core/launch/widget_launch.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

class _Fake implements WidgetLaunchGateway {
  Uri? launchedWith;
  int initialReads = 0;
  final clickController = StreamController<Uri?>();

  @override
  Future<Uri?> initialUri() async {
    initialReads++;
    return launchedWith;
  }

  @override
  Stream<Uri?> clicks() => clickController.stream;
}

List<QuickCategory> _visible(List<String> ids) =>
    resolveVisible(QuickMoneyKind.expense, ids);

void main() {
  final ko = lookupAppLocalizations(const Locale('ko'));

  group('주소 → 간편 입력 동작', () {
    test('분류가 있으면 그 분류, 없으면(더보기) 1단계', () {
      final cafe =
          WidgetLaunch.actionFor(
                Uri.parse('daily://quick?kind=expense&category=카페'),
              )
              as OpenQuickMoney;
      expect((cafe.kind, cafe.category), ('expense', '카페'));

      final more =
          WidgetLaunch.actionFor(Uri.parse('daily://quick?kind=expense'))
              as OpenQuickMoney;
      expect((more.kind, more.category), ('expense', null));

      final blank =
          WidgetLaunch.actionFor(
                Uri.parse('daily://quick?kind=expense&category=%20'),
              )
              as OpenQuickMoney;
      expect(blank.category, isNull);
    });

    test('만든 주소는 한글 분류를 담아 돌아온다(미분류는 열쇠 other)', () {
      for (final category in ['식비', '술·유흥', 'other']) {
        final uri = WidgetLaunch.quickUri(category: category);
        expect(uri.toString(), startsWith('daily://quick?kind=expense'));
        final action =
            WidgetLaunch.actionFor(Uri.parse(uri.toString())) as OpenQuickMoney;
        expect(action.category, category);
      }
    });

    test('위젯 본문 탭(빈 주소)·다른 주소는 아무것도 열지 않는다', () {
      expect(WidgetLaunch.actionFor(null), isNull);
      expect(WidgetLaunch.actionFor(Uri()), isNull);
      expect(WidgetLaunch.actionFor(Uri.parse('')), isNull);
      expect(WidgetLaunch.actionFor(Uri.parse('daily://search')), isNull);
      expect(
        WidgetLaunch.actionFor(Uri.parse('https://quick?category=식비')),
        isNull,
      );
    });
  });

  group('설치', () {
    late _Fake fake;

    setUp(() {
      AppActionBus.instance.debugReset();
      WidgetLaunch.debugReset();
      fake = _Fake();
      WidgetLaunch.debugGateway = fake;
      WidgetLaunch.debugSupportedOverride = true;
    });

    tearDown(() {
      WidgetLaunch.debugReset();
      AppActionBus.instance.debugReset();
    });

    test('버튼으로 막 켜진 앱 — 셸이 뜨기 전에 온 동작을 들고 있고, 한 번만 읽는다', () async {
      fake.launchedWith = WidgetLaunch.quickUri(category: '간식');
      await WidgetLaunch.install();
      await WidgetLaunch.install(); // 앱을 다시 만들어도
      expect(fake.initialReads, 1);
      final pending = AppActionBus.instance.pending;
      expect(pending, hasLength(1));
      expect((pending.single as OpenQuickMoney).category, '간식');
    });

    test('떠 있는 동안 눌린 버튼은 그때마다 셸에 넘기고, 본문 탭은 무시한다', () async {
      await WidgetLaunch.install();
      final got = <AppAction>[];
      AppActionBus.instance.addHandler((a) {
        got.add(a);
        return true;
      });
      fake.clickController
        ..add(WidgetLaunch.quickUri(category: '교통'))
        ..add(Uri())
        ..add(WidgetLaunch.quickUri());
      await pumpEventQueue();
      expect(got.map((a) => (a as OpenQuickMoney).category), ['교통', null]);
    });

    test('위젯이 없는 플랫폼에서는 플러그인을 부르지 않는다', () async {
      WidgetLaunch.debugSupportedOverride = false;
      await WidgetLaunch.install();
      expect(fake.initialReads, 0);
      expect(fake.clickController.hasListener, isFalse);
    });
  });

  group('위젯 버튼 데이터', () {
    test('기본 목록이면 식비·카페·간식 + 더보기, 주소는 그 분류를 연다', () {
      final data = widgetQuickButtons(ko, _visible(const []));
      expect(data['widget_quick0_text'], '🍚 식비');
      expect(data['widget_quick1_text'], '☕ 카페');
      expect(data['widget_quick2_text'], '🍦 간식');
      expect(data['widget_quick3_text'], '더보기');
      expect(data['widget_quick0_desc'], '식비 지출 기록');
      expect(data['widget_quick3_desc'], '간편 입력');
      final first =
          WidgetLaunch.actionFor(Uri.parse(data['widget_quick0_uri']!))
              as OpenQuickMoney;
      expect(first.category, '식비');
      final more =
          WidgetLaunch.actionFor(Uri.parse(data['widget_quick3_uri']!))
              as OpenQuickMoney;
      expect(more.category, isNull);
    });

    test('사용자가 고친 순서를 따르고, 미분류는 기타로 보이며 열쇠로 연다', () {
      final data = widgetQuickButtons(
        ko,
        _visible(const ['taxi', 'other', 'cafe', 'meal']),
      );
      expect(
        [for (var i = 0; i < 3; i++) data['widget_quick${i}_text']],
        ['🚕 택시', '💸 기타', '☕ 카페'],
      );
      final other =
          WidgetLaunch.actionFor(Uri.parse(data['widget_quick1_uri']!))
              as OpenQuickMoney;
      expect(other.category, 'other');
    });

    test('보이는 분류가 셋보다 적으면 남는 칸은 비워 위젯이 숨긴다', () {
      final data = widgetQuickButtons(ko, _visible(const ['cafe']));
      expect(data['widget_quick0_text'], '☕ 카페');
      for (final k in ['text', 'desc', 'uri']) {
        expect(data['widget_quick1_$k'], '', reason: k);
        expect(data['widget_quick2_$k'], '', reason: k);
      }
      expect(data['widget_quick3_text'], '더보기');
    });

    test('영어에서도 분류 이름은 기록되는 이름 그대로, 문구만 바뀐다', () {
      final en = lookupAppLocalizations(const Locale('en'));
      final data = widgetQuickButtons(en, _visible(const []));
      expect(data['widget_quick0_text'], '🍚 식비');
      expect(data['widget_quick0_desc'], 'Log 식비 expense');
      expect(data['widget_quick3_text'], 'More');
    });
  });

  test('Android 위젯이 같은 칸·같은 키를 읽는다(코틀린은 여기서 빌드되지 않는다)', () {
    final layout = File(
      'android/app/src/main/res/layout/daily_widget.xml',
    ).readAsStringSync();
    final provider = File(
      'android/app/src/main/kotlin/com/ratinum/daily_app/DailyWidgetProvider.kt',
    ).readAsStringSync();
    expect(layout, contains('@+id/daily_widget_quick"'));
    for (var i = 0; i < widgetQuickSlots; i++) {
      expect(layout, contains('@+id/daily_widget_quick$i"'), reason: '$i');
      expect(provider, contains('R.id.daily_widget_quick$i'), reason: '$i');
    }
    for (final k in ['text', 'desc', 'uri']) {
      expect(provider, contains('"widget_quick\${i}_$k"'), reason: k);
    }
    expect(provider, contains('HomeWidgetLaunchIntent.getActivity('));
    expect(provider, contains('Uri.parse(uri)'));
  });

  test('버튼 주소를 Flutter 딥 링크가 화면 경로로 밀어 넣지 않는다(이 앱에는 경로가 없다)', () {
    final manifest = File(
      'android/app/src/main/AndroidManifest.xml',
    ).readAsStringSync();
    expect(
      RegExp(
        r'android:name="flutter_deeplinking_enabled"\s*android:value="false"',
      ).hasMatch(manifest),
      isTrue,
    );
  });
}
