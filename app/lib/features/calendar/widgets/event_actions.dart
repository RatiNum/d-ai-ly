import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/home_refresh.dart';

/// 일정 삭제 — 확인 다이얼로그를 거치고, 지운 뒤 스낵바의 '되돌리기'로 복구한다.
///
/// 이전에는 메뉴의 '삭제'가 즉시 지웠다. 시연에서 잘못 누르면 되돌릴 길이 없었고,
/// 지웠다는 표시도 없었다. 되돌리기는 같은 내용으로 다시 넣는다(id 는 새로 난다).
/// [ref] 는 호출한 화면의 것이어야 한다 — 시트처럼 곧 사라질 위젯의 ref 를 넘기면
/// 되돌리기 시점에 이미 폐기돼 있다.
Future<bool> deleteEventWithUndo(
  BuildContext context,
  WidgetRef ref,
  Map<String, dynamic> event,
) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final title = event['title'] as String? ?? '';
  final ok = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      icon: const Icon(Icons.delete_outline),
      title: Text(l.calDeleteConfirmTitle),
      content: Text(l.calDeleteConfirmBody(title)),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(false),
          child: Text(l.commonCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(dialogContext).colorScheme.error,
            foregroundColor: Theme.of(dialogContext).colorScheme.onError,
          ),
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: Text(l.commonDelete),
        ),
      ],
    ),
  );
  if (ok != true) return false;

  final repo = ref.read(calendarRepositoryProvider);
  await repo.deleteEvent(event['id'] as int);
  invalidateCalendarRelated(ref);

  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(l.calDeleted),
        duration: const Duration(seconds: 6),
        action: SnackBarAction(
          label: l.commonUndo,
          onPressed: () async {
            await repo.restoreEvent(event);
            invalidateCalendarRelated(ref);
          },
        ),
      ),
    );
  return true;
}
