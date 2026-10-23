/// 결제 알림 한 건의 해석 — 네이티브 리스너가 큐에 남긴 조각(금액을 뗀 60자 글·금액·
/// 패키지·시각)에서 가게 이름과 종류(승인·취소)를 건진다.
///
/// 알림 글은 저장하지 않는다. 여기서 건진 가게 이름·금액·날짜만 지출 행이 되고, 조각은
/// 큐를 비우는 순간 사라진다. 순수 함수라 카드사·페이 앱별 문구를 테스트로 고정한다.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart' show immutable;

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

  /// 금액을 뗀 알림 글(60자 이내).
  final String text;

  /// 알림을 띄운 앱의 패키지.
  final String pkg;

  /// 알림이 뜬 시각(기기 현지).
  final DateTime postedAt;

  /// 네이티브가 '취소'를 봤는가.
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
  });

  final int amount;

  /// 가게 이름. 글에서 아무것도 못 건지면 null.
  final String? merchant;
  final PaymentKind kind;
  final DateTime postedAt;

  bool get isCancel => kind == PaymentKind.cancel;

  /// 같은 결제로 보는 열쇠 — 금액·분 단위 시각·가게. 카드사와 페이 앱이 같은 결제를
  /// 둘 다 알리면 글은 달라도 이 셋은 같다.
  String get dedupeKey =>
      '$amount|${postedAt.millisecondsSinceEpoch ~/ 60000}|${merchant ?? ''}';
}

/// 가게 이름의 최대 길이 — 내역 제목 한 줄.
const paymentMerchantMaxLength = 30;

/// 알림 조각 → 해석. 취소는 네이티브 표시 또는 글의 '취소'로 본다.
ParsedPayment parsePayment(PaymentNotice notice) => ParsedPayment(
  amount: notice.amount,
  merchant: extractMerchant(notice.text),
  kind: notice.cancel || notice.text.contains('취소')
      ? PaymentKind.cancel
      : PaymentKind.approval,
  postedAt: notice.postedAt,
);

/// 대괄호·소괄호 묶음, 남은 금액('누적 1,234원'·'잔액 …원'), 날짜, 시각 — 통째로 뗀다.
final _blockPatterns = <RegExp>[
  RegExp(r'\[[^\]]*\]'),
  RegExp(r'\([^)]*\)'),
  RegExp(r'[\d,]+\s*원'),
  RegExp(r'\d{2,4}[./-]\d{1,2}[./-]\d{1,2}'),
  RegExp(r'\d{1,2}[./-]\d{1,2}'),
  RegExp(r'\d{1,2}월\s*\d{1,2}일'),
  RegExp(r'\d{4}년'),
  RegExp(r'\d{1,2}:\d{2}(?::\d{2})?'),
  RegExp(r'(?:오전|오후)\s*\d{1,2}시(?:\s*\d{1,2}분)?'),
  RegExp(r'\d{1,2}시\s*\d{1,2}분'),
];

/// 카드사·은행·페이 이름 — 긴 것부터 지워야 '카드'가 먼저 빠져 'KB국민'이 남지 않는다.
const _issuers = [
  'KB국민카드',
  'NH농협카드',
  '카카오페이',
  '카카오뱅크',
  '네이버페이',
  '삼성페이',
  '애플페이',
  '토스뱅크',
  '토스페이',
  '케이뱅크',
  '신한은행',
  '국민은행',
  '우리은행',
  '하나은행',
  '기업은행',
  '농협은행',
  '체크카드',
  '신용카드',
  '국민카드',
  '신한카드',
  '삼성카드',
  '현대카드',
  '롯데카드',
  '우리카드',
  '하나카드',
  '농협카드',
  '비씨카드',
  '씨티카드',
  'BC카드',
  'KB국민',
  'NH농협',
  '페이코',
  '카카오',
  '네이버',
  '토스',
  '농협',
  '카드',
];

/// 결제 문구의 낱말 — 가게 이름이 아니다. 긴 것부터('사용처'가 '사용'보다 먼저).
const _keywords = [
  '승인취소',
  '승인번호',
  '승인금액',
  '결제금액',
  '사용처',
  '가맹점명',
  '가맹점',
  '일시불',
  '되었습니다',
  '하였습니다',
  '되었어요',
  '됐어요',
  '했어요',
  '합니다',
  '승인',
  '취소',
  '결제',
  '출금',
  '입금',
  '사용',
  '이체',
  '완료',
  '할부',
  '개월',
  '누적',
  '잔액',
  '금액',
  '합계',
  '해외',
  '국내',
  '체크',
  '신용',
  '알림',
  '안내',
];

/// 낱말 끝의 조사 — '스타벅스에서' → '스타벅스'.
const _suffixes = ['에서는', '에서', '으로'];

/// 혼자 남은 조사('4,500원을' 에서 금액이 빠진 '을').
const _particles = {
  '을',
  '를',
  '이',
  '가',
  '은',
  '는',
  '에',
  '의',
  '로',
  '와',
  '과',
  '도',
  '서',
};

/// 가게 이름 — 카드사·결제 낱말·날짜·시각·가린 이름(*)·숫자를 모두 지우고, 이어진 채로
/// 남은 낱말 묶음 가운데 가장 긴 것. 아무것도 남지 않으면 null.
String? extractMerchant(String text) {
  // 묶음 패턴은 경계 표시(|)로 바꿔 낱말 묶음이 그 자리에서 끊기게 한다.
  var s = text.replaceAll(RegExp(r'[|·•,]'), ' | ');
  for (final p in _blockPatterns) {
    s = s.replaceAll(p, ' | ');
  }
  final tokens = s.split(RegExp(r'\s+'));
  final runs = <List<String>>[[]];
  for (final raw in tokens) {
    final word = _cleanToken(raw);
    if (word == null) {
      if (runs.last.isNotEmpty) runs.add([]);
    } else {
      runs.last.add(word);
    }
  }
  List<String>? best;
  var bestLength = 0;
  for (final run in runs) {
    final length = run.join(' ').length;
    if (length > bestLength) {
      best = run;
      bestLength = length;
    }
  }
  if (best == null) return null;
  final merchant = best.join(' ');
  return merchant.length > paymentMerchantMaxLength
      ? merchant.substring(0, paymentMerchantMaxLength).trimRight()
      : merchant;
}

/// 낱말 하나를 다듬는다. 가게 이름이 될 수 없으면 null(경계).
String? _cleanToken(String raw) {
  var t = raw.trim();
  if (t.isEmpty || t == '|') return null;
  // 가린 이름(홍*동)·숫자만 있는 것(승인번호·카드 끝자리)·'원' 홀로.
  if (t.contains('*') || RegExp(r'^\d+$').hasMatch(t) || t == '원') return null;
  for (final issuer in _issuers) {
    t = t.replaceAll(issuer, ' ');
  }
  for (final k in _keywords) {
    t = t.replaceAll(k, ' ');
  }
  // 낱말 안에서 지워진 자리는 공백 — 앞뒤를 떼고, 가운데가 끊겼으면 남은 조각들을 잇는다.
  t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return null;
  for (final suffix in _suffixes) {
    if (t.length > suffix.length + 1 && t.endsWith(suffix)) {
      t = t.substring(0, t.length - suffix.length);
      break;
    }
  }
  // 글자·숫자가 하나도 없거나(':' 같은 부호), 조사 한 글자만 남은 것.
  if (!RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(t)) return null;
  if (t.length == 1 && _particles.contains(t)) return null;
  return t;
}
