/// 결제 알림 한 건의 해석 — 네이티브 리스너가 큐에 남긴 조각(금액을 뗀 60자 글·금액·
/// 패키지·시각)에서 가게 이름과 종류(승인·취소)를 건진다.
///
/// 알림 글은 저장하지 않는다. 여기서 건진 가게 이름·금액·날짜만 지출 행이 되고, 조각은
/// 큐를 비우는 순간 사라진다. 순수 함수라 카드사·페이 앱별 문구를 테스트로 고정한다.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;

import '../../../core/services/expense_category.dart';

/// 알림의 종류 — 승인(지출) 또는 취소(앞서 적은 지출을 지운다).
enum PaymentKind { approval, cancel }

/// 큐 파일의 한 줄. 네이티브 쪽 JSON 키와 1:1(PaymentNotificationListener.kt).
@immutable
class PaymentNotice {
  const PaymentNotice({
    required this.amount,
    required this.text,
    required this.pkg,
    required this.postedAt,
    this.cancel = false,
  });

  /// 원 단위 금액(양수).
  final int amount;

  /// 금액을 뗀 알림 글(60자 이내). 줄바꿈은 '|' 로 온다.
  final String text;

  /// 알림을 띄운 앱의 패키지.
  final String pkg;

  /// 알림이 뜬 시각(기기 현지).
  final DateTime postedAt;

  /// 네이티브가 '취소'·'환불'을 봤는가.
  final bool cancel;

  /// 한 줄 JSON → 알림. 깨진 줄·금액 없는 줄은 null(조용히 버린다).
  static PaymentNotice? fromLine(String line) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) return null;
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is! Map) return null;
      final amount = (decoded['amount'] as num?)?.round() ?? 0;
      final postedAt = (decoded['postedAt'] as num?)?.toInt();
      if (amount <= 0 || postedAt == null) return null;
      return PaymentNotice(
        amount: amount,
        text: decoded['text'] as String? ?? '',
        pkg: decoded['pkg'] as String? ?? '',
        postedAt: DateTime.fromMillisecondsSinceEpoch(postedAt),
        cancel: decoded['cancel'] == true,
      );
    } catch (_) {
      return null;
    }
  }
}

/// 해석 결과 — 지출 행에 들어갈 것만.
@immutable
class ParsedPayment {
  const ParsedPayment({
    required this.amount,
    required this.merchant,
    required this.kind,
    required this.postedAt,
    this.pkg = '',
  });

  final int amount;

  /// 가게 이름. 글에서 아무것도 못 건지면 null.
  final String? merchant;
  final PaymentKind kind;
  final DateTime postedAt;

  /// 알린 앱의 패키지 이름 — 카드사 앱과 페이 앱이 같은 결제를 둘 다 알리는지 가린다.
  final String pkg;

  bool get isCancel => kind == PaymentKind.cancel;

  /// 같은 결제로 보는 열쇠 — 금액·분 단위 시각·가게. 카드사와 페이 앱이 같은 가게
  /// 이름으로 둘 다 알리거나 알림이 고쳐 다시 올라와도 한 번만 적는다. 취소는 따로
  /// 센다(승인과 같은 분에 온 취소를 중복으로 삼키지 않게).
  String get dedupeKey =>
      '${isCancel ? 'cancel|' : ''}$amount|'
      '${postedAt.millisecondsSinceEpoch ~/ 60000}|${merchant ?? ''}';
}

abstract final class PaymentParser {
  /// 가게 이름의 최대 길이 — 내역 제목 한 줄.
  static const merchantMaxLength = 30;

  /// 알림 조각 → 해석. 광고와 입금(받은 돈)은 지출이 아니라 null.
  static ParsedPayment? parse(PaymentNotice notice) {
    final text = notice.text;
    if (isAd(text)) return null;
    final cancel = notice.cancel || _cancelWords.hasMatch(text);
    if (!cancel && isDeposit(text)) return null;
    return ParsedPayment(
      amount: notice.amount,
      merchant: merchant(text),
      kind: cancel ? PaymentKind.cancel : PaymentKind.approval,
      postedAt: notice.postedAt,
      pkg: notice.pkg,
    );
  }

  /// 광고 알림 — 정보통신망법이 붙이게 한 '(광고)' 표시. '3,000원 할인 쿠폰을 사용해
  /// 보세요' 같은 문구는 금액·결제 낱말이 있어도 결제가 아니다.
  static bool isAd(String text) =>
      text.contains('(광고)') || text.contains('[광고]');

  /// 받은 돈 — 출금 없이 입금만 말한다('이체 입금').
  static bool isDeposit(String text) =>
      text.contains('입금') && !text.contains('출금');

  static final _cancelWords = RegExp('취소|환불');

  /// 가게 이름 — 카드사·결제 낱말·날짜·시각·가린 이름(*)·번호를 모두 경계로 보고,
  /// 이어진 채로 남은 낱말 묶음 가운데 가장 긴 것(같으면 뒤의 것 — 카드 문자는 가게가
  /// 끝에 온다). 아무것도 남지 않으면 null.
  static String? merchant(String text) {
    var s = text;
    for (final p in _blocks) {
      s = s.replaceAll(p, ' | ');
    }
    s = s.replaceAll(_boundaryChars, ' | ');
    final runs = <List<String>>[[]];
    for (final raw in s.split(RegExp(r'\s+'))) {
      final word = _word(raw);
      if (word == null) {
        if (runs.last.isNotEmpty) runs.add([]);
      } else {
        runs.last.add(word);
      }
    }
    String? best;
    for (final run in runs) {
      if (run.isEmpty) continue;
      final name = run.join(' ');
      if (best == null || name.length >= best.length) best = name;
    }
    if (best == null) return null;
    return best.length > merchantMaxLength
        ? best.substring(0, merchantMaxLength).trimRight()
        : best;
  }

  /// 가게 이름의 분류 — 앱의 낱말 규칙(스타벅스 → 카페), 없으면 상호 목록. 모르면 null
  /// (미분류로 저장되고 '기타'로 보인다).
  static String? keywordCategory(String? merchant) {
    if (merchant == null || merchant.isEmpty) return null;
    final general = guessExpenseCategory(merchant);
    if (general != null) return general;
    for (final (category, pattern) in _brandRules) {
      if (RegExp(pattern, caseSensitive: false).hasMatch(merchant)) {
        return category;
      }
    }
    return null;
  }

  /// 묶음째 경계로 바꾸는 것 — 남은 금액('누적 1,234원'), 포인트, 할부 개월·건수, 날짜,
  /// 시각, 연도.
  static final _blocks = <RegExp>[
    RegExp(r'[\d,]+\s*원'),
    RegExp(r'[\d,]+\s*(?:P|포인트)(?![A-Za-z])'),
    RegExp(r'\d+\s*(?:개월|건)'),
    RegExp(r'\d{2,4}[./-]\d{1,2}[./-]\d{1,2}'),
    RegExp(r'\d{1,2}[./-]\d{1,2}'),
    RegExp(r'\d{1,2}월\s*\d{1,2}일'),
    RegExp(r'\d{2,4}년'),
    RegExp(r'\d{1,2}:\d{2}(?::\d{2})?'),
    RegExp(r'\d{1,2}시(?:\s*\d{1,2}분)?'),
  ];

  /// 칸을 나누는 부호. 괄호·대괄호도 경계일 뿐 안의 글은 버리지 않는다('(가스요금)').
  static final _boundaryChars = RegExp(r'[|·•,:;/→>()\[\]{}<]');

  static final _edgePunct = RegExp(
    r'^[^\p{L}\p{N}]+|[^\p{L}\p{N}]+$',
    unicode: true,
  );

  /// 낱말 하나 → 가게 이름 조각. 이름이 될 수 없으면 null(경계).
  static String? _word(String raw) {
    // 가린 이름(홍*동)·카드 번호(1*2*). 'GOOGLE*YOUTUBE' 같은 해외 상호는 둔다.
    if (raw.contains('*') && RegExp(r'[가-힣\d]').hasMatch(raw)) return null;
    var t = raw.replaceAll(_edgePunct, '');
    if (t.length < 2) return null; // 조사·요일·'(주)' 같은 한 글자
    if (RegExp(r'^[\d\-.]+$').hasMatch(t)) return null; // 번호
    if (_isNoise(t)) return null;
    for (final suffix in const ['에서는', '에서', '에게', '으로']) {
      if (t.endsWith(suffix) && t.length - suffix.length >= 2) {
        t = t.substring(0, t.length - suffix.length);
        break;
      }
    }
    if (t.endsWith('님')) return null; // 사람(나 또는 받는 사람)
    return t;
  }

  /// 결제 문구 — 문장 끝('결제했어요'), 또는 카드사·결제 낱말만 이어 붙인 것
  /// ('KB국민카드승인', '결제완료', '결제가'). 낱말 가운데의 일부만 같은 것('이삭토스트'의
  /// 토스)은 문구가 아니다.
  static bool _isNoise(String t) {
    if (_endings.any(t.endsWith)) return true;
    final s = t.toLowerCase();
    if (_isPieces(s)) return true;
    for (final particle in _particles) {
      if (s.length > particle.length &&
          s.endsWith(particle) &&
          _isPieces(s.substring(0, s.length - particle.length))) {
        return true;
      }
    }
    return false;
  }

  /// [s](소문자)가 [_pieces] 만 이어 붙인 것인가.
  static bool _isPieces(String s) {
    final ok = List<bool>.filled(s.length + 1, false);
    ok[s.length] = true;
    for (var i = s.length - 1; i >= 0; i--) {
      for (final p in _lowerPieces) {
        if (s.startsWith(p, i) && ok[i + p.length]) {
          ok[i] = true;
          break;
        }
      }
    }
    return ok[0];
  }

  /// 알림 문장의 끝 — 가게 이름은 이렇게 끝나지 않는다.
  static const _endings = ['어요', '아요', '해요', '세요', '네요', '니다'];

  /// 결제 낱말 뒤에 붙는 조사('결제가', '카드로').
  static const _particles = [
    '을',
    '를',
    '이',
    '가',
    '은',
    '는',
    '의',
    '로',
    '와',
    '과',
    '에',
    '도',
    '만',
  ];

  /// 카드사·은행·페이 이름과 결제 문구의 낱말.
  static const _pieces = [
    'Web발신',
    'KB',
    'NH',
    'IBK',
    'BC',
    'SC',
    '국민',
    '신한',
    '삼성',
    '현대',
    '롯데',
    '우리',
    '하나',
    '농협',
    '기업',
    '씨티',
    '비씨',
    '수협',
    '카카오',
    '네이버',
    '토스',
    '케이뱅크',
    '애플페이',
    '페이코',
    'PAYCO',
    '페이',
    'Pay',
    '뱅크',
    '은행',
    '카드',
    '체크',
    '신용',
    '법인',
    '개인',
    '승인',
    '취소',
    '결제',
    '출금',
    '입금',
    '사용',
    '사용처',
    '이체',
    '송금',
    '완료',
    '환불',
    '일시불',
    '할부',
    '누적',
    '잔액',
    '금액',
    '합계',
    '해외',
    '국내',
    '알림',
    '안내',
    '가맹점',
    '가맹점명',
    '번호',
    '내역',
    '적립',
    '포인트',
    '오전',
    '오후',
    '원',
    '총',
  ];

  static final _lowerPieces = [for (final p in _pieces) p.toLowerCase()];

  /// 앱의 낱말 규칙([guessExpenseCategory])이 모르는 상호 → 간편 입력 분류 이름.
  /// 결제 알림의 가게 이름은 '맘스터치'·'올리브영'처럼 상호만 와서 낱말 규칙이 비는 일이
  /// 많다. 같은 분류 이름 공간(서버·간편 입력)을 쓴다.
  static const _brandRules = <(String, String)>[
    ('배달', r'우아한형제들|배달의민족'),
    ('교통', r'카카오\s?T|카카오모빌리티|티머니|코레일|SRT|주유소|오일뱅크|칼텍스|S-?OIL'),
    ('식비', r'맥도날드|버거킹|롯데리아|맘스터치|서브웨이|KFC|본죽|한솥'),
    ('카페', r'빽다방|컴포즈|할리스|폴바셋|커피빈|파스쿠찌|공차'),
    ('간식', r'파리바게뜨|뚜레쥬르|배스킨|던킨|설빙'),
    ('편의점', r'미니스톱|emart24'),
    ('장보기', r'코스트코|노브랜드|컬리'),
    ('쇼핑', r'11번가|G마켓|지마켓|옥션|SSG|29CM|지그재그|에이블리'),
    ('뷰티', r'올리브영|아리따움|이니스프리'),
    ('생활용품', r'다이소'),
    ('공과금', r'관리비|가스\s?요금|전기\s?요금|수도\s?요금|한국전력|도시가스'),
    ('구독', r'멜론|스포티파이|디즈니|티빙|웨이브|왓챠'),
    ('문화', r'메가박스|롯데시네마|인터파크|예스24|알라딘'),
  ];
}
