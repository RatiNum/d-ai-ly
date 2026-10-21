// 입력바의 음성 입력 — 가짜 관문으로 끝에서 끝까지.
//
// 보낼 글자가 없을 때 보내기 자리에 마이크가 있다. 누르면 듣기 시작하고, 들리는 말이
// 입력창에 회색으로 보이다가 최종 결과가 오면 평소 경로로 한 번만 보낸다. 다시 누르면
// 멈추고 들은 말은 입력창에 남길 뿐이다. 마이크를 못 쓰면 알리고 버튼은 그대로다.
import 'dart:async';

import 'package:daily_app/core/services/api_service.dart';
import 'package:daily_app/core/services/connectivity_service.dart';
import 'package:daily_app/core/services/on_device_llm.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/theme_palette.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/input/voice/voice_input.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/features/insights/data/interaction_repository.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/input_provider.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 테스트가 손으로 돌리는 가짜 관문 — 세션 하나를 열어 두고 결과·오류를 흘린다.
class FakeVoiceInput implements VoiceInput {
  final locales = <String>[];
  var stops = 0;
  var cancels = 0;
  StreamController<VoiceTranscript>? _session;

  bool get listening => _session != null;

  @override
  Future<bool> available() async => true;

  @override
  Stream<VoiceTranscript> listen({required String localeId}) {
    locales.add(localeId);
    final s = StreamController<VoiceTranscript>();
    _session = s;
    return s.stream;
  }

  @override
  Future<void> stop() async => stops++;

  @override
  Future<void> cancel() async {
    cancels++;
    await close();
  }

  void partial(String text) =>
      _session!.add(VoiceTranscript(text, isFinal: false));

  Future<void> finish(String text) async {
    _session!.add(VoiceTranscript(text, isFinal: true));
    await close();
  }

  Future<void> fail(VoiceError error) async {
    _session!.addError(VoiceInputException(error));
    await close();
  }

  Future<void> close() async {
    final s = _session;
    _session = null;
    if (s != null && !s.isClosed) await s.close();
  }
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
    final amount = int.parse(RegExp(r'\d+').firstMatch(text)!.group(0)!);
    return {
      'success': true,
      'message': '처리했어요.',
      'functions_called': [
        {
          'name': 'add_expense',
          'arguments': {'amount': amount, 'merchant': text.split(' ').first},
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
  var logged = 0;

  @override
  Future<int?> logInteraction({
    required String inputText,
    required List<Map<String, dynamic>> functions,
    String? contextTab,
    String source = 'backend',
    DateTime? at,
  }) async => ++logged;

  @override
  Future<List<Map<String, Object?>>> recent({int limit = 100}) async =>
      const [];
}

class _FakeExpenses extends ExpensesRepository {
  final saved = <Map<String, Object?>>[];
  final deleted = <int>[];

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
  }) async {
    saved.add({'amount': amount, 'merchant': merchant});
    return saved.length;
  }

  @override
  Future<void> deleteExpense(int id) async => deleted.add(id);
}

void main() {
  late _Api api;
  late _FakeExpenses expenses;
  late FakeVoiceInput voice;

  Future<void> pump(
    WidgetTester tester, {
    Locale locale = const Locale('ko'),
    ThemeData? theme,
  }) async {
    SharedPreferences.setMockInitialValues(const {});
    api = _Api();
    expenses = _FakeExpenses();
    voice = FakeVoiceInput();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          apiServiceProvider.overrideWithValue(api),
          connectivityProvider.overrideWithValue(_Connected()),
          onDeviceLlmProvider.overrideWithValue(_NoModel()),
          interactionRepositoryProvider.overrideWithValue(_Log()),
          expensesRepositoryProvider.overrideWithValue(expenses),
          voiceInputProvider.overrideWithValue(voice),
        ],
        child: MaterialApp(
          theme: theme,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          locale: locale,
          home: const Scaffold(
            body: SizedBox.expand(),
            bottomNavigationBar: BottomInputBar(),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  String fieldText(WidgetTester tester) =>
      tester.widget<TextField>(find.byType(TextField)).controller!.text;

  // 듣는 동안은 마이크가 계속 움직이므로 pumpAndSettle 대신 한 프레임씩 돌린다.
  Future<void> startListening(WidgetTester tester) async {
    await tester.tap(find.byTooltip('음성 입력'));
    await tester.pump();
  }

  testWidgets('보낼 글자가 없으면 보내기 자리에 마이크가 있고, 글자를 치면 보내기로 바뀐다', (tester) async {
    await pump(tester);
    expect(find.byTooltip('음성 입력'), findsOneWidget);
    expect(find.byIcon(Icons.arrow_upward_rounded), findsNothing);

    await tester.enterText(find.byType(TextField), '커피 4500');
    await tester.pump();
    expect(find.byIcon(Icons.arrow_upward_rounded), findsOneWidget);
    expect(find.byTooltip('음성 입력'), findsNothing);

    await tester.tap(find.byIcon(Icons.arrow_upward_rounded));
    await tester.pumpAndSettle();
    expect(api.texts, ['커피 4500']);
    expect(find.byTooltip('음성 입력'), findsOneWidget, reason: '보낸 뒤 비면 다시 마이크');
  });

  testWidgets('마이크를 누르면 듣기 시작하고, 들리는 말이 보이다가 최종 결과를 한 번만 보낸다', (tester) async {
    await pump(tester);
    await startListening(tester);
    expect(voice.locales, ['ko-KR']);
    expect(find.byTooltip('듣기 멈추기'), findsOneWidget);
    expect(find.text('듣고 있어요…'), findsOneWidget);

    voice.partial('커피 사천');
    await tester.pump();
    expect(find.text('커피 사천'), findsOneWidget);
    expect(fieldText(tester), isEmpty, reason: '부분 결과는 힌트 자리에만 보인다');

    await voice.finish('커피 4500');
    await tester.pumpAndSettle();
    expect(api.texts, ['커피 4500']);
    expect(expenses.saved.single['amount'], 4500);
    expect(fieldText(tester), isEmpty, reason: '보내고 나면 입력창은 비운다');
    expect(find.byTooltip('음성 입력'), findsOneWidget);
    expect(find.text('되돌리기'), findsOneWidget);
    expect(voice.stops, 0);
  });

  testWidgets('듣는 중에 다시 누르면 멈추고, 들은 말은 입력창에 남길 뿐 보내지 않는다', (tester) async {
    await pump(tester);
    await startListening(tester);
    voice.partial('커피');
    await tester.pump();

    await tester.tap(find.byTooltip('듣기 멈추기'));
    await tester.pump();
    expect(voice.stops, 1);

    // 멈춘 뒤 플러그인이 마지막 말을 최종 결과로 준다.
    await voice.finish('커피 4500');
    await tester.pumpAndSettle();
    expect(fieldText(tester), '커피 4500');
    expect(api.texts, isEmpty);
    expect(find.byTooltip('듣기 멈추기'), findsNothing);
    expect(
      find.byIcon(Icons.arrow_upward_rounded),
      findsOneWidget,
      reason: '글자가 생겼으니 보내기 버튼으로 이어 보낼 수 있다',
    );
  });

  testWidgets('멈춘 뒤 최종 결과가 없으면 들은 데까지만 남고 조용하다', (tester) async {
    await pump(tester);
    await startListening(tester);
    voice.partial('내일 3시');
    await tester.pump();
    await tester.tap(find.byTooltip('듣기 멈추기'));
    await tester.pump();

    await voice.close();
    await tester.pumpAndSettle();
    expect(fieldText(tester), '내일 3시');
    expect(api.texts, isEmpty);
    expect(find.text(keepAll('잘 들리지 않았어요. 다시 말해 주세요')), findsNothing);
  });

  testWidgets('마이크를 쓸 수 없으면 알리고 버튼은 그대로다', (tester) async {
    await pump(tester);
    await startListening(tester);
    await voice.fail(VoiceError.unavailable);
    await tester.pumpAndSettle();

    expect(find.text(keepAll('마이크를 쓸 수 없어요')), findsOneWidget);
    expect(find.byTooltip('음성 입력'), findsOneWidget);
    expect(find.byTooltip('듣기 멈추기'), findsNothing);
    expect(api.texts, isEmpty);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
  });

  testWidgets('아무 말도 못 알아들으면 다시 말해 달라고 한다', (tester) async {
    await pump(tester);
    await startListening(tester);
    await voice.close();
    await tester.pumpAndSettle();

    expect(find.text(keepAll('잘 들리지 않았어요. 다시 말해 주세요')), findsOneWidget);
    expect(find.byTooltip('음성 입력'), findsOneWidget);
    expect(fieldText(tester), isEmpty);
  });

  testWidgets('듣는 동안은 입력창에 치지 못한다', (tester) async {
    await pump(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isFalse);
    await startListening(tester);
    expect(tester.widget<TextField>(find.byType(TextField)).readOnly, isTrue);
    await voice.close();
    await tester.pumpAndSettle();
  });

  testWidgets('영어 화면에서는 en-US 로 듣는다', (tester) async {
    await pump(tester, locale: const Locale('en'));
    await tester.tap(find.byTooltip('Voice input'));
    await tester.pump();
    expect(voice.locales, ['en-US']);
    expect(find.text('Listening…'), findsOneWidget);
    await voice.close();
    await tester.pumpAndSettle();
  });

  testWidgets('듣는 중에 화면을 떠나면 듣기를 버린다', (tester) async {
    await pump(tester);
    await startListening(tester);
    await tester.pumpWidget(const SizedBox());
    expect(voice.cancels, 1);
  });

  for (final palette in ThemePalette.values) {
    for (final dark in [false, true]) {
      testWidgets(
        '좁은 칸·큰 글씨에서 듣는 중에도 넘치지 않는다 — ${palette.name}${dark ? ' 다크' : ''}',
        (tester) async {
          tester.view.physicalSize = const Size(320, 700);
          tester.view.devicePixelRatio = 1;
          tester.platformDispatcher.textScaleFactorTestValue = 2;
          addTearDown(tester.view.reset);
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pump(
            tester,
            theme: dark
                ? AppTheme.dark(palette: palette)
                : AppTheme.light(palette: palette),
          );
          expect(find.byTooltip('음성 입력'), findsOneWidget);
          await startListening(tester);
          voice.partial('내일 오후 세 시에 강남역에서 친구랑 저녁 약속 잡아 줘');
          await tester.pump(const Duration(milliseconds: 300));
          expect(tester.takeException(), isNull);
          await voice.close();
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
