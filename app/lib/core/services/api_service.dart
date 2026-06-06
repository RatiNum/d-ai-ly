import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../network/dio_factory.dart';

/// /parse 호출 클라이언트 (자연어 → Function Calling).
class ApiService {
  final Dio _dio;

  ApiService([Dio? dio]) : _dio = dio ?? buildDio();

  Future<Map<String, dynamic>> parse({
    required String text,
    String contextTab = 'home',
    String mode = 'coach',
    bool offline = false,
  }) async {
    final res = await _dio.post(
      ApiConstants.parse,
      data: {
        'text': text,
        'context_tab': contextTab,
        'mode': mode,
        'offline': offline,
      },
    );
    return res.data as Map<String, dynamic>;
  }
}
