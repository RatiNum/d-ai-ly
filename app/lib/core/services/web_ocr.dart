import 'dart:convert';
import 'dart:typed_data';

import 'ocr_word_merge.dart';
import 'web_ocr_stub.dart' if (dart.library.js_interop) 'web_ocr_web.dart';

export 'web_ocr_stub.dart'
    if (dart.library.js_interop) 'web_ocr_web.dart'
    show webDownload;

/// 웹 빌드의 사진 글자 인식 모드(web/ocr/daily_ocr.js 의 mode 와 같은 이름).
enum WebOcrMode {
  /// 영수증 — 흑백 + 한 덩어리 글.
  text,

  /// 시간표·포스터 — 위와 같고 요일 머리글을 따로 다시 읽어 보탠다.
  schedule,

  /// 대화 스크린샷 — 말풍선·바탕색을 지우는 낮은 문턱 + 열 단위 읽기.
  chat,
}

/// 브라우저 안 Tesseract 결과. 좌표는 원본 사진 픽셀.
class WebOcrResult {
  const WebOcrResult({
    required this.text,
    required this.words,
    required this.width,
    required this.height,
  });

  final String text;
  final List<OcrWord> words;
  final int width;
  final int height;

  factory WebOcrResult.fromJson(Map<String, dynamic> j) => WebOcrResult(
    text: '${j['text'] ?? ''}',
    words: [
      for (final w in (j['words'] as List? ?? const []))
        OcrWord.fromMap(w as Map),
    ],
    width: (j['width'] as num?)?.toInt() ?? 0,
    height: (j['height'] as num?)?.toInt() ?? 0,
  );
}

/// 사진 바이트를 브라우저 안에서 읽는다. 웹이 아닌 빌드에서는 부르지 않는다(UnsupportedError).
/// 사진은 서버로 보내지 않는다.
Future<WebOcrResult> webOcr(Uint8List bytes, WebOcrMode mode) async {
  final raw = await webOcrRaw(bytes, mode.name);
  return WebOcrResult.fromJson(jsonDecode(raw) as Map<String, dynamic>);
}
