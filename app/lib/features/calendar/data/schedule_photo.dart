/// 일정 사진 한 장 → 저장 후보 목록. 시간표 격자면 기기에서 해석하고, 아니면 텍스트만
/// 서버로 보내 일정 여러 건을 받는다(제안서 FR-20, 설계보고서 2학기 기능 A).
///
/// 화면은 이 계획([SchedulePhotoPlan])의 표시 문구만 보고 고른 번호를 돌려준다.
/// 함수 호출 인자를 해석하는 일은 여기서 끝낸다(화면 계층은 인자를 열지 않는다).
library;

import '../../../core/services/korean_datetime.dart';
import 'timetable_grid.dart';

enum SchedulePhotoSource { grid, server, none }

/// 미리보기 한 줄.
class SchedulePreviewItem {
  const SchedulePreviewItem({
    required this.title,
    required this.weekday,
    this.date,
    this.start,
    this.end,
    this.detail,
  });

  final String title;

  /// 시간표 수업이면 요일(월=1), 날짜 일정이면 null.
  final int? weekday;

  /// 날짜 일정의 YYYY-MM-DD.
  final String? date;
  final String? start;
  final String? end;
  final String? detail;
}

class SchedulePhotoPlan {
  const SchedulePhotoPlan({
    required this.source,
    this.items = const [],
    this.calls = const [],
    this.untimed = const [],
    this.message,
  });

  final SchedulePhotoSource source;

  /// [items] 와 [calls] 는 같은 순서·같은 길이 — 고른 번호로 호출을 꺼낸다.
  final List<SchedulePreviewItem> items;
  final List<Map<String, dynamic>> calls;

  /// 시간표 바닥 아래의 시간 없는 수업(저장하지 않고 알리기만).
  final List<String> untimed;

  /// 서버가 준 안내 문구(일정이 없을 때 등).
  final String? message;

  List<Map<String, dynamic>> pick(Iterable<int> indexes) => [
    for (final i in indexes) calls[i],
  ];
}

/// 서버 응답(/ocr/parse_schedule) 호출 → 계획. add_calendar 만, 제목·날짜가 있는 것만.
/// 연도는 사진 문구에 없으면 오늘에 가장 가까운 해로 바로잡는다.
SchedulePhotoPlan planFromServer(
  Map<String, dynamic> response,
  String text, {
  DateTime? now,
}) {
  final items = <SchedulePreviewItem>[];
  final calls = <Map<String, dynamic>>[];
  for (final raw in (response['functions_called'] as List?) ?? const []) {
    final call = Map<String, dynamic>.from(raw as Map);
    if (call['name'] != 'add_calendar') continue;
    final args = Map<String, dynamic>.from(
      call['arguments'] as Map? ?? const {},
    );
    final title = (args['title'] as String?)?.trim() ?? '';
    final date = args['date'] as String?;
    if (title.isEmpty || date == null) continue;
    args['date'] = sanitizeYear(date, text, now: now);
    final time = args['time'] is String ? args['time'] as String : null;
    items.add(
      SchedulePreviewItem(
        title: title,
        weekday: null,
        date: args['date'] as String,
        start: time,
      ),
    );
    calls.add({'name': 'add_calendar', 'arguments': args});
  }
  return SchedulePhotoPlan(
    source: items.isEmpty
        ? SchedulePhotoSource.none
        : SchedulePhotoSource.server,
    items: items,
    calls: calls,
    message: response['message'] as String?,
  );
}

/// 캡처 결과 → 계획. 격자면 기기에서 끝내고, 아니면 [serverParse] 로 텍스트를 보낸다.
Future<SchedulePhotoPlan> planSchedulePhoto({
  required List<OcrBox> boxes,
  required String text,
  RgbaPixels? pixels,
  required Future<Map<String, dynamic>> Function(String text) serverParse,
  DateTime? now,
}) async {
  final grid = parseTimetable(
    boxes,
    cellBottom: pixels == null ? null : cellBottomFrom(pixels),
  );
  if (grid.isGrid && grid.entries.isNotEmpty) {
    return SchedulePhotoPlan(
      source: SchedulePhotoSource.grid,
      items: [
        for (final e in grid.entries)
          SchedulePreviewItem(
            title: e.title,
            weekday: e.weekday,
            start: e.start,
            end: e.end,
            detail: e.detail,
          ),
      ],
      calls: timetableToCalls(grid.entries, now: now),
      untimed: grid.untimed,
    );
  }
  if (text.trim().isEmpty) {
    return const SchedulePhotoPlan(source: SchedulePhotoSource.none);
  }
  final response = await serverParse(text);
  if (response['success'] != true) {
    return SchedulePhotoPlan(
      source: SchedulePhotoSource.none,
      message: response['message'] as String?,
    );
  }
  return planFromServer(response, text, now: now);
}
