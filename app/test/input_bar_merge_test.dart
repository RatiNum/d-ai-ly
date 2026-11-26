// 입력바 하나로 모은 입구(2026-11-26) — 대화를 붙여 넣어 보내면 대화 읽기로, 사진 버튼은
// 글이 비었을 때만, 왼쪽 + 는 간편 입력.
import 'package:daily_app/core/platform/platform_caps.dart';
import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/features/chat/data/chat_transcript.dart';
import 'package:daily_app/features/chat/widgets/chat_import.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/features/quick/quick_entry.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/quick/quick_kind_bar.dart';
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
    return {'success': true, 'message': '처리했어요.', 'functions_called': []};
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

/// 대화 읽기 — 서버로 갈 대화를 받아 두고 '찾은 것 없음'으로 끝낸다.
class _ChatPorts implements ChatImportPorts {
  final parsed = <ChatTranscript>[];

  @override
  Future<List<String>> pickScreenshots() async => const [];

  @override
  Future<ChatTranscript> readScreenshot(String path) =>
      throw UnimplementedError();

  @override
  Future<Map<String, dynamic>> parse(ChatTranscript t) async {
    parsed.add(t);
    return {'success': true, 'items': []};
  }
}

/// 버튼 동그라미(IconButton 안의 Material)의 바탕색.
Color _fill(WidgetTester tester, IconData icon) =>
    tester
        .widget<Material>(
          find
              .descendant(
                of: find.ancestor(
                  of: find.byIcon(icon),
                  matching: find.byType(IconButton),
                ),
                matching: find.byType(Material),
              )
              .first,
        )
        .color ??
    const Color(0x00000000);

const _chat = '민지: 토요일 저녁 어때?\n나: 좋아 7시 강남역\n민지: 콜';

void main() {
  late _Api api;
  late _ChatPorts chat;

  setUp(() {
    PlatformCaps.debugOs = 'android';
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.getData') return {'text': _chat};
          if (call.method == 'Clipboard.hasStrings') return {'value': true};
          return null;
        });
  });

  tearDown(() {
    PlatformCaps.debugOs = null;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  });

  Future<void> pump(WidgetTester tester, {String tab = 'home'}) async {
    SharedPreferences.setMockInitialValues(const {});
    api = _Api();
    chat = _ChatPorts();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(api),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          interactionRepositoryProvider.overrideWithValue(_Log()),
          chatImportPortsProvider.overrideWithValue(chat),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: const Locale('ko'),
          home: Scaffold(
            body: const SizedBox.expand(),
            bottomNavigationBar: BottomInputBar(contextTab: tab),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('붙여 넣은 대화(줄바꿈이 지워진 채)를 보내면 문장 해석 대신 대화 읽기로 간다', (tester) async {
    await pump(tester);
    // 한 줄 입력창은 붙여 넣을 때 줄바꿈을 지운다.
    await tester.enterText(find.byType(TextField), _chat.replaceAll('\n', ''));
    await tester.pump();
    await tester.tap(find.byTooltip('보내기'));
    await tester.pumpAndSettle();
    expect(api.texts, isEmpty, reason: '문장 해석으로 가지 않는다');
    expect(chat.parsed, hasLength(1));
    // 클립보드 원문으로 읽어 말한 사람이 셋 다 살아 있다.
    expect(chat.parsed.single.messages.map((m) => m.text), [
      '토요일 저녁 어때?',
      '좋아 7시 강남역',
      '콜',
    ]);
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      isEmpty,
    );
  });

  testWidgets('평범한 문장은 클립보드와 상관없이 평소 길로 간다', (tester) async {
    await pump(tester);
    await tester.enterText(find.byType(TextField), '점심 김밥 4500');
    await tester.pump();
    await tester.tap(find.byTooltip('보내기'));
    await tester.pumpAndSettle();
    expect(api.texts, ['점심 김밥 4500']);
    expect(chat.parsed, isEmpty);
  });

  testWidgets('사진 버튼은 글이 비었을 때만 보이고, 왼쪽 + 는 간편 입력이다', (tester) async {
    await pump(tester, tab: 'calendar');
    expect(find.byTooltip('사진으로 기록'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '내일');
    await tester.pump();
    expect(find.byTooltip('사진으로 기록'), findsNothing, reason: '치는 동안 입력창을 넓게');
    await tester.enterText(find.byType(TextField), '');
    await tester.pump();
    expect(find.byTooltip('사진으로 기록'), findsOneWidget);
    final plus = find.widgetWithIcon(IconButton, Icons.add_rounded);
    expect(plus, findsOneWidget);
    expect(tester.widget<IconButton>(plus).tooltip, '간편 입력');
    expect(quickKindForTab('calendar'), QuickEntryKind.event);
  });

  testWidgets('+ 와 사진은 알약 양 끝에서 같은 간격, 위아래와도 같은 간격에 선다', (tester) async {
    await pump(tester);
    // 알약 = BackdropFilter 를 자르는 ClipRRect, 동그라미 = IconButton 안의 Material(40).
    final pill = tester.getRect(
      find.descendant(
        of: find.byType(BottomInputBar),
        matching: find.byType(ClipRRect),
      ),
    );
    Rect circle(Finder button) => tester.getRect(
      find
          .descendant(
            of: find.ancestor(of: button, matching: find.byType(IconButton)),
            matching: find.byType(Material),
          )
          .first,
    );
    final plus = circle(find.byIcon(Icons.add_rounded));
    final photo = circle(find.byIcon(Icons.photo_camera_outlined));
    final left = plus.left - pill.left;
    final right = pill.right - photo.right;
    final top = plus.top - pill.top;
    final bottom = pill.bottom - plus.bottom;
    expect(left, moreOrLessEquals(right, epsilon: 0.5));
    expect(top, moreOrLessEquals(bottom, epsilon: 0.5));
    expect(left, moreOrLessEquals(top, epsilon: 1), reason: '옆과 위아래 간격이 같다');
    expect(photo.center.dy, moreOrLessEquals(plus.center.dy, epsilon: 0.5));
  });

  testWidgets('사진이 오른쪽 끝(채운 버튼), 마이크는 입력창 바로 옆(바탕 없는 아이콘)', (tester) async {
    await pump(tester);
    final field = tester.getRect(find.byType(TextField));
    final mic = tester.getRect(find.byTooltip('음성 입력'));
    final photo = tester.getRect(find.byTooltip('사진으로 기록'));
    expect(mic.left, greaterThanOrEqualTo(field.right - 1));
    expect(photo.left, greaterThanOrEqualTo(mic.right - 1));
    // 사진은 채운 동그라미, 마이크는 바탕이 없다.
    expect(_fill(tester, Icons.photo_camera_outlined).a, greaterThan(0.9));
    expect(_fill(tester, Icons.mic_none_rounded).a, 0);
    // 글을 치면 마이크는 숨고 오른쪽 끝은 보내기가 된다.
    await tester.enterText(find.byType(TextField), '점심 9000원');
    await tester.pump();
    expect(find.byTooltip('음성 입력'), findsNothing);
    expect(find.byTooltip('사진으로 기록'), findsNothing);
    expect(find.byTooltip('보내기'), findsOneWidget);
  });

  testWidgets('글자를 읽을 수 없는 기기(리눅스)에서는 사진 버튼이 없고 마이크가 오른쪽 끝이다', (tester) async {
    PlatformCaps.debugOs = 'linux';
    await pump(tester);
    expect(find.byTooltip('사진으로 기록'), findsNothing);
    expect(find.byTooltip('음성 입력'), findsOneWidget);
    expect(_fill(tester, Icons.mic_none_rounded).a, greaterThan(0.9));
  });
}
