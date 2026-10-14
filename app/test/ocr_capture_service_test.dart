// 일정 사진 읽기 — 앱이 사진을 풀지 못해도(맥의 HEIC·Windows 의 TIFF) OS OCR 결과로
// 계속 간다. 네이티브 OCR 채널은 가짜, 디코드는 실제 dart:ui.
import 'dart:io';

import 'package:daily_app/core/services/ocr_capture_service.dart';
import 'package:daily_app/features/calendar/data/schedule_photo.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('daily/vision_ocr');

/// Vision 처럼 0~1 정규화 좌표(왼쪽 위 원점)의 상자 맵.
Map<String, Object> _box(String text, double x, double y, double w, double h) =>
    {'text': text, 'x': x, 'y': y, 'w': w, 'h': h};

void main() {
  late Directory dir;
  List<Map<String, Object>> recognized = const [];
  final requested = <String>[];

  setUp(() {
    dir = Directory.systemTemp.createTempSync('ocr_capture_test');
    requested.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
          expect(call.method, 'recognizeBoxes');
          requested.add(call.arguments as String);
          return recognized;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null);
    dir.deleteSync(recursive: true);
  });

  /// dart:ui 가 모르는 HEIC 머리(ftyp heic)만 있는 파일.
  File heic() => File('${dir.path}/IMG_0001.HEIC')
    ..writeAsBytesSync([
      0,
      0,
      0,
      24,
      ...'ftypheic'.codeUnits,
      0,
      0,
      0,
      0,
      ...'mif1heic'.codeUnits,
    ]);

  testWidgets('디코드할 수 없는 사진도 OS OCR 상자로 — 픽셀 없이 정규화 좌표 그대로', (tester) async {
    recognized = [
      _box('학술제', 0.1, 0.1, 0.3, 0.05),
      _box('10월 15일 오후 2시', 0.1, 0.2, 0.5, 0.05),
    ];
    final path = heic().path;
    final capture = (await tester.runAsync(
      () => OcrCaptureService().readSchedulePhoto(path, nativeChannel: true),
    ))!;
    expect(requested, [path]);
    expect(capture.pixels, isNull);
    expect(capture.boxes.map((b) => (b.text, b.left, b.top)), [
      ('학술제', 0.1, 0.1),
      ('10월 15일 오후 2시', 0.1, 0.2),
    ]);
    expect(capture.text, '학술제\n10월 15일 오후 2시');

    // 격자가 아니면 텍스트만 서버로 간다(실패로 끝나지 않는다).
    String? sent;
    final plan = await planSchedulePhoto(
      boxes: capture.boxes,
      text: capture.text,
      pixels: capture.pixels,
      serverParse: (t) async {
        sent = t;
        return {
          'success': true,
          'functions_called': [
            {
              'name': 'add_calendar',
              'arguments': {
                'title': '학술제',
                'date': '2026-10-15',
                'time': '14:00',
              },
            },
          ],
        };
      },
      now: DateTime(2026, 10, 7),
    );
    expect(sent, capture.text);
    expect(plan.source, SchedulePhotoSource.server);
    expect(plan.items.single.title, '학술제');
  });

  testWidgets('디코드할 수 없는 시간표 사진은 격자로 읽고 끝 시각만 비운다', (tester) async {
    // 열 중심 x = 0.2 + 0.15*i, 9시 눈금 y = 0.1, 1시간 = 0.08.
    recognized = [
      for (final (i, d) in ['월', '화', '수', '목', '금'].indexed)
        _box(d, 0.19 + 0.15 * i, 0.02, 0.02, 0.02),
      for (var k = 0; k < 6; k++)
        _box('${9 + k}', 0.03, 0.09 + 0.08 * k, 0.03, 0.02),
      _box('자료구조', 0.15, 0.1 + 0.08 + 0.005, 0.1, 0.02),
      _box('T0801', 0.15, 0.1 + 0.08 + 0.03, 0.06, 0.02),
    ];
    final path = heic().path;
    final capture = (await tester.runAsync(
      () => OcrCaptureService().readSchedulePhoto(path, nativeChannel: true),
    ))!;
    final plan = await planSchedulePhoto(
      boxes: capture.boxes,
      text: capture.text,
      pixels: capture.pixels,
      serverParse: (_) async => fail('격자는 서버로 보내지 않는다'),
      now: DateTime(2026, 10, 7),
    );
    expect(plan.source, SchedulePhotoSource.grid);
    final item = plan.items.single;
    expect(
      '${item.weekday} ${item.start} ${item.end} ${item.title}',
      '1 10:00 null 자료구조',
    );
  });

  testWidgets('디코드되는 사진은 상자를 픽셀 좌표로 맞추고 픽셀도 준다', (tester) async {
    recognized = [_box('월', 0.5, 0.25, 0.1, 0.02)];
    final capture = (await tester.runAsync(
      () => OcrCaptureService().readSchedulePhoto(
        '../docs/experiments/fixtures/timetable_grid_sample.jpg',
        nativeChannel: true,
      ),
    ))!;
    final px = capture.pixels!;
    expect(px.height, 1600, reason: '긴 변 1600 으로 줄여 디코드');
    final b = capture.boxes.single;
    expect(b.left, closeTo(0.5 * px.width, 1e-9));
    expect(b.top, closeTo(0.25 * px.height, 1e-9));
  });

  test('Windows 한국어 OCR 언어 팩 없음 오류를 알아본다', () {
    expect(
      OcrCaptureService.isLanguagePackMissing(
        PlatformException(code: 'OCR_LANGUAGE_MISSING'),
      ),
      isTrue,
    );
    expect(
      OcrCaptureService.isLanguagePackMissing(
        PlatformException(code: 'OCR_FAILED'),
      ),
      isFalse,
    );
    expect(OcrCaptureService.isLanguagePackMissing(Exception('x')), isFalse);
  });
}
