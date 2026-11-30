/// 검증 층이 모델의 호출에 한 일 한 건 — '근거 보기'의 재료.
///
/// 앱의 약속은 "LLM 은 해석하고, 저장한 값은 앱이 책임진다"이다. 그 약속을 화면에서
/// 보여 주려면 보정 규칙이 무엇을 바꿨는지(또는 지웠는지)를 남겨야 한다. 보정 함수의
/// 결과(호출 목록)는 그대로 두고, 같은 자리에서 이 기록만 함께 낸다 — 기록 때문에
/// 저장되는 값이 달라지는 일은 없다.
library;

import 'package:flutter/foundation.dart';

/// 검증 층이 한 일의 종류.
enum NoteKind {
  /// 문장의 날짜 말을 기기 시계로 계산해 날짜를 정했다(모델 값과 같을 수도 있다).
  dateComputed,

  /// 날짜 말이 없는 조각이 앞 조각의 날짜를 따랐다.
  dateInherited,

  /// 모델이 준 날짜의 연도를 바로잡았다.
  yearFixed,

  /// 이미 쓴 돈이라 미래 날짜 대신 오늘(또는 지난 그 날)로 기록했다.
  pastSpendClamped,

  /// 시각을 문장의 시각 표현으로 다시 읽었다(모델 값과 같을 수도 있다).
  timeFromRule,

  /// 오전/오후를 사용자가 말하지 않아 규칙이 골랐다(원탭 정정 대상).
  ampmInferred,

  /// 문장에 없는 시각을 지우고 종일 일정으로 두었다('저녁' → 19:00).
  inventedTimeRemoved,

  /// 상대 시각('1시간 뒤')을 기기 시계로 계산했다.
  relativeTime,

  /// 금액이 없는 지출·수입을 일정으로 바꿨다.
  amountlessToCalendar,

  /// 금액이 없는 지출·수입을 저장하지 않았다.
  amountlessDropped,

  /// 빠진 반복일('매월 25일')을 문장대로 채웠다.
  recurDayFilled,

  /// 문장의 금액 표현으로 금액을 다시 계산했다(모델 값과 같을 수도 있다).
  amountComputed,

  /// 문장에 없는 금액의 호출을 지웠다(방해 숫자).
  ghostAmountDropped,

  /// 알람 말이 없는 알람을 일정으로 바꿨다.
  alarmToCalendar,

  /// 수입을 말한 문장의 지출을 수입으로 바꿨다.
  expenseToIncome,

  /// 요청이 아니거나 근거 없는 일정을 저장하지 않았다.
  calendarDropped,

  /// 문장에 없는 제목·라벨을 문장의 말로 바꿨다.
  titleFixed,

  /// 금액이 0원(또는 빠짐)이라 저장하지 않았다.
  zeroAmountSkipped,

  /// 문장에 없는 시각을 사용자가 알려 준 말로 채웠다([VerificationNote.before] 가 그 말).
  timeFromNote,

  /// 시각 없이 때 말('저녁')만 있어 그 때의 기본 시각(새벽 6시·아침 8시·점심 12시·
  /// 저녁 6시·밤 9시)을 넣었다([VerificationNote.before] 가 그 낱말).
  partOfDayTime,
}

@immutable
class VerificationNote {
  const VerificationNote(
    this.kind, {
    this.call,
    this.fn,
    this.subject,
    this.before,
    this.after,
  });

  final NoteKind kind;

  /// 보정이 끝난 호출 목록에서 이 기록이 가리키는 호출의 자리. 지운 호출이거나 자리를
  /// 짝지을 수 없으면(기기 모델의 조각 재질의) null.
  final int? call;

  /// 처음 모델이 고른 함수 이름('add_expense' 등).
  final String? fn;

  /// 사람이 알아볼 대상 이름(일정 제목·사용처·라벨). 없으면 null.
  final String? subject;

  /// 바꾸기 전 값('2026-11-12', '19:00', '5000'). 없었으면 null.
  final String? before;

  /// 바꾼 뒤 값. 지웠으면 null.
  final String? after;

  /// 값이 실제로 바뀌었는가(또는 호출을 지우거나 종류를 바꿨는가). 확인만 하고 같은
  /// 값이면 '검증이 바꾼 것'에 넣지 않는다.
  bool get changed => switch (kind) {
    NoteKind.dateComputed ||
    NoteKind.pastSpendClamped ||
    NoteKind.timeFromRule ||
    NoteKind.amountComputed ||
    NoteKind.relativeTime => before != null && before != after,
    NoteKind.dateInherited || NoteKind.ampmInferred => false,
    _ => true,
  };

  /// 같은 호출 자리를 다른 값으로.
  VerificationNote at(int? index) => VerificationNote(
    kind,
    call: index,
    fn: fn,
    subject: subject,
    before: before,
    after: after,
  );

  @override
  bool operator ==(Object other) =>
      other is VerificationNote &&
      other.kind == kind &&
      other.call == call &&
      other.fn == fn &&
      other.subject == subject &&
      other.before == before &&
      other.after == after;

  @override
  int get hashCode => Object.hash(kind, call, fn, subject, before, after);

  @override
  String toString() =>
      'VerificationNote($kind, call: $call, fn: $fn, subject: $subject, '
      '$before → $after)';
}

/// 호출의 사람이 알아볼 이름(제목·사용처·분류·라벨). 없으면 null.
String? callSubject(Map<String, dynamic> call) {
  final args = call['arguments'];
  if (args is! Map) return null;
  for (final k in ['title', 'merchant', 'label', 'category', 'task_hint']) {
    final v = args[k];
    if (v is String && v.trim().isNotEmpty) return v.trim();
  }
  return null;
}
