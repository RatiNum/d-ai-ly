import 'on_device_llm.dart';

/// 규칙 기반 오프라인 파서 — BASIC 4함수(add_expense/add_income/set_alarm/add_calendar).
///
/// 오프라인 폴백을 '실제로 동작'하게 하는 1차 구현. FunctionGemma(LiteRT) 온디바이스
/// 모델이 준비되면 같은 [OnDeviceLlm] 인터페이스로 교체/체이닝한다.
/// LLM 이 아니므로 보수적으로: 확신할 수 있는 패턴만 처리하고, 아니면 빈 결과.
class RuleBasedOfflineLlm implements OnDeviceLlm {
  const RuleBasedOfflineLlm();

  @override
  Future<List<Map<String, dynamic>>> parse(String text,
      {bool basicOnly = true}) async {
    final t = text.trim();
    if (t.isEmpty) return const [];

    final amount = _extractAmount(t);
    final time = _extractTime(t);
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
        }
      ];
    }
    if (amount != null && _hasAny(t, ['썼', '지출', '결제', '샀', '냈'])) {
      final merchant = _extractMerchant(t);
      return [
        {
          'name': 'add_expense',
          'arguments': {
            'amount': amount,
            'merchant': ?merchant,
            'date': ?date,
          },
        }
      ];
    }
    if (time != null && _hasAny(t, ['알람', '깨워', '기상'])) {
      return [
        {
          'name': 'set_alarm',
          'arguments': {
            'label': _hasAny(t, ['기상', '깨워']) ? '기상' : '알람',
            'time': time,
            if (_hasAny(t, ['매일', '평일'])) 'repeat': _hasAny(t, ['평일']) ? 'weekdays' : 'daily',
          },
        }
      ];
    }
    if (date != null && _hasAny(t, ['일정', '약속', '미팅', '회의', '예약'])) {
      final title = _extractTitle(t);
      if (title != null) {
        return [
          {
            'name': 'add_calendar',
            'arguments': {
              'title': title,
              'date': date,
              'time': ?time,
            },
          }
        ];
      }
    }
    return const [];
  }

  bool _hasAny(String t, List<String> keys) => keys.any(t.contains);

  /// '4500원' '3만원' '9천원' '3만 5천원' → 원 단위 double.
  double? _extractAmount(String t) {
    final compound =
        RegExp(r'(\d+)\s*만\s*(\d+)\s*천\s*원').firstMatch(t); // 3만 5천원
    if (compound != null) {
      return int.parse(compound.group(1)!) * 10000 +
          int.parse(compound.group(2)!) * 1000.0;
    }
    final man = RegExp(r'(\d[\d,]*)\s*만\s*원').firstMatch(t);
    if (man != null) {
      return double.parse(man.group(1)!.replaceAll(',', '')) * 10000;
    }
    final chun = RegExp(r'(\d[\d,]*)\s*천\s*원').firstMatch(t);
    if (chun != null) {
      return double.parse(chun.group(1)!.replaceAll(',', '')) * 1000;
    }
    final won = RegExp(r'(\d[\d,]*)\s*원').firstMatch(t);
    if (won != null) {
      return double.parse(won.group(1)!.replaceAll(',', ''));
    }
    return null;
  }

  /// '오후 3시' '7시 반' '아침 8시 30분' → HH:MM.
  String? _extractTime(String t) {
    final m = RegExp(r'(오전|오후|아침|저녁|밤)?\s*(\d{1,2})\s*시\s*(반|(\d{1,2})\s*분)?')
        .firstMatch(t);
    if (m == null) return null;
    var hour = int.parse(m.group(2)!);
    final meridiem = m.group(1);
    if ((meridiem == '오후' || meridiem == '저녁' || meridiem == '밤') && hour < 12) {
      hour += 12;
    }
    if (hour > 23) return null;
    var minute = 0;
    if (m.group(3) == '반') {
      minute = 30;
    } else if (m.group(4) != null) {
      minute = int.parse(m.group(4)!);
    }
    return '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  }

  /// '오늘/내일/모레/N월 N일' → YYYY-MM-DD.
  String? _extractDate(String t) {
    final now = DateTime.now();
    String ymd(DateTime d) => d.toIso8601String().substring(0, 10);
    if (t.contains('오늘')) return ymd(now);
    if (t.contains('내일')) return ymd(now.add(const Duration(days: 1)));
    if (t.contains('모레')) return ymd(now.add(const Duration(days: 2)));
    if (t.contains('어제')) return ymd(now.subtract(const Duration(days: 1)));
    final md = RegExp(r'(\d{1,2})\s*월\s*(\d{1,2})\s*일').firstMatch(t);
    if (md != null) {
      final month = int.parse(md.group(1)!);
      final day = int.parse(md.group(2)!);
      var d = DateTime(now.year, month, day);
      if (d.isBefore(DateTime(now.year, now.month, now.day))) {
        d = DateTime(now.year + 1, month, day); // 지난 날짜면 내년으로
      }
      return ymd(d);
    }
    return null;
  }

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
