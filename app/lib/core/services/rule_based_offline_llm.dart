import 'korean_datetime.dart';
import 'on_device_llm.dart';

/// 규칙 기반 오프라인 파서 — BASIC 4함수(add_expense/add_income/set_alarm/add_calendar).
///
/// 오프라인 폴백을 '실제로 동작'하게 하는 1차 구현. FunctionGemma(LiteRT) 온디바이스
/// 모델이 준비되면 같은 [OnDeviceLlm] 인터페이스로 교체/체이닝한다.
/// LLM 이 아니므로 보수적으로: 확신할 수 있는 패턴만 처리하고, 아니면 빈 결과.
class RuleBasedOfflineLlm implements OnDeviceLlm {
  const RuleBasedOfflineLlm();

  @override
  Future<List<Map<String, dynamic>>> parse(
    String text, {
    bool basicOnly = true,
  }) async {
    final t = text.trim();
    if (t.isEmpty) return const [];

    final amount = _extractAmount(t);
    final date = _extractDate(t);

    // 우선순위: 수입 > 지출 > 알람 > 일정 (키워드 확신도 순)
    if (amount != null && _hasAny(t, ['월급', '수입', '입금', '받았', '용돈'])) {
      return [
        {
          'name': 'add_income',
          'arguments': {
            'amount': amount,
            if (_hasAny(t, ['월급', '급여'])) 'category': '급여',
            if (_hasAny(t, ['매월', '매달'])) 'is_recurring': 1,
          },
        },
      ];
    }
    if (amount != null && _hasAny(t, ['썼', '지출', '결제', '샀', '냈'])) {
      final merchant = _extractMerchant(t);
      return [
        {
          'name': 'add_expense',
          'arguments': {'amount': amount, 'merchant': ?merchant, 'date': ?date},
        },
      ];
    }
    if (_hasAny(t, ['알람', '깨워', '기상'])) {
      final alarm = extractKoreanTimeInfo(t, intent: TimeIntent.alarm);
      if (alarm != null) {
        return [
          {
            'name': 'set_alarm',
            'arguments': {
              'label': _hasAny(t, ['기상', '깨워']) ? '기상' : '알람',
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
    if (date != null && _hasAny(t, ['일정', '약속', '미팅', '회의', '예약'])) {
      final title = _extractTitle(t);
      if (title != null) {
        final cal = extractKoreanTimeInfo(t, intent: TimeIntent.calendar);
        return [
          {
            'name': 'add_calendar',
            'arguments': {
              'title': title,
              'date': date,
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

  /// '4500원' '3만원' '만 2천원' '3만 5천원' → 원 단위 double. (공용 헬퍼 위임)
  double? _extractAmount(String t) => extractKoreanAmount(t)?.toDouble();

  /// '오늘/내일/모레/N월 N일' → YYYY-MM-DD. (공용 헬퍼 위임)
  String? _extractDate(String t) => extractKoreanDate(t);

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
