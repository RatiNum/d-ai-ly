import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/calendar_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../data/calendar_views.dart';

/// 일정 삭제 — 확인 다이얼로그를 거치고, 지운 뒤 스낵바의 '되돌리기'로 복구한다.
/// 목록 행을 밀어 지울 때는 [confirm] 을 끈다 — 되돌리기가 있으니 확인까지 두 번 묻지 않는다.
///
/// 이전에는 메뉴의 '삭제'가 즉시 지웠다. 시연에서 잘못 누르면 되돌릴 길이 없었고,
/// 지웠다는 표시도 없었다. 되돌리기는 같은 내용으로 다시 넣는다(id 는 새로 난다).
/// 부른 행·시트는 지우는 사이 사라질 수 있어(밀어서 지운 행은 바로 걷힌다) 위젯 ref 대신
/// 컨테이너로 저장소를 읽고 무효화한다.
Future<bool> deleteEventWithUndo(
  BuildContext context,
  Map<String, dynamic> event, {
  bool confirm = true,
}) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  if (confirm) {
    final title = event['title'] as String? ?? '';
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (dialogContext) => AlertDialog(
        icon: const Icon(Icons.delete_outline),
        title: Text(l.calDeleteConfirmTitle),
        content: Text(keepAll(l.calDeleteConfirmBody(title))),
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
  }

  final repo = container.read(calendarRepositoryProvider);
  await repo.deleteEvent(event['id'] as int);
  invalidateCalendarRelatedIn(container);

  // 닫힘 시간(6초)·스크린리더 예외는 showAppSnack 이 맡는다.
  showAppSnack(
    messenger,
    l.calDeleted,
    actionLabel: l.commonUndo,
    onAction: () async {
      await repo.restoreEvent(event);
      // 이 시점엔 타일이 이미 목록에서 사라져 위젯 ref 를 쓸 수 없다(첫 구현의
      // 되돌리기가 저장은 하고도 화면을 못 갱신한 이유). 컨테이너로 무효화.
      invalidateCalendarRelatedIn(container);
    },
    replace: true,
  );
  return true;
}

/// 'YYYY-MM-DD' 에서 [days] 일 뒤. 날짜 산술이라 서머타임에 흔들리지 않는다.
String shiftYmd(String date, int days) {
  final d = DateTime.parse(date);
  return ymd(DateTime(d.year, d.month, d.day + days));
}

/// 시작이 [start] 에서 [to] 로 옮겨 갈 때 끝 [end] 가 길이를 지키며 가는 자리.
/// 끝이 없거나 시각이 그대로면 null(손대지 않는다). 끝이 시작보다 앞인 잘못된 행은
/// 1시간으로 본다(격자와 같은 규칙).
String? shiftedEndTime({
  required String? start,
  required String? end,
  required String? to,
}) {
  final s = hhmmMinutes(start), e = hhmmMinutes(end), t = hhmmMinutes(to);
  if (s == null || e == null || t == null || t == s) return null;
  return minutesHhmm(t + (e > s ? e - s : 60));
}

String _hhmm(TimeOfDay t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// 일정을 [date](·[start]) 로 옮긴다. 끝 시각은 길이를 지켜 따라간다. [start] 가 null
/// 이면 날짜만 바꾼다(종일 일정, 목록에서 '내일로' 밀기). 스낵바 [message] + 되돌리기.
Future<void> moveEventWithUndo(
  BuildContext context,
  Map<String, dynamic> event, {
  required String date,
  TimeOfDay? start,
  required String message,
}) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final repo = container.read(calendarRepositoryProvider);
  final id = event['id'] as int;
  final oldDate = event['date'] as String? ?? date;
  final oldTime = event['time'] as String?;
  final oldEnd = event['end_time'] as String?;
  final time = start == null ? null : _hhmm(start);
  final end = shiftedEndTime(start: oldTime, end: oldEnd, to: time);

  Future<void> apply(String d, String? t, String? e) async {
    await repo.updateEvent(id, date: d, time: t);
    if (end != null) await repo.setEndTime(id, e);
    invalidateCalendarRelatedIn(container);
  }

  await apply(date, time, end);
  showAppSnack(
    messenger,
    message,
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () => apply(oldDate, oldTime, oldEnd),
  );
}

/// 같은 제목·시각·끝·알림으로 [days] 일 뒤에 하나 더 넣는다(반복 없음). 스낵바 [message]
/// + 되돌리기(넣은 행을 지운다).
Future<void> duplicateEventWithUndo(
  BuildContext context,
  Map<String, dynamic> event, {
  required int days,
  required String message,
}) async {
  final l = AppLocalizations.of(context)!;
  final messenger = ScaffoldMessenger.of(context);
  final container = ProviderScope.containerOf(context, listen: false);
  final repo = container.read(calendarRepositoryProvider);
  final id = await repo.insertEvent(
    title: event['title'] as String? ?? '',
    date: shiftYmd(event['date'] as String? ?? todayYmd(), days),
    time: event['time'] as String?,
    alarmYn: event['alarm_yn'] == 1 ? 1 : 0,
    memo: event['memo'] as String?,
    endTime: event['end_time'] as String?,
  );
  invalidateCalendarRelatedIn(container);
  showAppSnack(
    messenger,
    message,
    replace: true,
    actionLabel: l.commonUndo,
    onAction: () async {
      await repo.deleteEvent(id);
      invalidateCalendarRelatedIn(container);
    },
  );
}
