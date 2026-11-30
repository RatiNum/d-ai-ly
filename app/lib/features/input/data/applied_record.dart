import 'package:flutter/foundation.dart';

import '../../goals/data/saving_service.dart';
import 'record_change.dart';

/// 디스패처가 실제로 저장한 것 한 건 — 결과 문구와 '되돌리기'의 재료.
///
/// 모델이 부른 함수가 아니라 **저장된 값**을 담는다. 0원 지출처럼 디스패처가 걸러 낸
/// 호출은 들어오지 않고, 오전/오후 선호가 덮은 시각은 덮인 뒤의 값이 들어온다.
@immutable
class AppliedRecord {
  const AppliedRecord({
    required this.kind,
    this.id,
    this.title,
    this.date,
    this.time,
    this.endTime,
    this.usualMinutes,
    this.amount,
    this.repeat,
    this.month,
    this.goalId,
    this.recurDay,
    this.category,
    this.saving,
    this.undoable = true,
    this.change,
  });

  /// 'calendar' | 'expense' | 'income' | 'alarm' | 'mood' | 'task' | 'goal'
  /// | 'edit' | 'delete' | 'undo'(문장으로 고친·지운·되돌린 것 — [change] 에 앞뒤가 있다)
  final String kind;

  /// 저장한 행(또는 알람 알림)의 id. 목표는 확정 시트가 만든 목표의 id.
  final int? id;

  /// 일정 제목·지출 사용처(없으면 분류)·수입 분류·알람 라벨(기본 라벨이면 null)·태스크 제목·목표 제목.
  final String? title;

  /// 'YYYY-MM-DD'. 일정·지출·날짜 있는 알람만. null 이면 오늘(지출) 또는 날짜 없음(알람).
  final String? date;

  /// 'HH:MM'. 시각 없는 일정은 null.
  final String? time;

  /// 일정의 끝 'HH:MM'. 없으면 null.
  final String? endTime;

  /// 끝 시각을 문장이 아니라 평소 길이(분)로 채웠으면 그 길이 — 결과 문구가 밝히고
  /// '끝 시각 빼기' 칩이 뜬다. 문장이 준 끝이거나 끝이 없으면 null.
  final int? usualMinutes;

  final int? amount;

  /// 일정 'daily|weekly|monthly', 알람은 모델이 준 반복 문자열.
  final String? repeat;

  /// 가계부 무효화 대상 월('YYYY-MM'). null 이면 이번 달.
  final String? month;

  /// 완료한 태스크의 목표(무효화용).
  final int? goalId;

  /// 매달 들어오는 수입의 날(1~31). 한 번뿐인 수입은 null.
  final int? recurDay;

  /// 지출의 저장된 분류(미분류면 null) — 저장 직후 분류 고치기 칩이 보여 준다.
  final String? category;

  /// 수입이 저축 목표에 자동 배분된 내역 — 되돌리기가 수입 행과 함께 이만큼 뺀다.
  final SavingReceipt? saving;

  /// 같은 내용을 깨끗이 지울 수 있는가. 반복 일정(회차가 펼쳐짐)은 한 번에 되돌릴 수
  /// 없다. 목표는 태스크와 함께 지운다.
  final bool undoable;

  /// 문장으로 고치거나 지운 기록의 앞뒤('edit'·'delete'·'undo'). 되돌리기가 이것을 거꾸로
  /// 적용한다. 새로 저장한 기록은 null.
  final RecordChange? change;

  /// 저장 직후 고친 값(날짜·분류)으로 바꾼 사본. [clearCategory] 면 분류를,
  /// [clearEnd] 면 끝 시각(과 평소 길이 표시)을, [clearTime] 이면 시각을 비운다.
  AppliedRecord copyWith({
    String? date,
    String? time,
    String? month,
    String? category,
    bool clearCategory = false,
    bool clearEnd = false,
    bool clearTime = false,
  }) => AppliedRecord(
    kind: kind,
    id: id,
    title: title,
    date: date ?? this.date,
    time: clearTime ? null : (time ?? this.time),
    endTime: clearEnd ? null : endTime,
    usualMinutes: clearEnd ? null : usualMinutes,
    amount: amount,
    repeat: repeat,
    month: month ?? this.month,
    goalId: goalId,
    recurDay: recurDay,
    category: clearCategory ? null : (category ?? this.category),
    saving: saving,
    undoable: undoable,
    change: change,
  );
}

/// 되돌리기를 보여 줄 수 있는가 — 전부 깨끗이 지울 수 있을 때만. 일부만 지우면
/// '되돌렸어요'가 거짓이 된다.
bool canUndoAll(List<AppliedRecord> records) =>
    records.isNotEmpty && records.every((r) => r.undoable && r.id != null);
