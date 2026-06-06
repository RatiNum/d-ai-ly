// 기본 카운터 템플릿 테스트는 제거했다(앱은 카운터가 아님).
// 앱 전체 펌프는 SQLite/플러그인 초기화가 필요하므로 단위 테스트(coach/rewards)로 분리한다.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('스모크: 기본 위젯이 렌더된다', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: Text('D-AI-LY'))),
    );
    expect(find.text('D-AI-LY'), findsOneWidget);
  });
}
