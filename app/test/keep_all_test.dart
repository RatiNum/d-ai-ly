// 한글 어절 단위 줄바꿈 — 단어 결합자가 실제로 Flutter 줄바꿈을 막는지 본다.
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// [text] 를 [width] 에 그렸을 때 각 줄(보이는 글자만, 결합자 제외).
List<String> _lines(String text, double width) {
  final p = TextPainter(
    text: TextSpan(text: text, style: const TextStyle(fontSize: 10)),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width);
  final out = <String>[];
  var offset = 0;
  while (offset < text.length) {
    final range = p.getLineBoundary(TextPosition(offset: offset));
    out.add(
      text.substring(range.start, range.end).replaceAll('\u2060', '').trim(),
    );
    if (range.end <= offset) break;
    offset = range.end;
  }
  p.dispose();
  return out;
}

void main() {
  test('띄어쓰기가 아닌 글자 사이에만 결합자를 넣는다', () {
    expect(keepAll('기기 간'), '기\u2060기 간');
    expect(keepAll('동기화.'), '동\u2060기\u2060화\u2060.');
    expect(keepAll(''), '');
    expect(keepAll('a'), 'a');
  });

  test('줄 끝에서 어절 가운데를 자르지 않는다', () {
    const s = '기기 간 동기화를 쓸 수 있어요';
    // 테스트 글꼴은 글자 하나가 10px — 70px 이면 '기기 간 동기'에서 잘리던 폭.
    final plain = _lines(s, 70);
    final kept = _lines(keepAll(s), 70);
    expect(
      plain.any((l) => l.endsWith('동') || l.endsWith('동기')),
      isTrue,
      reason: '결합자 없이는 어절 가운데서 끊긴다(전제 확인): $plain',
    );
    for (final l in kept) {
      for (final word in l.split(' ')) {
        expect(s.split(' '), contains(word), reason: '잘린 어절: $kept');
      }
    }
  });

  test('이모지는 보이는 글자 단위로 — 이체자 선택자·ZWJ·피부색이 쪼개지지 않는다', () {
    for (final e in ['❤️', '👨‍👩‍👧', '👍🏽', '🇰🇷']) {
      final out = keepAll('좋아요$e 고마워요');
      // 이모지 한 글자 안에는 결합자가 없다.
      expect(out, contains(e), reason: e);
    }
    expect(keepAll('❤️❤️'), '❤️\u2060❤️');
  });

  test('두 번 적용해도 같다', () {
    const s = '기기 간 동기화를 쓸 수 있어요';
    expect(keepAll(keepAll(s)), keepAll(s));
  });
}
