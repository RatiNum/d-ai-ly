// 사용성 측정 — 탭 세기·시간 재기·저장 감지(입력 방식)·정정·저장과 다시 읽기.
import 'package:daily_app/features/input/data/input_undo.dart';
import 'package:daily_app/features/usability/data/usability_models.dart';
import 'package:daily_app/features/usability/data/usability_probe.dart';
import 'package:daily_app/features/usability/data/usability_store.dart';
import 'package:daily_app/features/usability/usability_controller.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late DateTime now;
  late UsabilityController ctrl;

  Future<UsabilityController> make({bool enabled = true}) async {
    final c = UsabilityController(clock: () => now);
    await c.ready;
    if (enabled) await c.setEnabled(true);
    return c;
  }

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    now = DateTime(2026, 11, 26, 14, 0, 0);
    ctrl = await make();
    await ctrl.addParticipant(); // P1
  });

  tearDown(() {
    if (ctrl.mounted) ctrl.dispose();
  });

  test('재는 동안만 탭을 센다', () {
    ctrl.noteTap();
    expect(ctrl.state.running, isNull);

    ctrl.start();
    ctrl
      ..noteTap()
      ..noteTap()
      ..noteTap();
    expect(ctrl.state.running!.taps, 3);
  });

  test('시작부터 저장까지 걸린 시간을 주입한 시계로 잰다', () async {
    ctrl.start();
    now = now.add(const Duration(seconds: 12, milliseconds: 400));
    UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
    await pumpEventQueue();

    final a = ctrl.state.last!;
    expect(a.startedAt, DateTime(2026, 11, 26, 14));
    expect(a.seconds, closeTo(12.4, 1e-9));
    expect(a.end, AttemptEnd.saved);
    expect(a.success, isTrue);
    expect(ctrl.state.isRunning, isFalse);
  });

  group('저장 길 → 입력 방식', () {
    for (final (method, kind) in [
      (UsabilityMethod.sentence, 'expense'),
      (UsabilityMethod.quick, 'expense'),
      (UsabilityMethod.tile, 'expense'),
      (UsabilityMethod.other, 'expense'),
    ]) {
      test('${method.name} 길로 저장되면 ${method.name}', () async {
        ctrl.start();
        UsabilityProbe.saved(method, [kind]);
        await pumpEventQueue();
        expect(ctrl.state.last!.method, method);
      });
    }

    test('마이크로 들은 뒤 문장 길로 저장되면 음성이다', () async {
      ctrl.start();
      UsabilityProbe.voiceUsed();
      UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
      await pumpEventQueue();
      expect(ctrl.state.last!.method, UsabilityMethod.voice);
    });

    test('앞 시도의 음성은 다음 시도로 넘어가지 않는다', () async {
      ctrl.start();
      UsabilityProbe.voiceUsed();
      UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
      await pumpEventQueue();
      ctrl.start(); // T2 일정
      UsabilityProbe.saved(UsabilityMethod.sentence, const ['calendar']);
      await pumpEventQueue();
      expect(ctrl.state.last!.method, UsabilityMethod.sentence);
    });
  });

  test('과제와 다른 종류가 저장되면 세고 계속 잰다', () async {
    ctrl.selectTask('T2'); // 일정
    ctrl.start();
    UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
    await pumpEventQueue();
    expect(ctrl.state.isRunning, isTrue);
    expect(ctrl.state.running!.wrongSaves, 1);

    // 한 문장에 지출과 일정이 같이 들어가도 일정이 있으면 성공이다.
    UsabilityProbe.saved(UsabilityMethod.sentence, const [
      'expense',
      'calendar',
    ]);
    await pumpEventQueue();
    final a = ctrl.state.last!;
    expect(a.success, isTrue);
    expect(a.wrongSaves, 1);
  });

  test('재는 중의 되돌리기·정정은 그 시도에 붙는다', () async {
    ctrl.start();
    UsabilityProbe.corrected();
    UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
    await pumpEventQueue();
    expect(ctrl.state.last!.corrected, isTrue);
  });

  test('저장 직후(다음 시작 전) 정정은 방금 시도에 붙고 저장된다', () async {
    ctrl.start();
    UsabilityProbe.saved(UsabilityMethod.quick, const ['expense']);
    await pumpEventQueue();
    expect(ctrl.state.last!.corrected, isFalse);

    UsabilityProbe.corrected();
    await pumpEventQueue();
    expect(ctrl.state.last!.corrected, isTrue);
    expect((await const UsabilityStore().attempts()).last.corrected, isTrue);

    // 다음 시도를 시작하면 앞 시도는 더 고치지 않는다.
    ctrl.start();
    await ctrl.skip();
    UsabilityProbe.corrected();
    await pumpEventQueue();
    expect(ctrl.state.last!.corrected, isFalse);
  });

  test('입력바 되돌리기(undoApplied)가 정정 신호를 낸다', () async {
    ctrl.start();
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await undoApplied(container, const []);
    UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
    await pumpEventQueue();
    expect(ctrl.state.last!.corrected, isTrue);
  });

  test('끝내기·건너뛰기는 성공이 아니고 다음 과제로 넘어간다', () async {
    expect(ctrl.state.taskId, 'T1');
    ctrl.start();
    ctrl.noteTap();
    await ctrl.stop();
    expect(ctrl.state.last!.end, AttemptEnd.stopped);
    expect(ctrl.state.last!.method, UsabilityMethod.none);
    expect(ctrl.state.last!.taps, 1);
    expect(ctrl.state.last!.success, isFalse);
    expect(ctrl.state.taskId, 'T2');

    ctrl.start();
    await ctrl.skip();
    expect(ctrl.state.last!.end, AttemptEnd.skipped);
    expect(ctrl.state.taskId, 'T3');
  });

  test('끝내기로 멈추면 잘못 저장된 마지막 길을 남긴다', () async {
    ctrl.selectTask('T3'); // 알람
    ctrl.start();
    UsabilityProbe.saved(UsabilityMethod.quick, const ['calendar']);
    await pumpEventQueue();
    await ctrl.stop();
    expect(ctrl.state.last!.method, UsabilityMethod.quick);
    expect(ctrl.state.last!.wrongSaves, 1);
  });

  test('재지 않을 때·꺼져 있을 때의 저장 신호는 무시한다', () async {
    UsabilityProbe.saved(UsabilityMethod.sentence, const ['expense']);
    await pumpEventQueue();
    expect(ctrl.state.attempts, isEmpty);

    await ctrl.setEnabled(false);
    ctrl.start();
    expect(ctrl.state.isRunning, isFalse);
  });

  test('끄면 재던 시도는 기록 없이 버린다', () async {
    ctrl.start();
    await ctrl.setEnabled(false);
    expect(ctrl.state.isRunning, isFalse);
    expect(ctrl.state.attempts, isEmpty);
  });

  test('참가자는 P 번호를 이어 매기고, 직접 입력한 id 도 고를 수 있다', () async {
    await ctrl.addParticipant();
    expect(ctrl.state.participants, ['P1', 'P2']);
    expect(ctrl.state.participant, 'P2');

    await ctrl.selectParticipant('  P7 ');
    expect(ctrl.state.participant, 'P7');
    await ctrl.addParticipant();
    expect(ctrl.state.participant, 'P8');

    await ctrl.selectParticipant('   ');
    expect(ctrl.state.participant, 'P8');

    // 재는 중에는 참가자·과제를 바꾸지 않는다.
    ctrl.start();
    await ctrl.selectParticipant('P1');
    ctrl.selectTask('T5');
    expect(ctrl.state.running!.participant, 'P8');
    expect(ctrl.state.participant, 'P8');
    expect(ctrl.state.taskId, 'T1');
  });

  test('참가자 없이는 시작하지 않는다', () async {
    await ctrl.clear();
    ctrl.start();
    expect(ctrl.state.isRunning, isFalse);
  });

  test('켜기·참가자·시도를 저장하고 새 컨트롤러가 다시 읽는다', () async {
    ctrl.start();
    ctrl.noteTap();
    now = now.add(const Duration(seconds: 5));
    UsabilityProbe.saved(UsabilityMethod.tile, const ['expense']);
    await pumpEventQueue();
    ctrl.dispose();

    final again = await make(enabled: false);
    addTearDown(again.dispose);
    expect(again.state.enabled, isTrue);
    expect(again.state.participants, ['P1']);
    expect(again.state.participant, 'P1');
    expect(again.state.attempts, hasLength(1));
    final a = again.state.attempts.single;
    expect(a.method, UsabilityMethod.tile);
    expect(a.taps, 1);
    expect(a.seconds, 5);
    expect(a.taskId, 'T1');
  });

  test('지우기는 참가자·시도를 지우고 켜기는 남긴다', () async {
    ctrl.start();
    await ctrl.skip();
    await ctrl.clear();
    expect(ctrl.state.attempts, isEmpty);
    expect(ctrl.state.participants, isEmpty);
    expect(ctrl.state.enabled, isTrue);
    expect(await const UsabilityStore().attempts(), isEmpty);
    expect(await const UsabilityStore().enabled(), isTrue);
  });

  test('깨진 저장값은 건너뛰고 나머지를 읽는다', () async {
    SharedPreferences.setMockInitialValues({
      UsabilityStore.attemptsKey:
          '[{"p":"P1","t":"T1","m":"quick","taps":4,'
          '"s":"2026-11-26T14:00:00.000","e":"2026-11-26T14:00:08.000",'
          '"end":"saved","c":false,"w":0},{"p":3},"x"]',
    });
    final list = await const UsabilityStore().attempts();
    expect(list, hasLength(1));
    expect(list.single.method, UsabilityMethod.quick);
    expect(list.single.seconds, 8);

    SharedPreferences.setMockInitialValues({
      UsabilityStore.attemptsKey: 'not json',
    });
    expect(await const UsabilityStore().attempts(), isEmpty);
  });

  test('듣는 쪽이 없으면 신호는 그냥 버려진다', () {
    ctrl.dispose();
    expect(
      () => UsabilityProbe.saved(UsabilityMethod.quick, const ['expense']),
      returnsNormally,
    );
    expect(UsabilityProbe.corrected, returnsNormally);
  });
}
