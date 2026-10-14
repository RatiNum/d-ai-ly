// 앱 잠금 게이트 — 루트 내비게이터 위에 올라가, 잠기면 그 위에 쌓인 화면까지 덮고
// 포인터·키보드 입력이 아래로 새지 않는다. 덮개 아래 화면 상태는 그대로 남는다.
import 'dart:async';

import 'package:daily_app/app.dart';
import 'package:daily_app/core/services/app_lock_service.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeLock extends AppLockService {
  bool enabled = true;
  int authCalls = 0;
  Completer<bool>? pending;

  @override
  bool get isSupported => true;

  @override
  Future<bool> isEnabled() async => enabled;

  @override
  Future<void> setSecureFlag(bool value) async {}

  @override
  Future<bool> authenticate(String reason) {
    authCalls++;
    pending = Completer<bool>();
    return pending!.future;
  }
}

final _lockedMsg = keepAll('앱이 잠겨 있어요');

class _Harness {
  final lock = _FakeLock();
  DateTime clock = DateTime(2026, 10, 14, 9);
  int routeTaps = 0;
  int routeKeys = 0;
  late final FocusNode fieldFocus = FocusNode(
    onKeyEvent: (_, _) {
      routeKeys++;
      return KeyEventResult.ignored;
    },
  );

  Widget app() => MaterialApp(
    locale: const Locale('ko'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, child) =>
        AppLockGate(service: lock, now: () => clock, child: child!),
    home: Builder(
      builder: (context) => Scaffold(
        body: Center(
          child: TextButton(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  body: Column(
                    children: [
                      TextButton(
                        onPressed: () => routeTaps++,
                        child: const Text('백업 내보내기'),
                      ),
                      TextField(focusNode: fieldFocus),
                    ],
                  ),
                ),
              ),
            ),
            child: const Text('설정 열기'),
          ),
        ),
      ),
    ),
  );

  /// 시작 잠금을 인증으로 풀고 설정 화면을 연다.
  Future<void> openRouteUnlocked(WidgetTester tester) async {
    await tester.pumpWidget(app());
    await tester.pump(); // 설정 읽기
    await tester.pump(); // 자동 인증 시도
    expect(find.text(_lockedMsg), findsOneWidget);
    lock.pending!.complete(true);
    await tester.pumpAndSettle();
    expect(find.text(_lockedMsg), findsNothing);
    await tester.tap(find.text('설정 열기'));
    await tester.pumpAndSettle();
  }

  /// 앱이 화면에서 [away] 만큼 사라졌다가 돌아온다. 기본은 macOS 처럼 hidden 에서
  /// 멈추고, [paused] 면 모바일처럼 paused 까지 내려간다.
  Future<void> background(
    WidgetTester tester,
    Duration away, {
    bool paused = false,
  }) async {
    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    if (paused) {
      binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
    }
    clock = clock.add(away);
    if (paused) {
      binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    }
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
  }
}

void main() {
  testWidgets('60초 넘게 숨겨졌다 돌아오면 쌓인 화면까지 덮고 눌리지 않는다', (tester) async {
    final h = _Harness();
    await h.openRouteUnlocked(tester);
    await tester.tap(find.text('백업 내보내기'));
    expect(h.routeTaps, 1);

    await h.background(tester, const Duration(seconds: 61));

    expect(find.text(_lockedMsg), findsOneWidget);
    expect(find.text('백업 내보내기').hitTestable(), findsNothing);
    await tester.tap(find.text('백업 내보내기'), warnIfMissed: false);
    expect(h.routeTaps, 1);
    expect(h.lock.authCalls, 2);

    // 인증을 취소해도 덮개는 그대로다.
    h.lock.pending!.complete(false);
    await tester.pumpAndSettle();
    expect(find.text(_lockedMsg), findsOneWidget);
    expect(find.text('백업 내보내기').hitTestable(), findsNothing);
  });

  testWidgets('잠금을 풀면 덮개 아래 있던 화면이 상태 그대로 돌아온다', (tester) async {
    final h = _Harness();
    await h.openRouteUnlocked(tester);
    await tester.enterText(find.byType(TextField), '작성 중');

    await h.background(tester, const Duration(minutes: 5));
    await tester.tap(find.text('잠금 해제'));
    await tester.pump();
    h.lock.pending!.complete(true);
    await tester.pumpAndSettle();

    expect(find.text(_lockedMsg), findsNothing);
    expect(find.text('백업 내보내기').hitTestable(), findsOneWidget);
    expect(find.text('작성 중'), findsOneWidget);
  });

  testWidgets('짧은 이탈이나 inactive(인증 프롬프트)만으로는 잠그지 않는다', (tester) async {
    final h = _Harness();
    await h.openRouteUnlocked(tester);

    await h.background(tester, const Duration(seconds: 30));
    expect(find.text(_lockedMsg), findsNothing);

    final binding = tester.binding;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    h.clock = h.clock.add(const Duration(minutes: 3));
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.text(_lockedMsg), findsNothing);
  });

  testWidgets('모바일의 paused 이탈도 재잠금한다', (tester) async {
    final h = _Harness();
    await h.openRouteUnlocked(tester);
    await h.background(tester, const Duration(seconds: 90), paused: true);
    expect(find.text(_lockedMsg), findsOneWidget);
  });

  testWidgets('잠긴 동안 하드웨어 키보드 입력이 덮개 아래 입력창에 닿지 않는다', (tester) async {
    final h = _Harness();
    await h.openRouteUnlocked(tester);
    await tester.tap(find.byType(TextField));
    await tester.pump();
    expect(h.fieldFocus.hasPrimaryFocus, isTrue);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyA);
    expect(h.routeKeys, greaterThan(0));
    final before = h.routeKeys;

    await h.background(tester, const Duration(seconds: 61));

    expect(h.fieldFocus.hasFocus, isFalse);
    expect(tester.testTextInput.hasAnyClients, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    expect(h.routeKeys, before);
    // 덮개 아래로는 Tab 으로도, 코드의 포커스 요청으로도 들어가지 못한다.
    for (var i = 0; i < 6; i++) {
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      expect(h.fieldFocus.hasFocus, isFalse);
    }
    h.fieldFocus.requestFocus();
    await tester.pump();
    expect(h.fieldFocus.hasFocus, isFalse);
    await tester.sendKeyEvent(LogicalKeyboardKey.keyC);
    expect(h.routeKeys, before);
  }, variant: TargetPlatformVariant.only(TargetPlatform.macOS));

  testWidgets('잠금이 꺼져 있으면 덮지 않는다', (tester) async {
    final h = _Harness()..lock.enabled = false;
    await tester.pumpWidget(h.app());
    await tester.pump();
    await tester.pump();
    expect(find.text(_lockedMsg), findsNothing);
    expect(find.text('설정 열기').hitTestable(), findsOneWidget);
    expect(h.lock.authCalls, 0);
  });
}
