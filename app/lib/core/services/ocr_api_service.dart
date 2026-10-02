import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../network/dio_factory.dart';
import '../utils/date_keys.dart';

/// /ocr/* 호출. 영수증 텍스트 → 지출/수입, 일정 사진 텍스트 → 일정 여러 건.
class OcrApiService {
  final Dio _dio;

  OcrApiService([Dio? dio]) : _dio = dio ?? buildDio();

  Future<Map<String, dynamic>> parseReceipt(String text) async {
    final res = await _dio.post(ApiConstants.ocrParse, data: {'text': text});
    return res.data as Map<String, dynamic>;
  }

  /// 격자가 아닌 일정 사진(포스터·공지)의 텍스트 → add_calendar 여러 건.
  Future<Map<String, dynamic>> parseSchedule(
    String text, {
    String? today,
  }) async {
    final res = await _dio.post(
      ApiConstants.ocrParseSchedule,
      data: {'text': text, 'today': today ?? todayYmd()},
    );
    return res.data as Map<String, dynamic>;
  }
}
