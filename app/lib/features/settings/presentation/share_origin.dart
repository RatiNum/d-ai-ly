import 'package:flutter/material.dart';

/// iPad 공유 시트(팝오버)의 기준 사각형.
///
/// iPad 에서 `UIActivityViewController` 는 모달이 아니라 **팝오버**로 뜨기 때문에
/// 어디서 튀어나올지 알려 줘야 한다. share_plus 문서에 명시된 대로, 없으면
/// "크래시하거나 UI 가 멈춘다". iPhone·Android 에서는 무시되는 값이라 항상 넘겨도
/// 안전하다 — 그래서 플랫폼 분기 없이 호출부에서 늘 채운다.
///
/// 위젯이 레이아웃되기 전이거나 이미 사라졌으면 null 을 돌려주고, 그 경우
/// share_plus 기본 동작(화면 중앙 근처)에 맡긴다.
Rect? sharePopoverOrigin(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  if (box == null || !box.hasSize) return null;
  return box.localToGlobal(Offset.zero) & box.size;
}
