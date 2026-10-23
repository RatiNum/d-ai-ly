// 결제 알림 해석 — 카드사·페이 앱·은행의 알림 문구에서 가게 이름·승인/취소·분류를 건진다.
// 입력은 네이티브 리스너가 큐에 남기는 그대로(금액·긴 번호를 지우고 줄바꿈은 '|', 60자)다.
import 'dart:convert';

import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/features/payments/data/payment_parser.dart';
import 'package:flutter_test/flutter_test.dart';

final _at = DateTime(2026, 10, 21, 12, 30);

/// PaymentNotificationListener.kt 의 redact 를 그대로 흉내 낸다.
PaymentNotice _queued(String title, String body) {
  final text = [title, body].where((s) => s.trim().isNotEmpty).join('\n');
  final amount = int.parse(
    RegExp(r'([\d,]{2,})\s*원').firstMatch(text)!.group(1)!.replaceAll(',', ''),
  );
  var redacted = text
      .replaceAll(RegExp(r'[\d,]+\s*원'), ' ')
      .replaceAll(RegExp(r'\d{4,}'), '')
      .replaceAll(RegExp(r'\s*[\r\n]+\s*'), '|')
      .replaceAll(RegExp(r'[ \t]+'), ' ')
      .trim();
  if (redacted.length > 60) redacted = redacted.substring(0, 60);
  return PaymentNotice(
    amount: amount,
    text: redacted,
    pkg: 'test.pkg',
    postedAt: _at,
    cancel: RegExp('취소|환불').hasMatch(text),
  );
}

void main() {
  group('카드사·페이 앱·은행 알림 문구', () {
    // (설명, 제목, 본문, 금액, 가게, 분류, 취소인가)
    final samples = <(String, String, String, int, String?, String?, bool)>[
      (
        'KB국민카드 — 문자 형식(여러 줄, [Web발신], 누적)',
        'KB국민카드',
        '[Web발신]\nKB국민카드1234승인\n홍*동님\n4,500원 일시불\n10/21 12:30\n'
            '스타벅스코리아\n누적1,234,560원',
        4500,
        '스타벅스코리아',
        '카페',
        false,
      ),
      (
        '신한카드 — 카드 끝자리 괄호, (일시불)에 붙은 날짜',
        '신한카드',
        '신한카드(1234)승인 홍*동 12,000원(일시불)10/21 13:05 김밥천국 누적345,000원',
        12000,
        '김밥천국',
        '식비',
        false,
      ),
      (
        '삼성카드 — 숫자가 든 상호와 지점',
        '삼성카드',
        '삼성카드 승인 홍*동 8,900원 일시불 10/21 18:42 GS25 역삼점',
        8900,
        'GS25 역삼점',
        '편의점',
        false,
      ),
      (
        '현대카드 — 대괄호 머리말',
        '현대카드',
        '[현대카드] 승인 홍*동님 54,000원 일시불 10/21 20:11 쿠팡',
        54000,
        '쿠팡',
        '쇼핑',
        false,
      ),
      (
        '롯데카드 — 가린 카드 번호',
        '롯데카드',
        '롯데카드(1*2*) 홍*동님 32,500원 승인 일시불 10/21 19:20 이마트 성수점',
        32500,
        '이마트 성수점',
        '장보기',
        false,
      ),
      (
        '우리카드 — 점으로 쓴 날짜, 상호 목록의 분류',
        '우리카드',
        '[우리카드] 승인 홍*동 15,000원 일시불 10.21 12:10 맘스터치 강남점',
        15000,
        '맘스터치 강남점',
        '식비',
        false,
      ),
      (
        'NH농협 체크카드 — 잔액',
        'NH농협카드',
        'NH농협카드 승인 홍*동 6,800원 체크 10/21 08:15 메가커피 선릉역점 '
            '잔액 1,234,567원',
        6800,
        '메가커피 선릉역점',
        '카페',
        false,
      ),
      (
        '토스 — 문장형("…에서 …원 결제했어요")',
        '토스',
        '올리브영 강남점에서 23,400원 결제했어요',
        23400,
        '올리브영 강남점',
        '뷰티',
        false,
      ),
      (
        '카카오페이 — 가운뎃점',
        '카카오페이',
        '결제 완료 · 스타벅스 역삼점 4,500원',
        4500,
        '스타벅스 역삼점',
        '카페',
        false,
      ),
      (
        '네이버페이 — [결제완료], 조사가 붙은 결제 낱말',
        '네이버페이',
        '[결제완료] 무신사 54,000원 결제가 완료되었습니다.',
        54000,
        '무신사',
        '쇼핑',
        false,
      ),
      (
        '카카오뱅크 출금 — 은행 출금 내용',
        '카카오뱅크',
        '출금 55,000원 가스요금 잔액 1,234,567원',
        55000,
        '가스요금',
        '공과금',
        false,
      ),
      (
        '승인취소 알림',
        '신한카드',
        '신한카드(1234)승인취소 홍*동 12,000원 10/21 13:20 김밥천국',
        12000,
        '김밥천국',
        '식비',
        true,
      ),
      (
        'BC카드 — 상호 안의 페이 이름(이삭토스트의 토스)은 지우지 않는다',
        'BC카드',
        'BC카드 승인 홍*동 3,500원 일시불 10/21 07:50 이삭토스트 역삼점',
        3500,
        '이삭토스트 역삼점',
        null,
        false,
      ),
    ];

    for (final (name, title, body, amount, merchant, category, cancel)
        in samples) {
      test(name, () {
        final notice = _queued(title, body);
        expect(notice.text.length, lessThanOrEqualTo(60));
        expect(
          notice.text,
          isNot(contains(RegExp(r'\d[\d,]*\s*원'))),
          reason: '금액은 남기지 않는다',
        );
        final parsed = PaymentParser.parse(notice)!;
        expect(parsed.amount, amount);
        expect(parsed.merchant, merchant);
        expect(parsed.isCancel, cancel);
        expect(PaymentParser.keywordCategory(parsed.merchant), category);
      });
    }

    test('입금(받은 돈)은 지출로 적지 않는다', () {
      final notice = _queued('카카오뱅크', '이체 입금 50,000원 홍*동 잔액 1,050,000원');
      expect(PaymentParser.parse(notice), isNull);
    });

    test('(광고) 알림은 결제 낱말이 있어도 적지 않는다', () {
      final notice = _queued('신한카드', '(광고) 스타벅스 3,000원 할인 쿠폰을 지금 사용해 보세요');
      expect(PaymentParser.parse(notice), isNull);
    });

    test('환불은 취소로 본다(입금이라고 말해도)', () {
      final notice = _queued('쿠팡', '결제하신 12,900원이 환불되어 카드로 입금될 예정이에요');
      final parsed = PaymentParser.parse(notice)!;
      expect(parsed.isCancel, isTrue);
      expect(parsed.amount, 12900);
    });
  });

  group('가게 이름', () {
    test('카드사·결제 낱말만 있으면 가게 이름이 없다', () {
      expect(PaymentParser.merchant('카카오페이|결제 완료'), isNull);
      expect(PaymentParser.merchant('[Web발신] KB국민카드승인 홍*동님 일시불'), isNull);
    });

    test('사람 이름(…님)과 한 글자 조각은 버리고 장소 조사를 뗀다', () {
      expect(PaymentParser.merchant('김철수님에게 이체했어요'), isNull);
      expect(PaymentParser.merchant('(주)스타벅스코리아에서 결제'), '스타벅스코리아');
    });

    test('길면 30자에서 자른다', () {
      final long = '가' * 40;
      expect(PaymentParser.merchant('$long 결제'), '가' * 30);
    });
  });

  group('큐 한 줄', () {
    test('네이티브가 쓴 JSON 을 읽는다', () {
      final line = jsonEncode({
        'amount': 4500,
        'text': '카카오페이|결제 완료 · 스타벅스',
        'pkg': 'com.kakaopay.app',
        'postedAt': _at.millisecondsSinceEpoch,
        'cancel': false,
      });
      final notice = PaymentNotice.fromLine(line)!;
      expect(notice.amount, 4500);
      expect(notice.pkg, 'com.kakaopay.app');
      expect(notice.postedAt, _at);
      expect(notice.cancel, isFalse);
    });

    test('깨진 줄·금액 없는 줄·시각 없는 줄은 버린다', () {
      expect(PaymentNotice.fromLine('{"amount": 4500'), isNull);
      expect(PaymentNotice.fromLine(''), isNull);
      expect(
        PaymentNotice.fromLine(jsonEncode({'amount': 0, 'postedAt': 1})),
        isNull,
      );
      expect(PaymentNotice.fromLine(jsonEncode({'amount': 4500})), isNull);
    });
  });

  group('같은 결제의 열쇠', () {
    ParsedPayment parsed(String text, DateTime at, {bool cancel = false}) =>
        PaymentParser.parse(
          PaymentNotice(
            amount: 4500,
            text: text,
            pkg: 'p',
            postedAt: at,
            cancel: cancel,
          ),
        )!;

    test('금액·분·가게가 같으면 문구가 달라도 같은 결제다', () {
      final a = parsed('카카오페이|결제 완료 · 스타벅스', _at);
      final b = parsed('스타벅스 결제했어요', _at.add(const Duration(seconds: 20)));
      expect(a.dedupeKey, b.dedupeKey);
      final later = parsed('스타벅스 결제', _at.add(const Duration(minutes: 1)));
      expect(later.dedupeKey, isNot(a.dedupeKey));
    });

    test('같은 분에 온 취소는 승인과 다른 열쇠다', () {
      final approval = parsed('스타벅스 승인', _at);
      final cancel = parsed('스타벅스 승인취소', _at, cancel: true);
      expect(cancel.dedupeKey, isNot(approval.dedupeKey));
    });
  });

  test('상호 목록의 분류는 모두 간편 입력의 지출 분류 이름이다', () {
    final names = {for (final c in expenseCatalog) c.name};
    for (final merchant in const [
      '배달의민족',
      '카카오T',
      '맥도날드',
      '빽다방',
      '파리바게뜨',
      '미니스톱',
      '코스트코',
      '11번가',
      '올리브영',
      '다이소',
      '관리비',
      '멜론',
      '메가박스',
    ]) {
      final category = PaymentParser.keywordCategory(merchant);
      expect(category, isNotNull, reason: merchant);
      expect(names, contains(category), reason: merchant);
    }
  });
}
