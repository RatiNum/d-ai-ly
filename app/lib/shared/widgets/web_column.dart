import 'package:flutter/material.dart';

import '../../core/theme/app_lines.dart';

/// 넓은 브라우저에서 앱을 휴대폰 폭 기둥 하나로 가운데 세운다(2026-11-26).
///
/// 앱은 휴대폰 화면 하나를 기준으로 짰고 넓은 화면용 배치가 따로 없다. 그래서 PC 브라우저
/// (1280 폭)에서 열면 달력 한 칸이 170 넘게 커져 한 달의 절반만 보이고, 입력바·탭 막대가
/// 화면 끝까지 늘어났다. 창이 [maxWidth] 보다 충분히 넓으면 그 폭의 기둥 안에 앱을 두고,
/// 기둥 안의 화면이 폭을 기둥 폭으로 읽게 MediaQuery 크기도 맞춘다. 시트·대화상자·
/// 스낵바도 내비게이터를 따라 기둥 안에 뜬다.
///
/// 휴대폰과 좁은 창에서는 아무것도 바꾸지 않는다. 웹에서만 켠다(MacBook 앱은 전시용
/// 창 배치가 따로 있다).
class WebColumn extends StatelessWidget {
  const WebColumn({super.key, required this.enabled, required this.child});

  /// 웹 빌드에서만 true.
  final bool enabled;
  final Widget child;

  /// 기둥 폭 — 큰 휴대폰(430)보다 조금 넓게.
  static const double maxWidth = 520;

  /// 창이 이만큼 넓을 때부터 기둥으로 세운다(양옆에 40씩은 남아야 기둥처럼 보인다).
  static const double minWindow = maxWidth + 80;

  @override
  Widget build(BuildContext context) {
    if (!enabled) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < minWindow) return child;
        final mq = MediaQuery.of(context);
        final scheme = Theme.of(context).colorScheme;
        return ColoredBox(
          color: scheme.surfaceContainerHigh,
          child: Center(
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                border: Border.symmetric(
                  vertical: BorderSide(color: AppLines.strong(scheme)),
                ),
              ),
              child: SizedBox(
                width: maxWidth,
                child: ClipRect(
                  child: MediaQuery(
                    data: mq.copyWith(size: Size(maxWidth, mq.size.height)),
                    child: child,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
