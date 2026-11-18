// 보고서·발표용 대화 읽기 화면 캡처 — 대화에서 찾은 기록 미리보기(국문·영문 화면)를 실제 글꼴로
// PNG 로 남긴다. 대화는 둘 다 한국어다(앱이 읽는 대화는 한국어). 눈으로 보는 용도라 UI_SHOTS 가 없으면 건너뛴다.
//
//   UI_SHOTS=1 UI_SHOTS_DIR=/절대/경로 \
//     flutter test test/tool/chat_shots_test.dart --update-goldens
import 'dart:io';

import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/features/chat/data/chat_plan.dart';
import 'package:daily_app/features/chat/data/chat_transcript.dart';
import 'package:daily_app/features/chat/widgets/chat_preview_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

final _env = Platform.environment;
final _on = (_env['UI_SHOTS'] ?? '').isNotEmpty;
final _dir = _env['UI_SHOTS_DIR'] ?? '';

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

ThemeData _theme() => AppTheme.light().copyWith(
  textTheme: AppTheme.light().textTheme.apply(
    fontFamilyFallback: const ['NotoColorEmoji'],
  ),
);

Widget _app(Widget child, Locale locale) => ProviderScope(
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _theme(),
    locale: locale,
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    home: child,
  ),
);

ChatTranscript _chat() => ChatTranscript([
  ChatMessage(
    index: 0,
    speaker: ChatSpeaker.other,
    name: '민지',
    day: '2026-11-16',
    time: '15:02',
    text: '토요일 저녁 어때?',
  ),
  ChatMessage(
    index: 1,
    speaker: ChatSpeaker.me,
    day: '2026-11-16',
    time: '15:03',
    text: '토요일은 안 돼 일요일은?',
  ),
  ChatMessage(
    index: 2,
    speaker: ChatSpeaker.other,
    name: '민지',
    day: '2026-11-16',
    time: '15:05',
    text: 'ㅇㅋ 일요일 7시 강남역',
  ),
  ChatMessage(
    index: 3,
    speaker: ChatSpeaker.me,
    day: '2026-11-16',
    time: '15:06',
    text: '콜',
  ),
  ChatMessage(
    index: 4,
    speaker: ChatSpeaker.other,
    name: '민지',
    day: '2026-11-16',
    time: '15:10',
    text: '어제 저녁 6만원 나왔어 3명이니까 보내줘',
  ),
  ChatMessage(
    index: 5,
    speaker: ChatSpeaker.me,
    day: '2026-11-16',
    time: '15:11',
    text: '보냈어!',
  ),
], origin: ChatOrigin.text);

Map<String, dynamic> _resp() => {
  'success': true,
  'functions_called': [
    {
      'name': 'chat_event',
      'arguments': {
        'title': '강남역 저녁',
        'date_phrase': '일요일',
        'time': '19:00',
        'evidence': [2, 3],
      },
    },
    {
      'name': 'chat_money',
      'arguments': {
        'kind': 'expense',
        'amount': 20000,
        'title': '저녁 더치페이',
        'category': '식비',
        'date_phrase': '',
        'evidence': [4, 5],
      },
    },
  ],
};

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
      Uri.file('$_dir/chat_shots_test.dart'),
    );
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  for (final ko in [true, false]) {
    testWidgets('대화에서 찾은 기록 미리보기 ${ko ? 'ko' : 'en'}', (tester) async {
      tester.view.physicalSize = const Size(390 * 3, 760 * 3);
      tester.view.devicePixelRatio = 3;
      addTearDown(tester.view.reset);
      final t = _chat();
      await tester.pumpWidget(
        _app(
          Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: TextButton(
                  onPressed: () => ChatPreviewSheet.show(
                    context,
                    transcript: t,
                    baseDay: '2026-11-17',
                    replan: (day) => planFromChat(_resp(), t, baseDay: day),
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
          Locale(ko ? 'ko' : 'en'),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      debugDisableShadows = false;
      try {
        await expectLater(
          find.byType(ProviderScope),
          matchesGoldenFile('chat_preview_${ko ? 'ko' : 'en'}.png'),
        );
      } finally {
        debugDisableShadows = true;
      }
    }, skip: !_on);
  }
}
