import 'dart:js_interop';
import 'dart:typed_data';

@JS('dailyOcr.recognize')
external JSPromise<JSString> _recognize(JSUint8Array bytes, JSString mode);

@JS('dailyOcr.download')
external void _download(JSString url, JSString name);

/// web/ocr/daily_ocr.js 의 window.dailyOcr.recognize — 결과는 JSON 문자열.
Future<String> webOcrRaw(Uint8List bytes, String mode) async {
  final r = await _recognize(bytes.toJS, mode.toJS).toDart;
  return r.toDart;
}

/// 페이지 기준 상대 주소의 파일을 내려받게 한다(사용자 테스트의 예시 사진).
void webDownload(String url, String name) => _download(url.toJS, name.toJS);
