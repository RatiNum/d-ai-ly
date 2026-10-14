import 'package:daily_app/core/services/coach_api_service.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/goals/data/coach_repository.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// 네트워크 없이 /coach/decompose 요청 본문을 가로챈다.
Dio _capturingDio(List<Map<String, dynamic>> sent) {
  final dio = Dio(BaseOptions(baseUrl: 'http://localhost'));
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        sent.add(Map<String, dynamic>.from(options.data as Map));
        handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: {'success': true, 'total_weeks': 1, 'tasks': []},
          ),
        );
      },
    ),
  );
  return dio;
}

void main() {
  test('목표 분해 요청은 기기의 오늘을 시작일로 보낸다(서버 UTC 날짜에 기대지 않는다)', () async {
    final sent = <Map<String, dynamic>>[];
    final repo = CoachRepository(api: CoachApiService(_capturingDio(sent)));

    final result = await repo.decomposePlan(title: '정보처리기사', type: 'project');

    expect(result.success, isTrue);
    expect(sent.single['start_date'], todayYmd());
  });
}
