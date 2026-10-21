// 앱 동작 통로 — 수신자가 없으면 들고 있다가 등록되는 순간 넘기고, 받지 않은 수신자는
// 건너뛴다.
import 'package:daily_app/core/launch/app_actions.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  setUp(() => AppActionBus.instance.debugReset());
  tearDown(() => AppActionBus.instance.debugReset());

  test('수신자가 없으면 들고 있다가 등록되는 순간 순서대로 넘긴다', () {
    final bus = AppActionBus.instance;
    bus.dispatch(const OpenTab(2));
    bus.submitText('커피 4500');
    expect(bus.pending, hasLength(2));

    final got = <AppAction>[];
    bus.addHandler((a) {
      got.add(a);
      return true;
    });
    expect(got.map((a) => a.runtimeType), [OpenTab, SubmitText]);
    expect((got.last as SubmitText).text, '커피 4500');
    expect(bus.pending, isEmpty);
  });

  test('받지 않은(false) 수신자는 건너뛰고 다음 수신자가 받는다', () {
    final bus = AppActionBus.instance;
    final shell = <AppAction>[];
    final inputBar = <AppAction>[];
    bus.addHandler((a) {
      if (a is SubmitText) return false;
      shell.add(a);
      return true;
    });
    bus.addHandler((a) {
      if (a is! SubmitText) return false;
      inputBar.add(a);
      return true;
    });

    bus.dispatch(OpenTab.calendar);
    bus.submitText('점심 9000');
    expect(shell.single, isA<OpenTab>());
    expect(inputBar.single, isA<SubmitText>());
    expect(bus.pending, isEmpty);
  });

  test('아무도 받지 않은 동작은 남고, 받을 수신자가 오면 그때 넘긴다', () {
    final bus = AppActionBus.instance;
    bus.addHandler((a) => a is OpenTab);
    bus.submitText('헬스 완료');
    expect(bus.pending, hasLength(1));

    String? sent;
    bool inputBar(AppAction a) {
      if (a is! SubmitText) return false;
      sent = a.text;
      return true;
    }

    bus.addHandler(inputBar);
    expect(sent, '헬스 완료');
    expect(bus.pending, isEmpty);

    // 뺀 수신자에게는 더 가지 않는다.
    bus.removeHandler(inputBar);
    bus.submitText('물 2리터');
    expect(sent, '헬스 완료');
    expect(bus.pending, hasLength(1));
  });
}
