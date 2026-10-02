import 'dart:io';

import 'package:flutter/services.dart' show MethodChannel;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../platform/platform_caps.dart';
import 'image_pixels.dart';
import 'ocr_box.dart';

/// 영수증 이미지 → 온디바이스 텍스트 추출. 이미지는 처리 직후 삭제(프라이버시).
///
/// 인식 엔진은 OS 별로 다르지만 계약은 하나다(이미지 경로 → 줄바꿈 텍스트):
///   · Android/iOS — ML Kit 한국어 인식기
///   · macOS — Apple Vision(`VNRecognizeTextRequest`, ko-KR·en-US). ML Kit 이
///     macOS 를 지원하지 않아 AppDelegate 의 `daily/vision_ocr` 채널로 대체한다.
///     카메라도 없으므로 입력은 파일 선택 대화상자(image_picker → file_selector).
///   · Windows — Windows.Media.Ocr(한국어 언어팩). 같은 채널 이름·계약으로
///     runner C++(daily_channels.cpp)가 처리한다.
/// 어느 쪽이든 결과 텍스트는 같은 `/ocr/parse` 로 가므로 뒤 단계는 차이를 모른다.
class OcrCaptureService {
  final ImagePicker _picker = ImagePicker();

  static const _visionChannel = MethodChannel('daily/vision_ocr');

  /// 일정 사진용(시간표·포스터) — 글자 상자, 픽셀, 줄 텍스트를 함께 돌려준다.
  ///
  /// 시간표는 텍스트만으로는 요일·시각이 사라지므로 격자 해석기가 좌표를 쓰고, 칸의
  /// 끝 시각은 사진 색으로 읽는다. 상자 좌표는 디코드한 픽셀([pixels]) 좌표로 맞춘다
  /// (Vision 은 0~1 정규화, ML Kit 은 원본 픽셀). 격자가 아니면 호출부가 [text] 를
  /// 서버로 보낸다. 사진을 고르지 않으면 null. 이미지는 기기 밖으로 나가지 않는다.
  Future<({List<OcrBox> boxes, RgbaPixels pixels, String text})?>
  captureSchedulePhoto({ImageSource? source}) async {
    final effective =
        source ??
        (PlatformCaps.ocrUsesCamera ? ImageSource.camera : ImageSource.gallery);
    final picked = await _picker.pickImage(source: effective);
    if (picked == null) return null;
    try {
      final decoded = await decodeRgba(await File(picked.path).readAsBytes());
      final px = decoded.pixels;
      List<OcrBox> boxes;
      if (PlatformCaps.nativeOcrChannel) {
        final raw = await _visionChannel
            .invokeListMethod<Map<dynamic, dynamic>>(
              'recognizeBoxes',
              picked.path,
            );
        boxes = scaleBoxes(
          [for (final m in raw ?? const []) OcrBox.fromMap(m)],
          px.width.toDouble(),
          px.height.toDouble(),
        );
      } else {
        final recognizer = TextRecognizer(script: TextRecognitionScript.korean);
        try {
          final result = await recognizer.processImage(
            InputImage.fromFilePath(picked.path),
          );
          boxes = scaleBoxes([
            for (final block in result.blocks)
              for (final line in block.lines)
                OcrBox(
                  line.text,
                  line.boundingBox.left,
                  line.boundingBox.top,
                  line.boundingBox.width,
                  line.boundingBox.height,
                ),
          ], decoded.scale);
        } finally {
          await recognizer.close();
        }
      }
      return (boxes: boxes, pixels: px, text: linesText(boxes));
    } finally {
      if (effective == ImageSource.camera) {
        try {
          await File(picked.path).delete();
        } catch (_) {}
      }
    }
  }

  Future<String?> captureAndRecognize({ImageSource? source}) async {
    // 데스크톱은 카메라 소스를 지원하지 않는다(image_picker_macos 가 StateError).
    final effective =
        source ??
        (PlatformCaps.ocrUsesCamera ? ImageSource.camera : ImageSource.gallery);
    final picked = await _picker.pickImage(source: effective);
    if (picked == null) return null;

    try {
      if (PlatformCaps.nativeOcrChannel) {
        return await _visionChannel.invokeMethod<String>(
          'recognize',
          picked.path,
        );
      }
      final recognizer = TextRecognizer(script: TextRecognitionScript.korean);
      try {
        final input = InputImage.fromFilePath(picked.path);
        final result = await recognizer.processImage(input);
        return result.text;
      } finally {
        await recognizer.close();
      }
    } finally {
      // 처리 직후 이미지 즉시 삭제 — 카메라 촬영본은 임시 파일이라 지운다.
      // 사용자가 고른 원본 파일(데스크톱 갤러리 경로)은 우리 것이 아니므로
      // 건드리지 않는다: image_picker 는 데스크톱에서 원본 경로를 그대로 준다.
      if (effective == ImageSource.camera) {
        try {
          await File(picked.path).delete();
        } catch (_) {
          // 삭제 실패는 무시(임시 파일).
        }
      }
    }
  }
}
