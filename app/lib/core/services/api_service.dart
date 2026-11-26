import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../network/dio_factory.dart';
import '../utils/date_keys.dart';
import '../../features/input/data/user_notes.dart';

/// /parse 호출 클라이언트 (자연어 → Function Calling).
class ApiService {
  final Dio _dio;

  ApiService([Dio? dio]) : _dio = dio ?? sharedDio;

  /// /parse 는 사용자가 스피너를 보며 기다리는 대화형 경로라 공용 20초보다 짧게 끊는다.
  /// 실측 p95 가 836ms · Railway 콜드 1회가 약 2.6초라 8초면 정상 응답을 자르지 않고,
  /// 백엔드가 죽었을 때 온디바이스 폴백으로 넘어가는 시간을 벌어 준다.
  /// (connectTimeout 은 Dio 가 BaseOptions 에서만 받으므로 공용값 10초를 그대로 쓴다.)
  static const parseTimeout = Duration(seconds: 8);

  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
    String? today,
  }) async {
    final notes = await UserNotes.texts();
    final res = await _dio.post(
      ApiConstants.parse,
      data: {
        'text': text,
        'context_tab': contextTab,
        'mode': mode,
        'offline': offline,
        // 상대 날짜의 기준은 기기의 오늘이다 — 서버는 UTC 라 한국 아침엔 어제다.
        'today': today ?? todayYmd(),
        // '30분 뒤에 알람' 같은 상대 시각의 기준. 서버 시계(UTC)로는 계산할 수 없다.
        'now': nowHhmm(),
        // 사용자가 알려 준 자기 습관·규칙 — 문장에 없는 값을 채울 때 참고한다(11-26).
        if (notes.isNotEmpty) 'user_notes': notes,
      },
      options: Options(sendTimeout: parseTimeout, receiveTimeout: parseTimeout),
    );
    return res.data as Map<String, dynamic>;
  }

  /// 방금 저장한 [original] 문장의 해석을 [note] 로 고친다(근거 보기의 '사실은 이래', 11-26).
  /// 서버는 고치기·지우기 함수만 열고 새 기록은 만들지 않는다 — 습관만 말했으면 아무 함수도
  /// 돌려주지 않는다. 결과 모양은 [parse] 와 같다.
  Future<Map<String, dynamic>> parseCorrection({
    required String note,
    required String original,
    String contextTab = 'home',
  }) async {
    final notes = await UserNotes.texts();
    final res = await _dio.post(
      ApiConstants.parse,
      data: {
        'text': note,
        'context_tab': contextTab,
        'mode': 'coach',
        'offline': false,
        'today': todayYmd(),
        'now': nowHhmm(),
        'correcting': original,
        if (notes.isNotEmpty) 'user_notes': notes,
      },
      options: Options(sendTimeout: parseTimeout, receiveTimeout: parseTimeout),
    );
    return res.data as Map<String, dynamic>;
  }
}
