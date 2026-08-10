import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../network/dio_factory.dart';

class NudgeApiService {
  final Dio _dio;

  NudgeApiService([Dio? dio]) : _dio = dio ?? buildDio();

  /// 이탈 목표 선별(순수 로직). goals: [{goal_id,title,frequency,days_inactive}]
  Future<List<Map<String, dynamic>>> check(
    List<Map<String, dynamic>> goals, {
    List<int> alreadyNudgedToday = const [],
  }) async {
    final res = await _dio.post(
      ApiConstants.nudgeCheck,
      data: {'goals': goals, 'already_nudged_today': alreadyNudgedToday},
    );
    final data = res.data as Map<String, dynamic>;
    return ((data['deviating'] as List?) ?? const [])
        .cast<Map<String, dynamic>>();
  }

  /// 넛지 문구 생성. 실패 시 null.
  Future<String?> generate({
    required String title,
    String type = 'project',
    int daysInactive = 0,
    String? frequency,
    double? progress,
    String? deadline,
  }) async {
    final res = await _dio.post(
      ApiConstants.nudgeGenerate,
      data: {
        'title': title,
        'type': type,
        'days_inactive': daysInactive,
        'frequency': frequency,
        'progress': progress,
        'deadline': deadline,
      },
    );
    final data = res.data as Map<String, dynamic>;
    return data['success'] == true ? data['message'] as String? : null;
  }
}
