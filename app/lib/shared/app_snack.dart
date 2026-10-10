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
  // 스크린리더 사용자에게는 버튼 스낵바가 닫히지 않으므로, 뒤에 오는 스낵바를 줄 세우면
  // 닫기 전까지 아무 안내도 들리지 않는다. 그래서 그때는 늘 앞의 것을 걷는다.
  if (replace || screenReader) messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      // 오류 색 배경에서는 글자도 onError 여야 대비가 맞는다(기본은 onInverseSurface).
      // 문장형 안내라 어절 단위로 줄을 바꾼다(두 줄로 넘칠 때 단어 가운데가 잘리지 않게).
      content: Text(
        keepAll(message),
        style: error ? TextStyle(color: scheme.onError) : null,
      ),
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
