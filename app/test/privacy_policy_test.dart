// 앱의 처리방침 화면 — docs/PRIVACY.md 1~5절과 같은 내용을 보여 준다.
import 'dart:io';

import 'package:daily_app/features/settings/presentation/privacy_policy_screen.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('앱 사본은 docs/PRIVACY.md 의 1~5절과 같다', () {
    final doc = File('../docs/PRIVACY.md').readAsStringSync();
    final cut = doc.indexOf('\n## 6.');
    expect(cut, greaterThan(0), reason: '6절(내부 확인 사항) 앞에서 자른다');
    final asset = File('assets/privacy_ko.md').readAsStringSync();
    expect(
      asset.trimRight(),
      doc.substring(0, cut).trimRight(),
      reason: 'PRIVACY.md 를 고쳤으면 app/assets/privacy_ko.md 도 같이 고친다',
    );
  });

  test('제목·문단·목록·표를 블록으로 나눈다', () {
    final blocks = parsePolicyMarkdown(
      File('assets/privacy_ko.md').readAsStringSync(),
    );
    final headings = blocks.whereType<PolicyHeading>().toList();
    expect(headings.first.level, 1);
    expect(headings.where((h) => h.level == 2).length, 5);
    final rows = blocks.whereType<PolicyTableRow>().toList();
    expect(rows, isNotEmpty);
    // 표 머리줄은 행이 아니고, 각 행은 첫 칸 + '열 이름: 값' 들이다.
    expect(rows.any((r) => r.title == '기능'), isFalse);
    final parse = rows.firstWhere((r) => r.title.startsWith('자연어 입력 해석'));
    expect(parse.fields.first.$1, '서버로 가는 것');
    // 이어진 줄은 한 항목으로 잇는다.
    final wipe = blocks.whereType<PolicyBullet>().firstWhere(
      (b) => b.text.contains('기기 기록 모두 지우기'),
    );
    expect(wipe.text, contains('서버 사본은 동기화를 끄거나 계정을 지우면 지워집니다'));
  });

  testWidgets('설정 > 개인정보 처리방침 화면이 문서를 그린다', (tester) async {
    tester.view.physicalSize = const Size(360, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      const MaterialApp(
        locale: Locale('ko'),
        localizationsDelegates: [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        supportedLocales: AppLocalizations.supportedLocales,
        home: PrivacyPolicyScreen(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('1. 기기에만 저장되는 것'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('백업 암호화를 실제대로 말한다 — 자동 백업은 평문, 내보내기는 비밀번호가 있을 때만', () {
    final policy = File(
      'assets/privacy_ko.md',
    ).readAsStringSync().replaceAll('\n', ' ');
    expect(policy, isNot(contains('비밀번호로 암호화됩니다')));
    expect(policy, contains('백업 비밀번호를 정해 두었을 때만 암호화되고'));
    expect(policy, contains('비밀번호를 정해 두어도 암호화되지 않은 채'));
    expect(
      lookupAppLocalizations(const Locale('ko')).backupAutoSub,
      contains('암호화하지 않아요'),
    );
  });
}
