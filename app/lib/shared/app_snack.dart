import 'package:flutter/material.dart';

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
void showAppSnack(
  ScaffoldMessengerState messenger,
  String message, {
  SnackTone tone = SnackTone.info,
  String? actionLabel,
  VoidCallback? onAction,
  Duration? duration,
  bool replace = false,
}) {
  final scheme = Theme.of(messenger.context).colorScheme;
  final error = tone == SnackTone.error;
  final hasAction = actionLabel != null && onAction != null;
  final screenReader =
      MediaQuery.maybeAccessibleNavigationOf(messenger.context) ?? false;
  final keep = hasAction && screenReader;
  if (replace) messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(message),
      backgroundColor: error ? scheme.error : null,
      duration:
          duration ??
          (hasAction ? const Duration(seconds: 6) : const Duration(seconds: 4)),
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
