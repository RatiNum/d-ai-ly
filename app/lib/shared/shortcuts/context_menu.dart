import 'package:flutter/material.dart';

/// 오른쪽 클릭 메뉴 — 누른 자리(전역 좌표)에 띄운다. 시연 레이아웃에서는 그 칸의
/// 오버레이에 뜬다.
Future<T?> showContextMenuAt<T>(
  BuildContext context,
  Offset at,
  List<PopupMenuEntry<T>> items,
) {
  final overlay = Overlay.of(context).context.findRenderObject() as RenderBox?;
  if (overlay == null) return Future.value();
  final local = overlay.globalToLocal(at);
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromLTRB(
      local.dx,
      local.dy,
      overlay.size.width - local.dx,
      overlay.size.height - local.dy,
    ),
    items: items,
  );
}

/// 메뉴 한 줄(아이콘 + 이름). [destructive] 면 오류 색으로 그린다(삭제).
PopupMenuItem<T> contextMenuItem<T>(
  BuildContext context,
  T value,
  IconData icon,
  String label, {
  bool destructive = false,
}) {
  final color = destructive ? Theme.of(context).colorScheme.error : null;
  return PopupMenuItem<T>(
    value: value,
    child: Row(
      children: [
        Icon(icon, size: 20, color: color),
        const SizedBox(width: 12),
        Flexible(
          child: Text(
            label,
            style: color == null ? null : TextStyle(color: color),
          ),
        ),
      ],
    ),
  );
}
