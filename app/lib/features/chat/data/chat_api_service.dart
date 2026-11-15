import 'package:dio/dio.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/network/dio_factory.dart';
import '../../../core/utils/date_keys.dart';
import 'chat_transcript.dart';

/// /chat/parse — 복원한 대화(이름 대신 꼬리표) → chat_event / chat_money 후보.
class ChatApiService {
  ChatApiService([Dio? dio]) : _dio = dio ?? sharedDio;

  final Dio _dio;

  Future<Map<String, dynamic>> parse(ChatTranscript t, {String? today}) async {
    final res = await _dio.post(
      ApiConstants.chatParse,
      data: t.toRequest(today: today ?? todayYmd()),
    );
    return res.data as Map<String, dynamic>;
  }
}
