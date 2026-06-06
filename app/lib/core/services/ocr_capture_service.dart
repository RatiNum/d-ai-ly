import 'dart:io';

import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

/// 영수증 이미지 → 온디바이스 텍스트 추출. 이미지는 처리 직후 삭제(프라이버시).
class OcrCaptureService {
  final ImagePicker _picker = ImagePicker();

  Future<String?> captureAndRecognize({
    ImageSource source = ImageSource.camera,
  }) async {
    final picked = await _picker.pickImage(source: source);
    if (picked == null) return null;

    final recognizer = TextRecognizer(script: TextRecognitionScript.korean);
    try {
      final input = InputImage.fromFilePath(picked.path);
      final result = await recognizer.processImage(input);
      return result.text;
    } finally {
      await recognizer.close();
      // 처리 직후 이미지 즉시 삭제.
      try {
        await File(picked.path).delete();
      } catch (_) {
        // 삭제 실패는 무시(임시 파일).
      }
    }
  }
}
