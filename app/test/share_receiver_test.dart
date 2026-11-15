// 공유 받기(Android) — 다른 앱에서 '공유 → D-AI-LY' 로 보낸 글은 입력창 위에서
// "공유한 문장: '…'" [넣기] [×] 로 묻고(문장은 저장하지 않는다), 사진은 '영수증으로 읽기 /
// 일정 사진으로 읽기 / 취소' 를 물어 고른 OCR 길로 넘긴 뒤 복사본을 지운다.
import 'dart:io';

import 'package:daily_app/app.dart';
import 'package:daily_app/core/launch/app_actions.dart';
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/input/data/input_normalizer.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/share/share_receiver.dart';
import 'package:daily_app/features/share/shared_image.dart';
import 'package:daily_app/features/suggestions/clipboard_offer.dart';
import 'package:daily_app/features/suggestions/data/clipboard_suggest.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Gateway implements ShareGateway {
  SharedItem? next;
  int takes = 0;

  @override
  Future<SharedItem?> takeShared() async {
    takes++;
    final item = next;
    next = null; // 꺼내 가면 비운다(MainActivity 와 같다)
    return item;
  }
}

class _Reader implements SharedImageReader {
  final calls = <(String, String, bool)>[];

  @override
  Future<void> receipt(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async => calls.add(('receipt', path, File(path).existsSync()));

  @override
  Future<void> schedule(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async => calls.add(('schedule', path, File(path).existsSync()));

  @override
  Future<void> chat(
    BuildContext context,
    WidgetRef ref,
    String path,
  ) async => calls.add(('chat', path, File(path).existsSync()));
}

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
  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => 1;

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      const [];
}

class _Money extends ExpensesRepository {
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

class _Goals extends GoalsRepository {
  @override
  Future<List<Map<String, dynamic>>> getActiveGoals() async => const [];
}

void main() {
  late _Gateway gateway;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppActionBus.instance.debugReset();
    ShareReceiver.debugReset();
    gateway = _Gateway();
    ShareReceiver.debugGateway = gateway;
    ShareReceiver.debugSupportedOverride = true;
  });

  tearDown(() {
    ShareReceiver.debugReset();
    AppActionBus.instance.debugReset();
  });

  group('받은 것 나누기', () {
    late ProviderContainer container;
    ClipboardOfferController offers() =>
        container.read(clipboardOfferProvider.notifier);

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      container = ProviderContainer();
    });
    tearDown(() => container.dispose());

    test('글은 공유한 문장으로 묻고, 사진은 셸에 넘긴다', () async {
      gateway.next = (text: '  내일 7시\n강남역 저녁 ', imagePath: null);
      await ShareReceiver.poll(offers());
      final offer = container.read(clipboardOfferProvider)!;
      expect((offer.text, offer.source), ('내일 7시 강남역 저녁', ClipSource.share));
      expect(AppActionBus.instance.pending, isEmpty);

      gateway.next = (text: null, imagePath: '/cache/shared/shared_1');
      await ShareReceiver.poll(offers());
      final action = AppActionBus.instance.pending.single as ReadSharedImage;
      expect(action.path, '/cache/shared/shared_1');
    });

    test('받은 것이 없거나 빈 글이면 아무것도 하지 않는다', () async {
      await ShareReceiver.poll(offers());
      gateway.next = (text: '   ', imagePath: null);
      await ShareReceiver.poll(offers());
      expect(container.read(clipboardOfferProvider), isNull);
      expect(AppActionBus.instance.pending, isEmpty);
      expect(gateway.takes, 2);
    });

    test('기록처럼 보이지 않아도 묻고(골라 보낸 것), 너무 길면 기록 한 줄 길이로 자른다', () async {
      gateway.next = (text: '안녕하세요 반가워요', imagePath: null);
      await ShareReceiver.poll(offers());
      expect(container.read(clipboardOfferProvider)?.text, '안녕하세요 반가워요');

      gateway.next = (text: '가' * 500, imagePath: null);
      await ShareReceiver.poll(offers());
      expect(
        container.read(clipboardOfferProvider)?.text.length,
        ClipboardRules.maxLength,
      );
    });

    test('공유받은 문장을 묻는 동안에는 클립보드로 덮지 않는다', () async {
      ClipboardOfferController.minGap = Duration.zero;
      addTearDown(
        () => ClipboardOfferController.minGap = const Duration(seconds: 1),
      );
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        switch (call.method) {
          case 'Clipboard.hasStrings':
            return {'value': true};
          case 'Clipboard.getData':
            return {'text': '점심 9,000원'};
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      gateway.next = (text: '내일 7시 강남역 저녁', imagePath: null);
      await ShareReceiver.poll(offers());
      await offers().check();
      expect(container.read(clipboardOfferProvider)?.source, ClipSource.share);

      // 공유를 넣거나 닫은 뒤에는 클립보드를 다시 본다.
      offers().dismiss();
      await offers().check();
      final offer = container.read(clipboardOfferProvider)!;
      expect((offer.text, offer.source), ('점심 9,000원', ClipSource.clipboard));
    });

    test('공유 받기가 없는 플랫폼(iOS·macOS)에서는 채널을 부르지 않는다', () async {
      ShareReceiver.debugSupportedOverride = false;
      gateway.next = (text: '내일 7시 강남역 저녁', imagePath: null);
      await ShareReceiver.poll(offers());
      expect(gateway.takes, 0);
      expect(container.read(clipboardOfferProvider), isNull);
    });
  });

  group('앱에서', () {
    late _Api api;
    late _Reader reader;

    setUp(() {
      api = _Api();
      reader = _Reader();
    });

    Future<ProviderContainer> pump(WidgetTester tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            apiServiceProvider.overrideWithValue(api),
            connectivityProvider.overrideWithValue(_Connected()),
            onDeviceLlmProvider.overrideWithValue(_NoModel()),
            interactionRepositoryProvider.overrideWithValue(_Log()),
            expensesRepositoryProvider.overrideWithValue(_Money()),
            goalsRepositoryProvider.overrideWithValue(_Goals()),
            sharedImageReaderProvider.overrideWithValue(reader),
          ],
          child: MaterialApp(
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            locale: const Locale('ko'),
            home: const AppShell(
              screens: [
                Center(child: Text('홈 화면')),
                Center(child: Text('목표 화면')),
                Center(child: Text('캘린더 화면')),
                Center(child: Text('가계부 화면')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return ProviderScope.containerOf(
        tester.element(find.byType(AppShell)),
        listen: false,
      );
    }

    int selectedTab(WidgetTester tester) =>
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex;

    File sharedCopy() {
      final dir = Directory.systemTemp.createTempSync('shared_test');
      addTearDown(() => dir.deleteSync(recursive: true));
      return File('${dir.path}/shared_1')..writeAsStringSync('jpeg');
    }

    testWidgets('공유한 글은 입력창 위에서 묻고 [넣기]는 평소 경로로 보낸다 — 문장은 남지 않는다', (
      tester,
    ) async {
      final container = await pump(tester);
      gateway.next = (text: '점심 9,000원 김밥천국', imagePath: null);
      await ShareReceiver.poll(container.read(clipboardOfferProvider.notifier));
      await tester.pumpAndSettle();

      const row = "공유한 문장: '점심 9,000원 김밥천국'";
      expect(find.text(row), findsOneWidget);
      expect(find.byIcon(Icons.share_rounded), findsOneWidget);

      await tester.tap(find.text('넣기'));
      await tester.pumpAndSettle();
      // 서버에는 평소 제출처럼 정규화한 문장이 간다(금액이 가운데 온 메모 → '점심 김밥천국 9,000원').
      expect(api.texts, [parseInputOf('점심 9,000원 김밥천국')]);
      expect(find.text(row), findsNothing);
      expect(find.text('되돌리기'), findsOneWidget);

      final prefs = await SharedPreferences.getInstance();
      for (final k in prefs.getKeys()) {
        expect('${prefs.get(k)}', isNot(contains('김밥천국')), reason: k);
      }
    });

    testWidgets('[×]로 닫으면 보내지 않는다', (tester) async {
      final container = await pump(tester);
      gateway.next = (text: '내일 7시 강남역 저녁', imagePath: null);
      await ShareReceiver.poll(container.read(clipboardOfferProvider.notifier));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('닫기'));
      await tester.pumpAndSettle();
      expect(find.textContaining('공유한 문장'), findsNothing);
      expect(api.texts, isEmpty);
    });

    testWidgets('공유한 사진은 영수증으로 읽기를 고르면 가계부 탭에서 영수증 길로 읽고 복사본을 지운다', (
      tester,
    ) async {
      await pump(tester);
      final file = sharedCopy();
      AppActionBus.instance.dispatch(ReadSharedImage(file.path));
      await tester.pumpAndSettle();

      expect(find.text('영수증으로 읽기'), findsOneWidget);
      expect(find.text('일정 사진으로 읽기'), findsOneWidget);
      expect(find.text('대화 스크린샷으로 읽기'), findsOneWidget);
      expect(find.text('취소'), findsOneWidget);
      await tester.tap(find.text('영수증으로 읽기'));
      await tester.pumpAndSettle();

      expect(reader.calls, [('receipt', file.path, true)]);
      expect(selectedTab(tester), 3);
      expect(file.existsSync(), isFalse);
    });

    testWidgets('일정 사진으로 읽기를 고르면 캘린더 탭에서 일정 사진 길로 읽는다', (tester) async {
      await pump(tester);
      final file = sharedCopy();
      AppActionBus.instance.dispatch(ReadSharedImage(file.path));
      await tester.pumpAndSettle();
      await tester.tap(find.text('일정 사진으로 읽기'));
      await tester.pumpAndSettle();

      expect(reader.calls, [('schedule', file.path, true)]);
      expect(selectedTab(tester), 2);
      expect(file.existsSync(), isFalse);
    });

    testWidgets('대화 스크린샷으로 읽기를 고르면 탭은 그대로 두고 대화 길로 읽는다', (tester) async {
      await pump(tester);
      final file = sharedCopy();
      AppActionBus.instance.dispatch(ReadSharedImage(file.path));
      await tester.pumpAndSettle();
      await tester.tap(find.text('대화 스크린샷으로 읽기'));
      await tester.pumpAndSettle();

      expect(reader.calls, [('chat', file.path, true)]);
      expect(selectedTab(tester), 0);
      expect(file.existsSync(), isFalse);
    });

    testWidgets('취소하면 아무 길로도 읽지 않고 탭도 그대로, 복사본은 지운다', (tester) async {
      await pump(tester);
      final file = sharedCopy();
      AppActionBus.instance.dispatch(ReadSharedImage(file.path));
      await tester.pumpAndSettle();
      await tester.tap(find.text('취소'));
      await tester.pumpAndSettle();

      expect(reader.calls, isEmpty);
      expect(selectedTab(tester), 0);
      expect(file.existsSync(), isFalse);
    });
  });

  group('Android 설정(코틀린은 여기서 빌드되지 않는다)', () {
    String read(String path) => File(path).readAsStringSync();

    test('매니페스트가 글·사진 공유를 받고, 공유가 떠 있는 앱으로 온다', () {
      final manifest = read('android/app/src/main/AndroidManifest.xml');
      final filters = RegExp(
        r'<intent-filter>(.*?)</intent-filter>',
        dotAll: true,
      ).allMatches(manifest).map((m) => m.group(1)!);
      bool accepts(String mime) => filters.any(
        (f) =>
            f.contains('android.intent.action.SEND"') &&
            f.contains('android.intent.category.DEFAULT') &&
            f.contains('android:mimeType="$mime"'),
      );
      expect(accepts('text/plain'), isTrue);
      expect(accepts('image/*'), isTrue);
      expect(manifest, contains('android:launchMode="singleTask"'));
    });

    test('MainActivity 가 daily/share 를 열고 daily/secure 는 그대로 둔다', () {
      final activity = read(
        'android/app/src/main/kotlin/com/ratinum/daily_app/MainActivity.kt',
      );
      expect(activity, contains('"daily/share"'));
      expect(activity, contains('"takeShared"'));
      expect(activity, contains('"imagePath"'));
      expect(activity, contains('"text"'));
      expect(activity, contains('"daily/secure"'));
      expect(activity, contains('"setSecure"'));
      // 받은 사진은 content:// 만 캐시에 복사한다.
      expect(activity, contains('ContentResolver.SCHEME_CONTENT'));
      expect(activity, contains('FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY'));
    });
  });
}
