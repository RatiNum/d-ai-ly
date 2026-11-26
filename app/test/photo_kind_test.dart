// 사진 버튼 하나가 영수증·일정 사진·대화 스크린샷을 가려 읽는다(2026-11-26).
// 실제 사진 13장을 웹 OCR(schedule 모드)로 읽은 결과와 실제 대화 캡처 3장(기기 OCR 줄,
// 웹 대화 모드 낱말)으로 가늠이 맞는지 본다.
import 'dart:convert';
import 'dart:io';

import 'package:daily_app/core/services/ocr_box.dart';
import 'package:daily_app/core/services/ocr_word_merge.dart';
import 'package:daily_app/features/photo/photo_reader.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> _json(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

PhotoKind _kind(String name) =>
    PhotoKind.values.firstWhere((k) => k.name == name);

void main() {
  group('웹 OCR 로 읽은 실제 사진 13장', () {
    final fixture = _json(
      '../docs/experiments/photo/kind_tesseract_2026-11-26.json',
    );
    for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
      final file = (c['file'] as String).split('/').last;
      test('$file → ${c['kind']}', () {
        final words = [
          for (final m in c['words'] as List) OcrWord.fromMap(m as Map),
        ];
        final boxes = mergeOcrWords(words);
        expect(
          guessPhotoKind(
            c['text'] as String,
            boxes: boxes,
            width: (c['width'] as num).toDouble(),
            height: (c['height'] as num).toDouble(),
          ),
          _kind(c['kind'] as String),
        );
      });
    }
  });

  group('실제 대화 캡처 3장(친구와의 대화, 이름은 가렸다)', () {
    final fixture = _json(
      '../docs/experiments/chat/screenshots/real_2026-11-25.json',
    );
    for (final c in (fixture['cases'] as List).cast<Map<String, dynamic>>()) {
      test('${c['name']} — 기기 OCR 줄', () {
        final boxes = [
          for (final m in c['lines'] as List)
            OcrBox(
              m['text'] as String,
              (m['left'] as num).toDouble(),
              (m['top'] as num).toDouble(),
              (m['width'] as num).toDouble(),
              (m['height'] as num).toDouble(),
            ),
        ];
        expect(
          guessPhotoKind(
            linesText(boxes),
            boxes: boxes,
            width: (c['width'] as num).toDouble(),
            height: (c['height'] as num).toDouble(),
          ),
          PhotoKind.chat,
        );
      });
    }
  });

  test('기기 OCR(Vision)로 읽은 시간표도 일정이다', () {
    final fixture = _json(
      '../docs/experiments/photo/timetable_vision_2026-10-02.json',
    );
    final boxes = [
      for (final m in fixture['boxes'] as List)
        OcrBox(
          m['text'] as String,
          (m['x'] as num).toDouble(),
          (m['y'] as num).toDouble(),
          (m['w'] as num).toDouble(),
          (m['h'] as num).toDouble(),
        ),
    ];
    expect(guessPhotoKind(linesText(boxes), boxes: boxes), PhotoKind.schedule);
  });

  group('글자만으로', () {
    test('시각을 쌍점으로 적은 포스터는 날짜가 있으면 일정이다', () {
      expect(
        guessPhotoKind('12월 3일 오후 2:00 개막\n12월 4일 오후 3:00 발표'),
        PhotoKind.schedule,
      );
    });

    test('쌍점을 놓친 보낸 시각(오후705)이 셋이면 대화다', () {
      expect(
        guessPhotoKind('2026년 11월 23일\n토요일 어때 오후705\n좋아 오후706\n콜 오후7708'),
        PhotoKind.chat,
      );
    });

    test('대화 속 결제 이야기는 영수증이 아니다', () {
      expect(
        guessPhotoKind('오늘 카드로 결제했어 18,000원\n오후 7:08\n보냈어\n오후 7:10'),
        PhotoKind.chat,
      );
    });

    test('영수증 낱말 하나뿐이면 영수증으로 정하지 않는다', () {
      expect(guessPhotoKind('참가비 무료 · 간식 5,000원 상당 제공'), isNull);
      expect(
        guessPhotoKind('참가비 무료 · 간식 5,000원 · 12월 3일 오후 2시'),
        PhotoKind.schedule,
      );
    });

    test('빈칸이 끼어 읽힌 영수증 낱말도 찾는다', () {
      expect(guessPhotoKind('합 계 5,600 원\n승 인 번호 5346'), PhotoKind.receipt);
    });

    test('아무 단서가 없으면 모른다(탭으로 정하거나 묻는다)', () {
      expect(guessPhotoKind('고양이 사진'), isNull);
      expect(guessPhotoKind(''), isNull);
    });
  });
}
