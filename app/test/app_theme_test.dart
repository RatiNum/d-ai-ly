// 테마 규칙 — 글꼴·자간·입력칸 테두리. 하나라도 풀리면 화면 전체가 조용히 달라진다.
import 'dart:io';

import 'package:daily_app/core/theme/app_theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final (name, theme) in [
    ('light', AppTheme.light()),
    ('dark', AppTheme.dark()),
  ]) {
    group(name, () {
      test('모든 글자 역할의 자간은 0(한글이 성기게 벌어지지 않게)', () {
        final t = theme.textTheme;
        final roles = {
          'displayLarge': t.displayLarge,
          'headlineSmall': t.headlineSmall,
          'titleLarge': t.titleLarge,
          'titleMedium': t.titleMedium,
          'bodyLarge': t.bodyLarge,
          'bodyMedium': t.bodyMedium,
          'bodySmall': t.bodySmall,
          'labelLarge': t.labelLarge,
          'labelMedium': t.labelMedium,
          'labelSmall': t.labelSmall,
        };
        roles.forEach((k, v) => expect(v?.letterSpacing, 0, reason: k));
      });

      test('컴포넌트 테마에 직접 만든 글자도 앱 글꼴', () {
        expect(theme.appBarTheme.titleTextStyle?.fontFamily, AppTheme.font);
        expect(
          theme.navigationBarTheme.labelTextStyle?.resolve({})?.fontFamily,
          AppTheme.font,
        );
      });

      test('입력칸은 상태별 테두리를 테마에 두지 않는다', () {
        // 두면 입력바·검색칸이 직접 정한 border: InputBorder.none 까지 덮어 포커스 때
        // 밑줄이 생긴다. 선 색은 activeIndicatorBorder 로만 정한다.
        final d = theme.inputDecorationTheme;
        expect(d.enabledBorder, isNull);
        expect(d.focusedBorder, isNull);
        expect(d.errorBorder, isNull);
        expect(d.focusedErrorBorder, isNull);
        expect(d.border, isA<UnderlineInputBorder>());
        final side = d.activeIndicatorBorder as WidgetStateBorderSide;
        expect(side.resolve({}), BorderSide.none);
        expect(
          side.resolve({WidgetState.focused})?.color,
          theme.colorScheme.primary,
        );
        expect(
          side.resolve({WidgetState.error})?.color,
          theme.colorScheme.error,
        );
      });
    });
  }

  test('Pretendard 는 M3 의 기본 굵기 500 까지 번들한다', () {
    // 500 이 없으면 버튼·탭·목록 라벨(M3 기본 w500)이 400 으로 그려진다.
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('assets/fonts/Pretendard-Medium.otf'));
    expect(
      RegExp(r'Pretendard-Medium\.otf\s*\n\s*weight:\s*500').hasMatch(pubspec),
      isTrue,
    );
    expect(File('assets/fonts/Pretendard-Medium.otf').existsSync(), isTrue);
  });
}
