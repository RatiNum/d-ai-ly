import 'package:flutter/material.dart';

import 'keep_all.dart';

/// 스낵바의 성격. 오류만 색을 바꾸고 나머지는 테마 기본(inverseSurface)이다.
enum SnackTone { info, error }

/// 앱 공용 스낵바 — 모양·위치는 테마(snackBarTheme)가, 색·시간·닫힘 규칙은 여기서 정한다.
///
/// 스낵바를 띄우는 곳이 30곳이 넘어 곳마다 규칙이 갈라졌다. 오류 배경을 Colors.red 로
/// 칠한 곳은 흰 글자 대비가 3.68:1 로 본문 기준(4.5:1)에 못 미쳤고, 버튼이 달린
/// 스낵바는 SDK 기본값이 '안 닫힘'이라 다음 결과를 가렸다(10-06 리허설 결함 3).
///
/// - 오류: colorScheme.error 배경에 onError 글자(시드 색 기준 6.5:1 안팎).
/// - 버튼이 있으면 6초 뒤 닫는다. 단, 스크린리더 사용자(accessibleNavigation)에게는
///   버튼을 누를 시간을 보장해야 하므로 닫지 않고 닫기 아이콘을 단다.
/// - [replace] 면 떠 있는 스낵바를 걷고 바로 띄운다(결과가 줄 서서 늦게 뜨지 않게).
///
/// [detailsLabel]·[onDetails] 는 본문 아래의 작은 링크('근거 보기')다. 버튼 자리는
/// 하나뿐이라(되돌리기·오전/오후 정정) 버튼을 밀어내지 않고 본문 쪽에 둔다 — 본문
/// 어디를 눌러도 열린다. 링크가 있으면 버튼이 있을 때처럼 6초 뜬다.
/// 근거 보기 링크가 붙은 스낵바가 떠 있는 시간.
const detailsSnackShown = Duration(seconds: 12);

void showAppSnack(
  ScaffoldMessengerState messenger,
  String message, {
  SnackTone tone = SnackTone.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
  bool replace = false,
  String? detailsLabel,
  VoidCallback? onDetails,
}) {
  final scheme = Theme.of(messenger.context).colorScheme;
  final error = tone == SnackTone.error;
  final hasAction = actionLabel != null && onAction != null;
  final hasDetails = detailsLabel != null && onDetails != null;
  final screenReader =
      MediaQuery.maybeAccessibleNavigationOf(messenger.context) ?? false;
  final keep = (hasAction || hasDetails) && screenReader;
  // 스크린리더 사용자에게는 버튼 스낵바가 닫히지 않으므로, 뒤에 오는 스낵바를 줄 세우면
  // 닫기 전까지 아무 안내도 들리지 않는다. 그래서 그때는 늘 앞의 것을 걷는다.
  if (replace || screenReader) messenger.hideCurrentSnackBar();
  // 오류 색 배경에서는 글자도 onError 여야 대비가 맞는다(기본은 onInverseSurface).
  // 문장형 안내라 어절 단위로 줄을 바꾼다(두 줄로 넘칠 때 단어 가운데가 잘리지 않게).
  final body = Text(
    keepAll(message),
    style: error ? TextStyle(color: scheme.onError) : null,
  );
  messenger.showSnackBar(
    SnackBar(
      content: hasDetails
          ? _DetailsContent(
              body: body,
              label: detailsLabel,
              onTap: onDetails,
              color: error ? scheme.onError : scheme.inversePrimary,
            )
          : body,
      backgroundColor: error ? scheme.error : null,
      // 근거 보기 링크가 붙으면 결과를 읽고 누를 틈을 더 준다 — 6초면 확인하다 닫혀 그
      // 자리 아래 카드가 눌렸다(11-12 리허설 관찰 1).
      duration:
          duration ??
          (hasDetails
              ? detailsSnackShown
              : hasAction
              ? const Duration(seconds: 6)
              : const Duration(seconds: 4)),
      persist: keep,
      showCloseIcon: keep,
      closeIconColor: error ? scheme.onError : null,
      action: hasAction
          ? SnackBarAction(
              label: actionLabel,
              textColor: error ? scheme.onError : null,
              onPressed: onAction,
            )
          : null,
    ),
  );
}

/// 본문 + 그 아래 작은 링크. 본문까지 함께 눌리는 한 덩이라 손가락으로 맞히기 쉽다
/// (마우스 오버·오른쪽 클릭에 기대지 않는다). 스크린리더에는 링크 이름의 버튼으로 읽힌다.
class _DetailsContent extends StatelessWidget {
  const _DetailsContent({
    required this.body,
    required this.label,
    required this.onTap,
    required this.color,
  });

  final Widget body;
  final String label;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final style = Theme.of(context).textTheme.labelLarge?.copyWith(
      color: color,
      decoration: TextDecoration.underline,
      decorationColor: color,
    );
    return Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              body,
              const SizedBox(height: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.fact_check_outlined, size: 16, color: color),
                  const SizedBox(width: 4),
                  Flexible(child: Text(label, style: style)),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// [showAppSnack] 의 context 판 — 화면이 살아 있는 동안 바로 띄울 때.
void showAppSnackOf(
  BuildContext context,
  String message, {
  SnackTone tone = SnackTone.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
  bool replace = false,
}) => showAppSnack(
  ScaffoldMessenger.of(context),
  message,
  tone: tone,
  actionLabel: actionLabel,
  onAction: onAction,
  duration: duration,
  replace: replace,
);
