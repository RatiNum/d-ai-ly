import '../utils/category.dart';
import '../utils/date_keys.dart';
import 'korean_datetime.dart';
import 'relative_time.dart';
import 'on_device_llm.dart';
import 'past_spend.dart';
import 'record_edit_rules.dart';

/// 규칙 기반 오프라인 파서 — BASIC 4함수(add_expense/add_income/set_alarm/add_calendar)와
/// 단순한 꼴의 고치기·지우기(edit_record/delete_record, [editCallsFromText]).
///
/// 오프라인 폴백을 '실제로 동작'하게 하는 1차 구현. FunctionGemma(LiteRT) 온디바이스
/// 모델이 준비되면 같은 [OnDeviceLlm] 인터페이스로 교체/체이닝한다.
/// LLM 이 아니므로 보수적으로: 확신할 수 있는 패턴만 처리하고, 아니면 빈 결과.
///
/// 복합 의도('내일 2시 병원 가고 저녁엔 영화 예매')는 [intentSegments] 로 조각내어
/// 조각마다 한 호출을 만든다. 날짜가 없는 조각은 앞 조각의 날짜를 물려받고('오후 3시
/// 은행'은 '내일'), '하루 전'은 앞 조각 날짜 기준으로 계산한다.
class RuleBasedOfflineLlm implements OnDeviceLlm {
  const RuleBasedOfflineLlm({this.now});

  /// 상대 날짜('어제', '내일')의 기준 시각. null 이면 지금. 같은 문장을 다른 기준일로
  /// 걸러 내는 호출부(일기의 '지난 일은 일정이 아니다')가 시계를 하나로 맞추는 데 쓴다.
  final DateTime? now;

  /// 시각만 있고 날짜가 없는 문장을 일정으로 볼 근거가 되는 어휘.
  /// ('3시라는 숫자가 좋아'는 시각이 있어도 일정이 아니다.)
  static const _scheduleCues = [
    '일정',
    '약속',
    '미팅',
    '회의',
    '예약',
    '수업',
    '모임',
    '파티',
    '회식',
    '면담',
    '세미나',
    '검진',
    '운동',
    '헬스',
    '영화',
    '출근',
    '퇴근',
    '발표',
    '면접',
    '송금',
    '기상',
    '밥',
    '등산',
    '축구',
    '여행',
    '출장',
    '식사',
    '강의',
    '병원',
    '치과',
    '요가',
    '은행',
  ];

  static const _alarmCues = ['알람', '알림', '깨워', '기상'];

  static const _expenseVerbs = [
    '썼',
    '쓴',
    '지출',
    '결제',
    '샀',
    '냈',
    '값',
    '비 ',
    '나갔',
    '나옴',
    '나왔',
    '긁',
  ];
  static const _recordCues = ['기록', '적어', '가계부', '박아', '올려'];

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    final t = text.trim();
    if (t.isEmpty) return const [];
    // 이미 저장한 기록 고치기·지우기('치과 4시로 옮겨줘', '방금 거 취소')가 먼저다 —
    // 아래 규칙은 이 문장을 새 일정으로 읽는다.
    final edit = editCallsFromText(t);
    if (edit.isNotEmpty) return edit;
    final segments = intentSegments(t);
    if (segments.length >= 2) {
      final out = <Map<String, dynamic>>[];
      String? prevDate;
      for (final seg in segments) {
        final date =
            extractKoreanDate(seg, now: now) ??
            relativeToPrevDate(seg, prevDate) ??
            prevDate;
        out.addAll(parseSegment(seg, inheritedDate: date));
        prevDate = date ?? prevDate;
      }
      if (out.length >= 2) return out;
    }
    return parseSegment(t);
  }

  /// 한 의도 조각을 호출 하나로. [inheritedDate] 는 조각에 날짜가 없을 때 쓰는 날짜
  /// (앞 조각에서 물려받은 것). 조각에 날짜 표현이 있으면 그것이 우선한다.
  List<Map<String, dynamic>> parseSegment(
    String text, {
    String? inheritedDate,
  }) {
    final t = text.trim();
    if (t.isEmpty) return const [];

    // 상대 시각('3분 뒤', '1시간 30분 뒤') — 알람 어휘가 있으면 알람, 일정 어휘가
    // 있으면 일정을 지금 + 간격으로. 절대 시각이 따로 있어 어느 쪽인지 모르면 아래의
    // 보통 규칙으로 넘긴다(자리표시 시각 00:00 을 내보내지 않는다).
    final rel = relativeTimeIn(t);
    final at = relativeMomentIn(t, now: now);
    if (rel != null && at != null && _extractAmount(t) == null) {
      final rest = t.replaceFirst(rel.phrase, ' ');
      final when = {'time': hhmm(at), 'date': ymd(at)};
      if (_hasAny(t, _alarmCues) || !_hasAny(rest, _scheduleCues)) {
        return [
          {
            'name': 'set_alarm',
            'arguments': {'label': _alarmLabel(rest), ...when},
          },
        ];
      }
      return [
        {
          'name': 'add_calendar',
          'arguments': {
            'title': koreanTitleFallback(rest) ?? rest.trim(),
            ...when,
          },
        },
      ];
    }

    // 단위 있는 금액('4500원')이 먼저, 없으면 단위 없는 숫자('15000'). 단위 없는 숫자는
    // 아래의 금액 문맥(수입·지출 어휘, 짧은 지출 메모)에서만 금액이다.
    final unitAmount = _extractAmount(t);
    final amount = unitAmount ?? bareKoreanAmount(t)?.toDouble();
    final ownDate = extractKoreanDate(t, now: now);
    final date = ownDate ?? inheritedDate;

    // 우선순위: 수입 > 지출 > 알람 > 일정 (키워드 확신도 순)
    if (amount != null && _hasAny(t, ['월급', '수입', '입금', '받았', '용돈'])) {
      final recurring = _hasAny(t, ['매월', '매달', '다달이']);
      final recurDay = recurring ? monthlyRecurDay(t) : null;
      return [
        {
          'name': 'add_income',
          'arguments': {
            'amount': amount,
            // 간편 입력과 같은 이름(월급)으로 — 저장할 때도 급여·봉급은 월급으로 모은다.
            if (_hasAny(t, ['월급', '급여'])) 'category': salaryCategory,
            if (recurring) 'is_recurring': 1,
            // '매월 25일 월급' — 반복일이 없으면 반복 회차가 생기지 않는다.
            'recur_day': ?recurDay,
          },
        },
      ];
    }
    // 아직 사지 않은 돈('살까 말까', '아직 안 냈으니까 일정만')은 기록하지 않는다.
    final unspent = RegExp(
      r'살까|말까|안\s?샀|안\s?냈|아직\s?안|사고\s?싶|살\s?거',
    ).hasMatch(t);
    final verb = _hasAny(t, _expenseVerbs) || _hasAny(t, _recordCues);
    final memo = verb ? null : _shortSpendItem(t, ownDate);
    // 지출 동사가 없어도 금액 + 기록 요청('6100원 나갔네 적어줘', '만 2천원 나옴 기록 좀')
    // 은 지출이다 — 금액이 든 문장을 제목 삼아 일정을 만들던 것(10-05 범위 E #4·#21).
    // 동사 없는 짧은 메모('커피 4500', '점심 9000원')도 지출이다.
    if (amount != null && !unspent && (verb || memo != null)) {
      final merchant =
          _extractMerchant(t) ?? ((memo?.isNotEmpty ?? false) ? memo : null);
      final spentOn = clampPastSpendDate(
        memo != null ? ownDate : date,
        t,
        now ?? DateTime.now(),
      );
      return [
        {
          'name': 'add_expense',
          'arguments': {
            'amount': amount,
            'merchant': ?merchant,
            'date': ?spentOn,
          },
        },
      ];
    }
    if (_hasAny(t, _alarmCues)) {
      final alarm = extractKoreanTimeInfo(t, intent: TimeIntent.alarm);
      if (alarm != null) {
        return [
          {
            'name': 'set_alarm',
            'arguments': {
              'label': _alarmLabel(t),
              'time': alarm.time,
              if (_hasAny(t, ['매일', '평일']))
                'repeat': _hasAny(t, ['평일']) ? 'weekdays' : 'daily',
              // 오전/오후를 규칙이 골랐으면 표시 — 결과 카드의 원탭 정정 대상.
              if (alarm.inferred) 'ampm_inferred': 1,
            },
          },
        ];
      }
    }
    // 일정: 날짜가 있으면 그 날, 시각만 있으면 일정 어휘가 있을 때 오늘.
    // 잡담·질문('오늘 점심 뭐 먹지')은 날짜가 있어도 만들지 않는다.
    final cal = extractKoreanTimeInfo(t, intent: TimeIntent.calendar);
    // 금액이 있고 시각이 없는 조각은 일정이 아니다('회비가 3만원이라던데 아직 안 냈으니까').
    // 단위 없는 숫자는 문장 끝 금액('내일 회비 30000')일 때만 금액으로 본다 —
    // '내일 2026 프로젝트 킥오프'는 일정이다.
    final moneyShaped = unitAmount != null || trailingKoreanAmount(t) != null;
    final qualifies =
        !(moneyShaped && cal == null) &&
        (date != null || (cal != null && _hasAny(t, _scheduleCues)));
    if (qualifies && !looksLikeChatter(t)) {
      final title = koreanTitleFallback(t) ?? _extractTitle(t);
      if (title != null) {
        return [
          {
            'name': 'add_calendar',
            'arguments': {
              'title': title,
              'date': ?date,
              'time': ?cal?.time,
              if (cal?.inferred ?? false) 'ampm_inferred': 1,
            },
          },
        ];
      }
    }
    return const [];
  }

  bool _hasAny(String t, List<String> keys) => keys.any(t.contains);

  /// 알람 라벨 — '출근 알람'의 '출근' 처럼 알람 어휘를 뺀 명사구. 없으면 기상/알람.
  String _alarmLabel(String t) {
    final stripped = koreanTitleFallback(
      t.replaceAll(RegExp(r'알람|알림|맞춰|깨워\s*줘|깨워'), ' '),
    );
    if (stripped != null && stripped.isNotEmpty) return stripped;
    return _hasAny(t, ['기상', '깨워']) ? '기상' : '알람';
  }

  /// '4500원' '3만원' '만 2천원' '3만 5천원' → 원 단위 double. (공용 헬퍼 위임)
  double? _extractAmount(String t) => extractKoreanAmount(t)?.toDouble();

  /// '커피 4500' '점심 9000원' '어제 택시 15000' — 낱말 한두 개 뒤에 금액으로 끝나는
  /// 짧은 지출 메모의 품목(마지막 낱말, 일기 규칙과 같다 — '점심에 김밥 4천원'은 김밥).
  /// [ownDate] 는 조각 자신의 날짜 — 미래면('내일 헬스장 30000') 아직 쓴 돈이 아니다.
  /// 메모가 아니면 null, 품목 없는 메모('점심에 4천원')면 빈 문자열.
  String? _shortSpendItem(String t, String? ownDate) {
    final tail = trailingKoreanAmount(t);
    if (tail == null) return null;
    var item = tail.head.replaceFirst(RegExp(r'^(오늘|어제|그저께|그제)\s*'), '').trim();
    // '아까 카페 갔다왔어 4500원' — 때 부사와 서술어는 품목이 아니다(품목이 '갔다왔어'가
    // 되던 것). 걷고 남는 게 없으면 그대로 둔다.
    item = stripTitleTalk(item);
    final today = ymd(now ?? DateTime.now());
    if (ownDate != null && ownDate.compareTo(today) > 0) return null;
    // 쓴 시각이 앞에 붙은 메모('어제 3시에 커피 4500원', '오늘 오후 2시 점심 9000원') —
    // 시각을 걷고 품목을 본다. 오늘·날짜 없는 문장에서 일정 어휘가 남으면('3시 회의
    // 4500원') 일정이다. 지난날의 일정은 만들 수 없으니 지난날이면 어휘와 상관없이 쓴 돈이다.
    final spentAt = _leadingSpendTime.firstMatch(item);
    if (spentAt != null) {
      item = item.substring(spentAt.end).trim();
      final past = ownDate != null && ownDate.compareTo(today) < 0;
      if (!past && _hasAny(item, _scheduleCues)) return null;
    }
    if (!RegExp(r'^[가-힣A-Za-z]+(\s+[가-힣A-Za-z]+){0,2}$').hasMatch(item)) {
      return null;
    }
    if (_hasAny(item, _alarmCues) || countKoreanDateExprs(item) > 0) {
      return null;
    }
    final last = item.split(RegExp(r'\s+')).last;
    // '점심에 4천원' — 때 말은 품목이 아니다. 메모이긴 하니 빈 문자열(품목 없음).
    if (RegExp(r'^(아침|점심|저녁|밤|새벽|오전|오후)(에|엔|에는)$').hasMatch(last)) {
      return '';
    }
    return last;
  }

  /// 짧은 지출 메모 앞의 쓴 시각 '3시에'·'오후 2시'·'저녁 7시 반쯤'.
  static final _leadingSpendTime = RegExp(
    r'^(?:(?:오전|오후|아침|점심|저녁|밤|낮|새벽)\s*)?\d{1,2}\s*시'
    r'(?:\s*(?:반|\d{1,2}\s*분))?\s*(?:에|쯤|경)?\s+',
  );

  /// 'OO에서 ... 썼어' 의 사용처.
  String? _extractMerchant(String t) {
    final m = RegExp(r'([가-힣A-Za-z0-9]+)\s*에서').firstMatch(t);
    return m?.group(1);
  }

  /// 일정 제목: 키워드 앞의 명사구를 단순 추출('팀 미팅' 등), 실패 시 키워드 자체.
  String? _extractTitle(String t) {
    for (final kw in ['미팅', '회의', '약속', '예약', '일정']) {
      final idx = t.indexOf(kw);
      if (idx >= 0) {
        // 키워드 직전 단어까지 포함(예: '팀 미팅')
        final before = t.substring(0, idx).trim().split(RegExp(r'\s+'));
        final prev = before.isNotEmpty ? before.last : '';
        final cleaned = prev.replaceAll(RegExp(r'[^가-힣A-Za-z0-9]'), '');
        if (cleaned.isNotEmpty &&
            !RegExp(r'^\d').hasMatch(cleaned) &&
            !_hasAny(cleaned, ['오늘', '내일', '모레', '시', '분'])) {
          return '$cleaned $kw';
        }
        return kw;
      }
    }
    return null;
  }
}
