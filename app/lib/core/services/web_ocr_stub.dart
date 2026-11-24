import 'dart:typed_data';

/// 웹이 아닌 빌드 — 기기 OCR(ML Kit·Vision·WinRT)을 쓰므로 부를 일이 없다.
Future<String> webOcrRaw(Uint8List bytes, String mode) =>
    throw UnsupportedError('web OCR is only available in the web build');

/// 웹이 아닌 빌드에서는 할 일이 없다.
void webDownload(String url, String name) {}
