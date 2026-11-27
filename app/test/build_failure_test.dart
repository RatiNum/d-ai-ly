import 'package:daily_app/shared/widgets/build_failure.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// 그리다 실패하는 줄.
class _Boom extends StatelessWidget {
  const _Boom();

  @override
  Widget build(BuildContext context) => throw StateError('boom');
}

Widget _list() => MaterialApp(
  home: Scaffold(
    appBar: AppBar(title: const Text('설정')),
    body: ListView(
      children: const [
        ListTile(title: Text('위 줄')),
        _Boom(),
        ListTile(title: Text('아래 줄')),
      ],
    ),
  ),
);

double _maxExtent(WidgetTester tester) => tester
    .state<ScrollableState>(find.byType(Scrollable).first)
    .position
    .maxScrollExtent;

/// 이 앱의 오류 위젯으로 바꿔 [body] 를 돌리고, 끝나면 되돌린다(테스트 틀은 테스트 본문이
/// 끝날 때 기본값으로 돌아와 있는지 본다).
Future<void> _withAppBuilder(Future<void> Function() body) async {
  final original = ErrorWidget.builder;
  ErrorWidget.builder = buildFailureWidget;
  try {
    await body();
  } finally {
    ErrorWidget.builder = original;
  }
}

const _ko = [Locale('ko')];

void main() {
  testWidgets('기본 오류 위젯은 목록 한 줄을 10만 px 회색 벽으로 만든다(고치기 전 모습)', (tester) async {
    await tester.pumpWidget(_list());
    expect(tester.takeException(), isStateError);
    expect(_maxExtent(tester), greaterThan(90000));
  });

  testWidgets('바꾼 오류 위젯은 실패한 줄만 접고 목록 길이를 그대로 둔다', (tester) async {
    await _withAppBuilder(() async {
      await tester.pumpWidget(_list());
      expect(tester.takeException(), isStateError);
      expect(find.byType(BuildFailure), findsOneWidget);
      expect(tester.getSize(find.byType(BuildFailure)).height, 0);
      expect(find.text('위 줄'), findsOneWidget);
      expect(find.text('아래 줄'), findsOneWidget);
      // 목록이 화면보다 짧다 — 내려가도 회색에 갇히지 않는다.
      expect(_maxExtent(tester), 0);
    });
  });

  testWidgets('화면 하나가 통째로 실패하면 안내와 뒤로 버튼이 보이고 돌아갈 수 있다', (tester) async {
    await _withAppBuilder(() async {
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          locale: _ko.first,
          supportedLocales: _ko,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          home: const Scaffold(body: Center(child: Text('첫 화면'))),
        ),
      );
      nav.currentState!.push(
        MaterialPageRoute<void>(builder: (_) => const _Boom()),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isStateError);
      expect(find.text('이 부분을 그리지 못했어요.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('build-failure-back')));
      await tester.pumpAndSettle();
      expect(find.text('첫 화면'), findsOneWidget);
      expect(find.byType(BuildFailure), findsNothing);
    });
  });

  testWidgets('돌아갈 곳이 없으면 뒤로 버튼은 두지 않는다', (tester) async {
    await _withAppBuilder(() async {
      // 영어 기기에서는 영어로 알린다.
      await tester.pumpWidget(const MaterialApp(home: _Boom()));
      expect(tester.takeException(), isStateError);
      expect(find.text("Couldn't show this part."), findsOneWidget);
      expect(find.byKey(const Key('build-failure-back')), findsNothing);
    });
  });
}
