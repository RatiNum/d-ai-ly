import '../../../core/services/korean_datetime.dart';

/// 백엔드(/parse) 응답의 함수 호출에 앱의 결정적 규칙을 덧입힌다.
///
/// 온디바이스 경로는 날짜·시각을 코드로 보정하고 추정 시각에 표식을 붙이는데,
/// 클라우드 경로는 모델 출력을 그대로 믿고 있었다. 그래서 같은 문장이 경로에 따라
/// 다르게 저장됐다 — 리허설에서 '다음주 목요일'이 다다음 주로 들어가고, '9시 회의'가
/// 표식 없이 저장돼 원탭 정정이 뜨지 않았다. 설계 원칙("LLM 은 고르고 코드는
/// 계산한다")대로 두 경로가 같은 규칙을 지나게 한다.
///
/// 손대는 것은 두 가지뿐이고, 온디바이스 보정과 같은 가드(단일 호출 · 표현 1개)를 쓴다:
///   · 날짜 — 문장에 날짜 표현이 정확히 하나면 코드 계산값으로 덮어쓴다.
///   · 시각 — 문장에 시각 표현이 정확히 하나면 규칙의 시각으로 맞추고, 규칙이
///     오전/오후를 추정한 경우 `ampm_inferred=1` 을 붙인다(정정 스낵바의 조건).
///     서버가 이미 표식을 붙였으면 서버 값을 존중한다.
/// 금액은 건드리지 않는다 — '커피 4500원 두 잔' 처럼 모델이 곱셈을 맡는 문장이 있다.
List<Map<String, dynamic>> harmonizeBackendCalls(
  List<Map<String, dynamic>> calls,
  String text, {
  DateTime? now,
}) {
  if (calls.length != 1) return calls;
  final call = calls.first;
  final name = call['name'] as String?;
  if (name == null) return calls;
  final args = Map<String, dynamic>.from(call['arguments'] as Map? ?? const {});

  if ((name == 'add_calendar' || name == 'add_expense') &&
      countKoreanDateExprs(text) == 1) {
    final d = extractKoreanDate(text, now: now);
    if (d != null) args['date'] = d;
  }

  if ((name == 'add_calendar' || name == 'set_alarm') &&
      countKoreanTimeExprs(text) == 1 &&
      args['ampm_inferred'] == null) {
    final intent = name == 'set_alarm' ? TimeIntent.alarm : TimeIntent.calendar;
    final info = extractKoreanTimeInfo(text, intent: intent);
    if (info != null) {
      args['time'] = info.time;
      if (info.inferred) args['ampm_inferred'] = 1;
    }
  }

  return [
    {...call, 'arguments': args},
  ];
}
