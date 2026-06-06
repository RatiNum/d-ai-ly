import 'package:dio/dio.dart';

import '../constants/api_constants.dart';
import '../network/dio_factory.dart';

/// /ocr/parse 호출(영수증 텍스트 → 지출/수입 function call).
class OcrApiService {
  final Dio _dio;

  OcrApiService([Dio? dio]) : _dio = dio ?? buildDio();

  Future<Map<String, dynamic>> parseReceipt(String text) async {
    final res = await _dio.post(ApiConstants.ocrParse, data: {'text': text});
    return res.data as Map<String, dynamic>;
  }
}
