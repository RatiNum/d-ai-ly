import 'package:flutter/material.dart';

/// 릴리스에서 위젯 하나가 그리기에 실패했을 때 그 자리에 둘 것(2026-11-27).
///
/// Flutter 의 기본 [ErrorWidget] 은 릴리스에서 회색 상자이고, 크기를 정하지 않은 쪽으로
/// 100,000px 까지 커진다. 설정처럼 긴 목록의 한 줄이 실패하면 그 줄이 10만 px 높이의
/// 회색 벽이 되어, 내려가면 회색만 이어지고 위로 돌아오기도 어렵다(11-27 '설정을 많이
/// 내리면 회색 화면에 갇힌다' 제보의 원인 후보).
///
/// 여기서는
/// - 목록 안(높이 제한 없음)에서는 높이 0 — 그 줄만 빠지고 나머지는 그대로 쓴다.
/// - 화면 하나를 통째로 차지하면 짧은 안내와, 돌아갈 곳이 있으면 '뒤로' 버튼을 둔다.
///
/// 오류 내용은 [FlutterError.onError] 를 거쳐 진단 로그(설정 > 진단 로그)에 이미 남는다.
/// 디버그에서는 원래의 빨간 오류 화면을 그대로 쓴다(main 에서 릴리스·프로파일만 바꾼다).
Widget buildFailureWidget(FlutterErrorDetails details) => const BuildFailure();

/// [buildFailureWidget] 이 그리는 자리. 실패한 곳의 조상에 Material·Directionality 가
/// 없을 수도 있어 스스로 갖춘다.
class BuildFailure extends StatelessWidget {
  const BuildFailure({super.key});

  @override
  Widget build(BuildContext context) {
    final en = Localizations.maybeLocaleOf(context)?.languageCode == 'en';
    final nav = Navigator.maybeOf(context);
    final canPop = nav?.canPop() ?? false;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // 제한이 없는 축(목록의 세로)은 0 으로 접는다. 제한이 있으면 그 칸을 채운다.
    return LimitedBox(
      maxWidth: 0,
      maxHeight: 0,
      child: Directionality(
        textDirection: Directionality.maybeOf(context) ?? TextDirection.ltr,
        child: Material(
          color: scheme.surface,
          child: Center(
            // 작은 칸(아이콘 자리 등)이면 통째로 줄여 넣는다 — 넘쳐 그리지 않는다.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 32,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      en ? "Couldn't show this part." : '이 부분을 그리지 못했어요.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (canPop) ...[
                      const SizedBox(height: 12),
                      FilledButton.tonal(
                        key: const Key('build-failure-back'),
                        onPressed: () => nav?.maybePop(),
                        child: Text(en ? 'Back' : '뒤로'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
