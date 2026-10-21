import 'package:flutter/material.dart';

/// 길게 눌렀을 때 뜨는 동작 시트의 한 줄(아이콘 + 이름). [destructive] 면 오류 색(삭제).
class SheetAction<T> {
  const SheetAction(
    this.value,
    this.icon,
    this.label, {
    this.destructive = false,
  });

  final T value;
  final IconData icon;
  final String label;
  final bool destructive;
}

/// 동작 시트 — 가계부 내역·할 일·일정을 길게 누르면 같은 모양으로 뜬다. 고른 줄의 값을
/// 돌려주고, 밖을 눌러 내리면 null.
Future<T?> showActionSheet<T>(
  BuildContext context,
  List<SheetAction<T>> actions,
) {
  final scheme = Theme.of(context).colorScheme;
  return showModalBottomSheet<T>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final a in actions)
            ListTile(
              leading: Icon(a.icon),
              iconColor: a.destructive ? scheme.error : null,
              textColor: a.destructive ? scheme.error : null,
              title: Text(a.label),
              onTap: () => Navigator.pop(sheetContext, a.value),
            ),
        ],
      ),
    ),
  );
}
