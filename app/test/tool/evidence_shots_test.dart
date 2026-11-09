// 근거 보기 화면 캡처 — 발표 슬라이드용. ui_shots_test 와 같은 방식(실제 글꼴, 골든을
// PNG 로 쓴다)이고 UI_SHOTS 가 없으면 건너뛴다.
//
//   UI_SHOTS=1 UI_SHOTS_DIR=/절대/경로 \
//     flutter test test/tool/evidence_shots_test.dart --update-goldens
//
// 장면: "이번주 금욜 저녁 회식 있음" 에 서버가 '저녁'만 듣고 19:00 을 넣어 보낸다. 입력바가
// 그 시각을 지우고 종일 일정으로 저장한 뒤, 결과 알림(근거 보기 링크)과 시트를 찍는다.
// UI_SHOTS_LOCALE=en 이면 영어 화면(문장은 그대로 한국어).
import 'dart:io';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/notification_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/calendar/data/calendar_repository.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _env = Platform.environment;
final _on = (_env['UI_SHOTS'] ?? '').isNotEmpty;
final _dir = _env['UI_SHOTS_DIR'] ?? '';
final _en = (_env['UI_SHOTS_LOCALE'] ?? 'ko') == 'en';
const _skip = 'UI_SHOTS=1 UI_SHOTS_DIR=<절대 경로> 로 돌릴 때만';

const _sentence = '이번주 금욜 저녁 회식 있음';

/// 서버가 '저녁'만 듣고 시각을 지어낸 응답(날짜도 하루 틀렸다).
final _response = {
  'success': true,
  'message': '처리했어요.',
  'functions_called': [
    {
      'name': 'add_calendar',
      'arguments': {'title': '회식', 'date': '2026-11-12', 'time': '19:00'},
    },
  ],
};

class _Api extends ApiService {
  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async => _response;
}

class _Connected extends ConnectivityService {
  @override
  Future<bool> isConnected() async => true;
}

class _NoModel implements OnDeviceLlm {
  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async => const [];
}

class _Calendar extends CalendarRepository {
  var _id = 0;

  @override
  Future<int> insertEvent({
    required String title,
    required String date,
    String? time,
    int alarmYn = 0,
    String? memo,
    String repeat = 'none',
    String? endTime,
  }) async => ++_id;
}

String get _materialIcons {
  final root =
      _env['FLUTTER_ROOT'] ??
      File(
        Platform.resolvedExecutable,
      ).parent.parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
}

Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(p).readAsBytesSync())),
    );
  }
  await loader.load();
}

const _themes = [
  ('light', false, ThemePalette.classic),
  ('dark', true, ThemePalette.classic),
  ('coral_light', false, ThemePalette.coralMocha),
  ('coral_dark', true, ThemePalette.coralMocha),
];

void main() {
  setUpAll(() async {
    if (!_on) return;
    await _loadFont('Pretendard', [
      for (final f in Directory('assets/fonts').listSync())
        if (f.path.endsWith('.otf') && f.path.contains('Pretendard-')) f.path,
    ]);
    await _loadFont('MaterialIcons', [_materialIcons]);
    Directory(_dir).createSync(recursive: true);
    goldenFileComparator = LocalFileComparator(
      Uri.file('$_dir/evidence_shots_test.dart'),
    );
  });

  for (final (tag, dark, palette) in _themes) {
    testWidgets('근거 보기 — $tag', skip: !_on, (tester) async {
      SharedPreferences.setMockInitialValues({});
      NotificationService.debugReset();
      addTearDown(NotificationService.debugReset);
      tester.view.physicalSize = const Size(390 * 2, 844 * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiServiceProvider.overrideWithValue(_Api()),
            connectivityProvider.overrideWithValue(_Connected()),
            onDeviceLlmProvider.overrideWithValue(_NoModel()),
            calendarRepositoryProvider.overrideWithValue(_Calendar()),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: dark
                ? AppTheme.dark(palette: palette)
                : AppTheme.light(palette: palette),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: Locale(_en ? 'en' : 'ko'),
            home: const Scaffold(
              body: SizedBox.expand(),
              bottomNavigationBar: BottomInputBar(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), _sentence);
      await tester.pump();
      await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
      await tester.pumpAndSettle();

      final lang = _en ? '_en' : '';
      debugDisableShadows = false;
      try {
        await expectLater(
          find.byType(ProviderScope),
          matchesGoldenFile('evidence_snack_$tag$lang.png'),
        );
        await tester.tap(find.byIcon(Icons.fact_check_outlined));
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(ProviderScope),
          matchesGoldenFile('evidence_sheet_$tag$lang.png'),
        );
        // 아래(저장한 것·검증이 바꾼 것)까지.
        await tester.drag(
          find.byType(SingleChildScrollView).last,
          const Offset(0, -600),
        );
        await tester.pumpAndSettle();
        await expectLater(
          find.byType(ProviderScope),
          matchesGoldenFile('evidence_sheet_${tag}_end$lang.png'),
        );
      } finally {
        debugDisableShadows = true;
      }
    });
  }

  test('캡처 하네스 안내', skip: _on ? true : _skip, () {});
}
