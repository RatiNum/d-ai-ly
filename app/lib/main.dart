import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/services/background_worker.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  // 매일 넛지 점검 백그라운드 작업 등록(미지원 플랫폼은 내부에서 무시).
  registerDailyNudgeWorker();
  runApp(const ProviderScope(child: DailyApp()));
}
