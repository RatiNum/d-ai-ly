import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../../core/utils/date_keys.dart';
import '../../input/data/applied_record.dart';
import '../../insights/patterns/event_duration.dart';
import 'calendar_repository.dart';

/// 일정 간편 입력이 저장한 한 건 — 결과 스낵바와 '되돌리기'(그 행 지우기)의 재료.
@immutable
class QuickEventSaved {
  const QuickEventSaved({required this.id, required this.title});

  final int id;
  final String title;
}

/// 일정 간편 입력 한 건을 저장한다 — 일정 폼과 같은 리포지토리 경로. [time] 이 없으면
/// 종일이고 끝도 없다. [lengthAuto] 면 그 끝은 앱이 둔 값(평소 길이·1시간)이라 길이
/// 학습에 넣지 않는다(폼이 시간 칸에서 열어 끝을 그대로 둔 때와 같다).
Future<QuickEventSaved> saveQuickEvent({
  required CalendarRepository repo,
  required EventDurationLearning learning,
  required String title,
  required DateTime date,
  String? time,
  String? endTime,
  bool lengthAuto = false,
  bool alarm = false,
  String repeat = 'none',
}) async {
  final end = time == null ? null : endTime;
  final id = await repo.insertEvent(
    title: title,
    date: ymd(date),
    time: time,
    alarmYn: alarm ? 1 : 0,
    repeat: repeat,
    endTime: end,
  );
  if (lengthAuto && time != null && end != null) {
    unawaited(
      learning.noteFilled([
        AppliedRecord(
          kind: 'calendar',
          id: id,
          usualMinutes: minutesBetween(time, end),
        ),
      ]),
    );
  }
  return QuickEventSaved(id: id, title: title);
}
