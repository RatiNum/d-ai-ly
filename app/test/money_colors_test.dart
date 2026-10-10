// 돈 색(MoneyColors) 대비 회귀 테스트 — WCAG 2.x 계산을 테스트 안에 직접 구현한다.
//
// 지출 달력 칸은 지출 색을 알파로 깔아 농도를 낸다. 알파가 진해질수록 칸 위의 글자
// (날짜·-지출·+수입)가 묻힐 수 있어, 카드 색 위에 합성한 실제 칸 색으로 대비를 잰다.
// 비율은 매번 출력한다 — 색을 고칠 때 얼마나 여유가 있는지 바로 보이게.
import 'dart:io';
import 'dart:math' as math;

import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/theme/money_colors.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _calendarSrc = 'lib/features/expenses/widgets/money_view_widgets.dart';

/// sRGB 채널(0~1) → 선형값.
double _lin(double c) =>
    c <= 0.04045 ? c / 12.92 : math.pow((c + 0.055) / 1.055, 2.4).toDouble();

/// WCAG 상대 휘도(불투명 색 기준).
double _luminance(Color c) {
  assert(c.a == 1.0, '불투명 색만 휘도를 잰다: ${_hex(c)}');
  return 0.2126 * _lin(c.r) + 0.7152 * _lin(c.g) + 0.0722 * _lin(c.b);
}

/// WCAG 대비율 (L1 + 0.05) / (L2 + 0.05).
double _contrast(Color a, Color b) {
  final la = _luminance(a);
  final lb = _luminance(b);
  final hi = math.max(la, lb);
  final lo = math.min(la, lb);
  return (hi + 0.05) / (lo + 0.05);
}

String _hex(Color c) =>
    '#${(c.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0').toUpperCase()}';

/// 지출 달력의 농도 단계 — 위젯 소스에서 읽는다(상수가 private 이라 복제하면 이탈한다).
List<double> _heatStepsFromSource() {
  final src = File(_calendarSrc).readAsStringSync();
  final m = RegExp(r'_heatSteps\s*=\s*\[([^\]]+)\]').firstMatch(src);
  if (m == null) throw StateError('$_calendarSrc 에서 _heatSteps 를 찾지 못했다');
  return m
      .group(1)!
      .split(',')
      .map((s) => s.trim())
      .where((s) => s.isNotEmpty)
      .map(double.parse)
      .toList();
}

/// 대비 한 줄(이름, 글자, 배경, 기준).
class _Pair {
  _Pair(this.name, this.fg, this.bg, this.min) : ratio = _contrast(fg, bg);
  final String name;
  final Color fg;
  final Color bg;
  final double min;
  final double ratio;
  bool get ok => ratio >= min;
}

void main() {
  final heatSteps = _heatStepsFromSource();

  test('농도 단계는 4개이고 옅은→진한 순서다', () {
    expect(heatSteps, [0.14, 0.23, 0.32, 0.42]);
  });

  for (final (name, theme) in [
    ('light', AppTheme.light()),
    ('dark', AppTheme.dark()),
  ]) {
    group('$name 테마', () {
      final scheme = theme.colorScheme;
      final money = theme.extension<MoneyColors>();
      // 카드 색 — 지출 달력은 Card 안에 칸(Material)을 깐다.
      final card = theme.cardTheme.color ?? scheme.surfaceContainerLow;
      // 지출 없는 칸 — 카드보다 한 단계 짙게(다크에서 카드와 같으면 칸 모양이 사라진다).
      final empty = scheme.surfaceContainer;

      test('MoneyColors 확장이 등록돼 있고 카드 색이 예상대로다', () {
        expect(money, isNotNull);
        expect(
          card,
          theme.brightness == Brightness.light
              ? scheme.surface
              : scheme.surfaceContainerLow,
        );
        expect(card.a, 1.0, reason: '카드 색이 불투명해야 합성 결과가 실제와 같다');
      });

      test('글자 대비 4.5:1 이상 (WCAG AA 일반 글자)', () {
        final m = money!;
        final heat = [
          for (final a in heatSteps)
            Color.alphaBlend(m.expenseFg.withValues(alpha: a), card),
        ];
        final weakest = heat.first;
        final strongest = heat.last;
        final pairs = <_Pair>[
          _Pair('incomeFg / incomeBg', m.incomeFg, m.incomeBg, 4.5),
          _Pair('expenseFg / expenseBg', m.expenseFg, m.expenseBg, 4.5),
          _Pair('onSurface / heat 최강', scheme.onSurface, strongest, 4.5),
          _Pair('onSurface / heat 최약', scheme.onSurface, weakest, 4.5),
          _Pair('onSurface / 빈 칸', scheme.onSurface, empty, 4.5),
          // 칸 안의 +수입은 수입 칩 색(incomeBg) 위에 그린다 — 농도와 무관하게 위 첫 쌍과 같다.
          _Pair('범례 onSurfaceVariant / 카드', scheme.onSurfaceVariant, card, 4.5),
          // 일요일·공휴일(error)·토요일(primary) 날짜 색은 칠하지 않은 칸에서만 쓴다.
          _Pair('일요일 error / 빈 칸', scheme.error, empty, 4.5),
          _Pair('토요일 primary / 빈 칸', scheme.primary, empty, 4.5),
        ];
        // 참고용(단언 없음): 수입 글자를 농도 위에 바로 그렸다면.
        final info = <_Pair>[
          _Pair('(참고) incomeFg / heat 최강', m.incomeFg, strongest, 4.5),
          _Pair('(참고) error / heat 최강', scheme.error, strongest, 4.5),
        ];

        // ignore: avoid_print
        print(
          '[$name] card=${_hex(card)} empty=${_hex(empty)} '
          'heat=${heat.map(_hex).join(',')}',
        );
        for (final p in [...pairs, ...info]) {
          // ignore: avoid_print
          print(
            '[$name] ${p.name.padRight(30)} '
            '${_hex(p.fg)} on ${_hex(p.bg)}  '
            '${p.ratio.toStringAsFixed(2)}:1  '
            '${p.ok ? 'PASS' : 'FAIL'} (>= ${p.min})',
          );
        }

        final failures = [
          for (final p in pairs)
            if (!p.ok) '${p.name} = ${p.ratio.toStringAsFixed(2)}',
        ];
        expect(failures, isEmpty, reason: '대비 4.5:1 미달');
      });

      test('인접 농도 단계가 구별된다 (대비율 > 1.1)', () {
        final m = money!;
        final heat = [
          for (final a in heatSteps)
            Color.alphaBlend(m.expenseFg.withValues(alpha: a), card),
        ];
        // 참고: 빈 칸 → 최약 단계(지출 없음 vs 적게).
        // ignore: avoid_print
        print(
          '[$name] (참고) 빈 칸 -> step1  '
          '${_contrast(empty, heat.first).toStringAsFixed(3)}:1',
        );
        final failures = <String>[];
        for (var i = 1; i < heat.length; i++) {
          final r = _contrast(heat[i - 1], heat[i]);
          // ignore: avoid_print
          print(
            '[$name] step$i -> step${i + 1} '
            '${_hex(heat[i - 1])} -> ${_hex(heat[i])}  '
            '${r.toStringAsFixed(3)}:1  ${r > 1.1 ? 'PASS' : 'FAIL'} (> 1.1)',
          );
          if (r <= 1.1) failures.add('step$i->step${i + 1} = $r');
        }
        expect(failures, isEmpty, reason: '인접 농도 단계가 구별되지 않는다');
      });
    });
  }

  test('지출 화면 코드에는 hex 색이 없다 (색은 core/theme 에만)', () {
    final offenders = [
      for (final f
          in Directory('lib/features/expenses')
              .listSync(recursive: true)
              .whereType<File>()
              .where((f) => f.path.endsWith('.dart')))
        if (f.readAsStringSync().contains('Color(0x'))
          f.path.replaceAll(r'\', '/'),
    ];
    expect(offenders, isEmpty);
    // 전제: 패턴이 살아 있다(돈 색 정의 파일에는 hex 가 있다).
    expect(
      File('lib/core/theme/money_colors.dart').readAsStringSync(),
      contains('Color(0x'),
    );
  });
}
