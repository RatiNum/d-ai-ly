// 복사한 문장 감지 — 앱이 앞으로 올 때·입력창에 들어갈 때 클립보드를 한 번 보고, 기록처럼
// 보이는 처음 보는 문장이면 입력창 위에서 넣을지 묻는다.
//
// 문장은 어디에도 저장하지 않고 마지막으로 물은 문장의 지문만 남긴다. 사용자가 방금 보낸
// 문장, 링크, 짧거나 긴 글, 날짜·시각·금액이 없는 글은 묻지 않는다. 끄면 읽지도 않는다.
import 'dart:convert';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/suggestions/clipboard_offer.dart';
import 'package:daily_app/features/suggestions/data/clipboard_suggest.dart';
import 'package:daily_app/features/suggestions/data/suggestion_records.dart';
import 'package:daily_app/features/suggestions/suggestion_providers.dart';
import 'package:daily_app/features/suggestions/widgets/clipboard_suggest_tile.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Api extends ApiService {
  final texts = <String>[];

  @override
  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    texts.add(text);
    return {
      'success': true,
      'message': '처리했어요.',
      'functions_called': [
        {
          'name': 'add_expense',
          'arguments': {'amount': 9000, 'category': '식비'},
        },
      ],
    };
  }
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

class _Log extends InteractionRepository {
  final rows = <Map<String, Object?>>[];

  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async {
    rows.insert(0, {
      'input_text': inputText,
      'functions_json': jsonEncode(functions),
      'source': source,
      'occurred_at': DateTime.now().toUtc().toIso8601String(),
    });
    return rows.length;
  }

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      rows.take(limit).toList();
}

class _Expenses extends ExpensesRepository {
  @override
  Future<int> insertExpense({
    required double amount,
    String? category,
    String? merchant,
    String? date,
    String? memo,
    String source = 'manual',
    int isRecurring = 0,
    int? recurDay,
  }) async => 1;

  @override
  Future<List<Map<String, dynamic>>> getExpensesByMonth(String month) async =>
      const [];
}

class _NoRecords extends SuggestionRecords {
  @override
  Future<List<PatternRecord>> expensesCreatedSince(DateTime from) async =>
      const [];
}

void main() {
  group('기록처럼 보이는가', () {
    test('날짜·시각·금액이 있는 한글 문장', () {
      for (final t in [
        '내일 7시 강남역 저녁',
        '점심 9,000원',
        '커피 4500',
        '회의 3시',
        '다음 주 금요일 치과',
      ]) {
        expect(looksLikeRecord(normalizeClipText(t)), isTrue, reason: t);
      }
    });

    test('짧거나 긴 글, 한글이 없거나 날짜·금액이 없는 글, 링크·메일은 아니다', () {
      for (final t in [
        '내일',
        '안녕하세요 반가워요',
        'meeting at 7pm tomorrow 2026',
        '010-1234-5678',
        'https://example.com/내일/12345',
        '내일 aa@bb.com 으로 보내 주세요',
        '내일 ${'가' * 200}',
      ]) {
        expect(looksLikeRecord(normalizeClipText(t)), isFalse, reason: t);
      }
    });

    test('줄바꿈·겹친 띄어쓰기는 하나로, 지문은 같은 문장이면 같다', () {
      expect(normalizeClipText('  내일 7시\n강남역   저녁 '), '내일 7시 강남역 저녁');
      expect(clipHash('내일 7시 강남역 저녁'), clipHash('내일 7시 강남역 저녁'));
      expect(clipHash('내일 7시 강남역 저녁'), isNot(clipHash('내일 8시 강남역 저녁')));
      expect(clipHash('내일 7시 강남역 저녁'), hasLength(8));
    });
  });

  group('입력바(macOS)', () {
    setUp(() => ClipboardOfferController.minGap = Duration.zero);
    tearDown(
      () => ClipboardOfferController.minGap = const Duration(seconds: 1),
    );

    late _Api api;
    late String? clipboard;
    late int reads;

    Future<void> pump(
      WidgetTester tester, {
      Map<String, Object> prefs = const {},
      String? text = '내일 7시 강남역 저녁',
      Widget? body,
    }) async {
      SharedPreferences.setMockInitialValues(prefs);
      api = _Api();
      clipboard = text;
      reads = 0;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          switch (call.method) {
            case 'Clipboard.hasStrings':
              return {'value': clipboard != null};
            case 'Clipboard.getData':
              reads++;
              return clipboard == null ? null : {'text': clipboard};
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiServiceProvider.overrideWithValue(api),
            connectivityProvider.overrideWithValue(_Connected()),
            onDeviceLlmProvider.overrideWithValue(_NoModel()),
            interactionRepositoryProvider.overrideWithValue(_Log()),
            expensesRepositoryProvider.overrideWithValue(_Expenses()),
            suggestionRecordsProvider.overrideWithValue(_NoRecords()),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('ko'),
            home: Scaffold(
              body: body ?? const SizedBox.expand(),
              bottomNavigationBar: const BottomInputBar(),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> focusField(WidgetTester tester) async {
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
    }

    Future<void> blur(WidgetTester tester) async {
      FocusManager.instance.primaryFocus?.unfocus();
      await tester.pumpAndSettle();
    }

    const chip = "복사한 문장: '내일 7시 강남역 저녁'";
    final macOS = TargetPlatformVariant.only(TargetPlatform.macOS);

    testWidgets('입력창에 들어가면 묻고, [넣기]는 평소 경로로 보낸 뒤 다시 묻지 않는다', (tester) async {
      await pump(tester);
      expect(find.text(chip), findsNothing, reason: '들어가기 전에는 읽지 않는다');
      expect(reads, 0);

      await focusField(tester);
      expect(find.text(chip), findsOneWidget);
      await tester.tap(find.text('넣기'));
      await tester.pumpAndSettle();
      expect(api.texts, ['내일 7시 강남역 저녁']);
      expect(find.text(chip), findsNothing);

      await blur(tester);
      await focusField(tester);
      expect(find.text(chip), findsNothing, reason: '같은 문장은 한 번만');
    }, variant: macOS);

    testWidgets('[×]로 닫은 문장은 다시 묻지 않고, 문장은 기기에 남지 않는다', (tester) async {
      await pump(tester);
      await focusField(tester);
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.text(chip), findsNothing);

      await blur(tester);
      await focusField(tester);
      expect(find.text(chip), findsNothing);
      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains('강남역')), reason: k);
      }
      expect(
        prefs.getString(ClipboardSuggestPrefs.offeredKey),
        clipHash('내일 7시 강남역 저녁'),
      );
    }, variant: macOS);

    testWidgets('오른쪽 클릭 → 고쳐서 입력은 입력창에 넣기만 한다', (tester) async {
      await pump(tester);
      await focusField(tester);
      await tester.tap(find.text(chip), buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      await tester.tap(find.text('고쳐서 입력'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        '내일 7시 강남역 저녁',
      );
      expect(api.texts, isEmpty);
    }, variant: macOS);

    testWidgets('기록처럼 보이지 않으면 묻지 않는다', (tester) async {
      await pump(tester, text: '안녕하세요 반가워요');
      await focusField(tester);
      expect(find.textContaining('복사한 문장'), findsNothing);
    }, variant: macOS);

    testWidgets('앱이 다시 앞으로 오면 바뀐 클립보드를 본다', (tester) async {
      await pump(tester, text: null);
      await focusField(tester);
      await blur(tester);

      clipboard = '점심 9,000원';
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pumpAndSettle();
      expect(find.text("복사한 문장: '점심 9,000원'"), findsOneWidget);
    }, variant: macOS);

    testWidgets('방금 보낸 문장을 복사해도 도로 묻지 않는다', (tester) async {
      await pump(tester, text: null);
      await focusField(tester);
      await tester.enterText(find.byType(TextField), '내일 7시 강남역 저녁');
      await tester.testTextInput.receiveAction(TextInputAction.send);
      await tester.pumpAndSettle();
      await blur(tester);

      clipboard = '내일 7시 강남역 저녁';
      await focusField(tester);
      expect(find.text(chip), findsNothing);
    }, variant: macOS);

    testWidgets('설정에서 끄면 클립보드를 읽지 않는다', (tester) async {
      await pump(
        tester,
        body: const SingleChildScrollView(child: ClipboardSuggestTile()),
      );
      await tester.tap(find.text('복사한 문장 제안'));
      await tester.pumpAndSettle();
      expect(await const ClipboardSuggestPrefs().enabled(), isFalse);

      await focusField(tester);
      expect(find.text(chip), findsNothing);
      expect(reads, 0);
    }, variant: macOS);
  });
}
