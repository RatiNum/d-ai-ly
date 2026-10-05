// 기기 기록 삭제·백업 복원 뒤 앱 트리를 새로 만든다 — 상태가 남지 않고, 안내는 한 번만 꺼낸다.
import 'package:daily_app/app_restart.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

class _Counter extends StatefulWidget {
  const _Counter();

  @override
  State<_Counter> createState() => _CounterState();
}

class _CounterState extends State<_Counter> {
  int n = 0;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Text('n=$n'),
      TextButton(
        onPressed: () => setState(() => n++),
        child: const Text('plus'),
      ),
      TextButton(
        onPressed: () => AppRestart.restart(context, notice: '지웠습니다'),
        child: const Text('restart'),
      ),
    ],
  );
}

void main() {
  testWidgets('restart 는 아래 상태를 새로 만들고 안내를 한 번만 넘긴다', (tester) async {
    await tester.pumpWidget(
      const AppRestart(
        child: MaterialApp(home: Scaffold(body: _Counter())),
      ),
    );
    await tester.tap(find.text('plus'));
    await tester.pump();
    expect(find.text('n=1'), findsOneWidget);

    await tester.tap(find.text('restart'));
    await tester.pump();
    expect(find.text('n=0'), findsOneWidget);
    expect(AppRestart.takeNotice(), '지웠습니다');
    expect(AppRestart.takeNotice(), isNull);
  });
}
