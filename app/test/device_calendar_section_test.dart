// 설정의 '기기 캘린더' 묶음 — 플랫폼별 노출, 처음 켤 때 권한, 거부 안내와 다시 시도,
// 볼 캘린더 체크·쓸 캘린더 고르기가 저장되는지 본다.
import 'package:daily_app/core/platform/platform_caps.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/calendar/device/device_calendar_gateway.dart';
import 'package:daily_app/features/calendar/device/device_calendar_provider.dart';
import 'package:daily_app/features/calendar/device/device_calendar_section.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_device_calendar_gateway.dart';

const _work = DeviceCalendarInfo(
  id: 'c1',
  name: '회사',
  color: 0xFF2962FF,
  accountName: 'me@work.example',
);
const _family = DeviceCalendarInfo(id: 'c2', name: '가족', isDefault: true);
const _holidays = DeviceCalendarInfo(
  id: 'c3',
  name: '대한민국 공휴일',
  isReadOnly: true,
);

final _denied = keepAll(
  '캘린더 접근을 허용하지 않아 기기 캘린더를 쓸 수 없어요. 다시 시도하거나 기기 설정에서 '
  'D-AI-LY 의 캘린더 접근을 켜 주세요.',
);

FakeDeviceCalendarGateway _gateway({
  bool supported = true,
  bool granted = true,
  bool grantOnRequest = true,
  List<DeviceCalendarInfo> calendars = const [_work, _family, _holidays],
}) => FakeDeviceCalendarGateway(
  supported: supported,
  granted: granted,
  grantOnRequest: grantOnRequest,
  calendars: calendars,
);

Future<void> _pump(
  WidgetTester tester,
  FakeDeviceCalendarGateway gateway, {
  Map<String, Object> prefs = const {},
  ThemeData? theme,
  double textScale = 1,
  Size? size,
}) async {
  SharedPreferences.setMockInitialValues(prefs);
  if (size != null) {
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
  }
  await tester.pumpWidget(
    ProviderScope(
      key: UniqueKey(),
      overrides: [deviceCalendarGatewayProvider.overrideWithValue(gateway)],
      child: MaterialApp(
        theme: theme,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        locale: const Locale('ko'),
        home: MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(textScale)),
          child: Scaffold(
            body: ListView(children: const [DeviceCalendarSection()]),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<SharedPreferences> _prefs() => SharedPreferences.getInstance();

SwitchListTile _switch(WidgetTester tester, String title) =>
    tester.widget<SwitchListTile>(
      find.widgetWithText(SwitchListTile, keepAll(title)),
    );

CheckboxListTile _check(WidgetTester tester, String title) => tester
    .widget<CheckboxListTile>(find.widgetWithText(CheckboxListTile, title));

void main() {
  test('기기 캘린더는 Android·iOS 에서만 — 데스크톱·웹은 미지원 게이트웨이', () {
    for (final os in ['android', 'ios']) {
      expect(PlatformCaps.forOs(os).deviceCalendar, isTrue, reason: os);
    }
    for (final os in ['macos', 'windows', 'linux', 'web']) {
      expect(PlatformCaps.forOs(os).deviceCalendar, isFalse, reason: os);
    }
    // 테스트는 Linux 에서 돈다 — 기본 게이트웨이가 미지원이라 설정에서 숨는다.
    expect(DeviceCalendarGateway.forPlatform().supported, isFalse);
  });

  testWidgets('기기 캘린더가 없는 플랫폼에서는 묶음을 그리지 않는다', (tester) async {
    await _pump(tester, _gateway(supported: false));
    expect(find.text('기기 캘린더'), findsNothing);
    expect(find.byType(SwitchListTile), findsNothing);
    expect(find.byType(Divider), findsNothing);
  });

  testWidgets('처음엔 둘 다 꺼져 있고 권한을 묻지 않는다', (tester) async {
    final g = _gateway(granted: false);
    await _pump(tester, g);
    expect(find.text('기기 캘린더'), findsOneWidget);
    expect(_switch(tester, '기기 캘린더 일정 보기').value, isFalse);
    expect(_switch(tester, 'D-AI-LY 일정을 기기 캘린더에도 쓰기').value, isFalse);
    expect(find.byType(CheckboxListTile), findsNothing);
    expect(g.permissionRequests, 0);
  });

  testWidgets('보기를 켜면 권한을 묻고, 모든 캘린더를 골라 저장하고, 체크를 끄면 저장', (tester) async {
    final g = _gateway(granted: false);
    await _pump(tester, g);
    await tester.tap(find.text(keepAll('기기 캘린더 일정 보기')));
    await tester.pumpAndSettle();

    expect(g.permissionRequests, 1);
    expect(_switch(tester, '기기 캘린더 일정 보기').value, isTrue);
    for (final name in ['회사', '가족', '대한민국 공휴일']) {
      expect(_check(tester, name).value, isTrue, reason: name);
    }
    expect(find.text('me@work.example'), findsOneWidget, reason: '계정 이름');
    final prefs = await _prefs();
    expect(prefs.getBool('device_calendar_show'), isTrue);
    expect(prefs.getStringList('device_calendar_ids'), ['c1', 'c2', 'c3']);

    await tester.tap(find.text('가족'));
    await tester.pumpAndSettle();
    expect(_check(tester, '가족').value, isFalse);
    expect(prefs.getStringList('device_calendar_ids'), ['c1', 'c3']);

    // 껐다 켜도 고른 캘린더는 그대로.
    await tester.tap(find.text(keepAll('기기 캘린더 일정 보기')));
    await tester.pumpAndSettle();
    expect(find.byType(CheckboxListTile), findsNothing);
    await tester.tap(find.text(keepAll('기기 캘린더 일정 보기')));
    await tester.pumpAndSettle();
    expect(_check(tester, '가족').value, isFalse);
    expect(prefs.getStringList('device_calendar_ids'), ['c1', 'c3']);
  });

  testWidgets('쓰기를 켜면 쓸 수 있는 캘린더만 고르게 하고, 기기 기본 캘린더가 먼저', (tester) async {
    await _pump(tester, _gateway());
    await tester.tap(find.text(keepAll('D-AI-LY 일정을 기기 캘린더에도 쓰기')));
    await tester.pumpAndSettle();

    final prefs = await _prefs();
    expect(prefs.getBool('device_calendar_mirror'), isTrue);
    expect(prefs.getString('device_calendar_mirror_id'), 'c2');
    final dropdown = tester.widget<DropdownButton<String>>(
      find.byType(DropdownButton<String>),
    );
    expect(dropdown.value, 'c2');
    expect(dropdown.items!.map((i) => i.value), [
      'c1',
      'c2',
    ], reason: '읽기 전용(공휴일) 캘린더는 뺀다');
    expect(
      find.text(keepAll('구글·iCloud 같은 계정 캘린더를 고르면 그 계정으로도 동기화돼요')),
      findsOneWidget,
      reason: '계정 캘린더로 쓰면 그 계정으로도 나간다는 안내',
    );

    await tester.tap(find.byType(DropdownButton<String>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('회사').last);
    await tester.pumpAndSettle();
    expect(prefs.getString('device_calendar_mirror_id'), 'c1');

    await tester.tap(find.text(keepAll('D-AI-LY 일정을 기기 캘린더에도 쓰기')));
    await tester.pumpAndSettle();
    expect(prefs.getBool('device_calendar_mirror'), isFalse);
    expect(find.byType(DropdownButton<String>), findsNothing);
    expect(
      prefs.getString('device_calendar_mirror_id'),
      'c1',
      reason: '다시 켤 때 그대로',
    );
  });

  testWidgets('권한을 거부하면 스위치는 꺼진 채 까닭과 다시 시도, 허용하면 켜진다', (tester) async {
    final g = _gateway(granted: false, grantOnRequest: false);
    await _pump(tester, g);
    await tester.tap(find.text(keepAll('기기 캘린더 일정 보기')));
    await tester.pumpAndSettle();

    expect(_switch(tester, '기기 캘린더 일정 보기').value, isFalse);
    expect(find.text(_denied), findsOneWidget);
    expect(find.text('다시 시도'), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);
    final prefs = await _prefs();
    expect(prefs.getBool('device_calendar_show'), isNull, reason: '저장하지 않는다');

    // 여전히 거부 — 안내가 남는다.
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(g.permissionRequests, 2);
    expect(find.text(_denied), findsOneWidget);

    g.grantOnRequest = true;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text(_denied), findsNothing);
    expect(_switch(tester, '기기 캘린더 일정 보기').value, isTrue);
    expect(find.byType(CheckboxListTile), findsNWidgets(3));
  });

  testWidgets('쓰기를 거부해도 같은 안내, 다시 시도하면 쓰기가 켜진다', (tester) async {
    final g = _gateway(granted: false, grantOnRequest: false);
    await _pump(tester, g);
    await tester.tap(find.text(keepAll('D-AI-LY 일정을 기기 캘린더에도 쓰기')));
    await tester.pumpAndSettle();
    expect(find.text(_denied), findsOneWidget);
    expect(_switch(tester, 'D-AI-LY 일정을 기기 캘린더에도 쓰기').value, isFalse);

    g.grantOnRequest = true;
    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(_switch(tester, 'D-AI-LY 일정을 기기 캘린더에도 쓰기').value, isTrue);
    expect(
      _switch(tester, '기기 캘린더 일정 보기').value,
      isFalse,
      reason: '다시 시도는 누른 스위치만 켠다',
    );
  });

  testWidgets('켜 둔 뒤 기기 설정에서 권한을 거두면 안내가 보이고, 다시 시도로 목록을 되찾는다', (tester) async {
    final g = _gateway(granted: false);
    await _pump(
      tester,
      g,
      prefs: {
        'device_calendar_show': true,
        'device_calendar_ids': ['c1'],
      },
    );
    expect(find.text(_denied), findsOneWidget);
    expect(find.byType(CheckboxListTile), findsNothing);

    await tester.tap(find.text('다시 시도'));
    await tester.pumpAndSettle();
    expect(find.text(_denied), findsNothing);
    expect(_check(tester, '회사').value, isTrue);
    expect(_check(tester, '가족').value, isFalse);
  });

  testWidgets('쓸 수 있는 캘린더가 없으면 쓰기를 켜지 않고 알린다', (tester) async {
    await _pump(tester, _gateway(calendars: const [_holidays]));
    await tester.tap(find.text(keepAll('D-AI-LY 일정을 기기 캘린더에도 쓰기')));
    await tester.pumpAndSettle();
    expect(_switch(tester, 'D-AI-LY 일정을 기기 캘린더에도 쓰기').value, isFalse);
    expect(find.text(keepAll('쓸 수 있는 기기 캘린더가 없어요')), findsOneWidget);
    expect((await _prefs()).getBool('device_calendar_mirror'), isNull);
  });

  testWidgets('320dp·큰 글씨에서도 두 팔레트·밝기 모두 넘치지 않는다', (tester) async {
    for (final palette in ThemePalette.values) {
      for (final theme in [
        AppTheme.light(palette: palette),
        AppTheme.dark(palette: palette),
      ]) {
        await _pump(
          tester,
          _gateway(),
          prefs: {
            'device_calendar_show': true,
            'device_calendar_ids': ['c1', 'c2'],
            'device_calendar_mirror': true,
            'device_calendar_mirror_id': 'c1',
          },
          theme: theme,
          textScale: 2.0,
          size: const Size(320, 1800),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(CheckboxListTile), findsNWidgets(3));
        expect(find.byType(DropdownButton<String>), findsOneWidget);
        // 거부 안내도 같은 폭에서.
        await _pump(
          tester,
          _gateway(granted: false, grantOnRequest: false),
          prefs: {'device_calendar_show': true},
          theme: theme,
          textScale: 2.0,
          size: const Size(320, 1800),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('다시 시도'), findsOneWidget);
      }
    }
  });
}
