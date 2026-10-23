package com.ratinum.daily_app

import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth(생체인증)가 FragmentActivity 를 요구한다.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // ── 결제 알림 자동 기록: 'daily/payments'(PaymentNotificationListener.kt) ──
        PaymentChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
        // ── 결제 알림 자동 기록 끝 ──
        // 앱 잠금이 켜진 동안 스크린샷·최근 앱 미리보기로 내용이 새는 것을 막는다.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "daily/secure")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "setSecure" -> {
                        val secure = call.arguments as? Boolean ?: false
                        if (secure) {
                            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        } else {
                            window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                        }
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
