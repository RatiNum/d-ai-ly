import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart' show MethodChannel, PlatformException;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../platform/platform_caps.dart';
import 'image_pixels.dart';
import 'ocr_box.dart';
import 'ocr_word_merge.dart';
import 'web_ocr.dart';

/// 일정 사진 캡처 결과. [pixels] 는 앱이 사진을 디코드하지 못하면 null 이다.
typedef ScheduleCapture = ({
  List<OcrBox> boxes,
  RgbaPixels? pixels,
  String text,
});

/// 사진의 생김새 — 웹 빌드의 글자 인식만 이 값으로 전처리를 고른다(기기 OCR 은 같다).
enum OcrLayout {
  /// 시간표·포스터.
  schedule,

  /// 메신저 대화 스크린샷.
  chat,
}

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

  /// Windows 에 한국어 OCR 언어 팩이 없을 때 러너가 돌려주는 오류인가
  /// (windows/runner/daily_channels.cpp 의 OCR_LANGUAGE_MISSING). 화면은 이때
  /// '인식 실패' 대신 언어 팩을 추가하는 방법을 알린다.
  static bool isLanguagePackMissing(Object error) =>
      error is PlatformException && error.code == 'OCR_LANGUAGE_MISSING';

  /// 일정 사진용(시간표·포스터) — 글자 상자, 픽셀, 줄 텍스트를 함께 돌려준다.
  ///
  /// 시간표는 텍스트만으로는 요일·시각이 사라지므로 격자 해석기가 좌표를 쓰고, 칸의
  /// 끝 시각은 사진 색으로 읽는다. 격자가 아니면 호출부가 [text] 를 서버로 보낸다.
  /// 사진을 고르지 않으면 null. 이미지는 기기 밖으로 나가지 않는다.
  Future<ScheduleCapture?> captureSchedulePhoto({ImageSource? source}) async {
    final effective =
        source ??
        (PlatformCaps.ocrUsesCamera ? ImageSource.camera : ImageSource.gallery);
    final picked = await _picker.pickImage(source: effective);
    if (picked == null) return null;
    try {
      return await readSchedulePhoto(
        picked.path,
        nativeChannel: PlatformCaps.nativeOcrChannel,
      );
    } finally {
      if (effective == ImageSource.camera) {
        try {
          await File(picked.path).delete();
        } catch (_) {}
      }
    }
  }

  /// 사진 파일 → 글자 상자·픽셀·줄 텍스트. 상자 좌표는 디코드한 픽셀 좌표로 맞춘다
  /// (Vision·WinRT 는 0~1 정규화, ML Kit 은 원본 픽셀).
  ///
  /// 앱(dart:ui)이 풀지 못하는 형식이어도 실패로 끝내지 않는다. 맥의 파일 선택기는
  /// 사진 앱에서 내보낸 HEIC 를 변환 없이 원본 경로로 주고(public.image), Windows
  /// 선택기는 TIFF 를 허용하는데, 둘 다 OS OCR 은 읽는다. 그때는 픽셀 없이 상자만
  /// 돌려준다 — 시간표면 끝 시각만 비고, 포스터면 텍스트가 서버로 간다.
  @visibleForTesting
  Future<ScheduleCapture> readSchedulePhoto(
    String path, {
    required bool nativeChannel,
    OcrLayout layout = OcrLayout.schedule,
  }) async {
    ({RgbaPixels pixels, double scale, int originalWidth, int originalHeight})?
    decoded;
    // XFile 은 기기에서는 파일을, 웹에서는 사진 선택기가 준 blob 주소를 읽는다.
    final bytes = await XFile(path).readAsBytes();
    try {
      decoded = await decodeRgba(bytes);
    } catch (e) {
      debugPrint('schedule photo: no pixels ($e)');
    }
    final px = decoded?.pixels;
    List<OcrBox> boxes;
    if (PlatformCaps.isWeb) {
      // 웹: 브라우저 안 Tesseract — 음절 단위 낱말을 상자로 묶어 원본 → 디코드 좌표로.
      final r = await webOcr(
        bytes,
        layout == OcrLayout.chat ? WebOcrMode.chat : WebOcrMode.schedule,
      );
      // 대화 말풍선 안의 띄어쓰기는 글자 높이의 0.8배까지 벌어진다('까비 아깝승') — 0.6 이면
      // 한 말풍선이 둘로 쪼개져 반쪽이 상대 말이 된다. 말풍선과 보낸 시각은 그보다 멀다.
      final joinGap = layout == OcrLayout.chat ? 1.0 : 0.6;
      boxes = scaleBoxes(
        mergeOcrWords(r.words, joinGap: joinGap),
        decoded?.scale ?? 1,
      );
      final text = r.text.trim();
      return (
        boxes: boxes,
        pixels: px,
        text: text.isEmpty ? linesText(boxes) : text,
      );
    }
    if (nativeChannel) {
      final raw = await _visionChannel.invokeListMethod<Map<dynamic, dynamic>>(
        'recognizeBoxes',
        path,
      );
      final normalized = [for (final m in raw ?? const []) OcrBox.fromMap(m)];
      boxes = px == null
          ? normalized
          : scaleBoxes(normalized, px.width.toDouble(), px.height.toDouble());
    } else {
      final recognizer = TextRecognizer(script: TextRecognitionScript.korean);
      try {
        final result = await recognizer.processImage(
          InputImage.fromFilePath(path),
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
        ], decoded?.scale ?? 1);
      } finally {
        await recognizer.close();
      }
    }
    return (boxes: boxes, pixels: px, text: linesText(boxes));
  }

  /// 이미 있는 사진 파일(다른 앱에서 공유받은 사진) → 일정 사진 캡처. 카메라·파일 선택
  /// 없이 [captureSchedulePhoto] 와 같은 결과를 낸다. 파일은 부른 쪽이 지운다.
  Future<ScheduleCapture> readScheduleFile(
    String path, {
    OcrLayout layout = OcrLayout.schedule,
  }) => readSchedulePhoto(
    path,
    nativeChannel: PlatformCaps.nativeOcrChannel,
    layout: layout,
  );

  /// 이미 있는 사진 파일(다른 앱에서 공유받은 사진) → 영수증 글자. 파일은 부른 쪽이 지운다.
  Future<String?> recognizeFile(String path) => _recognize(path);

  Future<String?> _recognize(String path) async {
    if (PlatformCaps.isWeb) {
      final r = await webOcr(await XFile(path).readAsBytes(), WebOcrMode.text);
      return r.text;
    }
    if (PlatformCaps.nativeOcrChannel) {
      return _visionChannel.invokeMethod<String>('recognize', path);
    }
    final recognizer = TextRecognizer(script: TextRecognitionScript.korean);
    try {
      final result = await recognizer.processImage(
        InputImage.fromFilePath(path),
      );
      return result.text;
    } finally {
      await recognizer.close();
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
      return await _recognize(picked.path);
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
