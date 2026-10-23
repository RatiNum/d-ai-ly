package com.ratinum.daily_app

import android.content.ContentResolver
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.io.FileOutputStream

// local_auth(생체인증)가 FragmentActivity 를 요구한다.
class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // ── 결제 알림 자동 기록: 'daily/payments'(PaymentNotificationListener.kt) ──
        PaymentChannel.register(this, flutterEngine.dartExecutor.binaryMessenger)
        // ── 결제 알림 자동 기록 끝 ──
        configureShareChannel(flutterEngine)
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

    // ── 공유 받기(daily/share) ───────────────────────────────────────
    // 다른 앱의 '공유 → D-AI-LY'(ACTION_SEND 글·사진)를 Dart(ShareReceiver)가 takeShared()
    // 로 꺼내 갈 때까지 들고 있다가, 꺼내 가면 비운다. 글은 메모리에만 두고 저장하지 않는다.

    private var sharedIntent: Intent? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // 화면을 다시 만든 경우(savedInstanceState 있음)는 이미 받은 공유다.
        if (savedInstanceState == null) keepShared(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        keepShared(intent)
    }

    private fun keepShared(intent: Intent?) {
        if (intent == null || intent.action != Intent.ACTION_SEND) return
        // 최근 앱 목록에서 다시 열면 처음 받은 공유가 또 온다 — 이미 받은 것이다.
        if ((intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY) != 0) return
        sharedIntent = intent
    }

    private fun configureShareChannel(flutterEngine: FlutterEngine) {
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "daily/share")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeShared" -> {
                        val shared = sharedIntent
                        sharedIntent = null
                        // 사진 복사는 파일 입출력이라 화면 스레드 밖에서 하고, 답은 화면 스레드로.
                        Thread {
                            val item = readShared(shared)
                            runOnUiThread { result.success(item) }
                        }.start()
                    }
                    else -> result.notImplemented()
                }
            }
    }

    // 글 → {text}, 사진 → {imagePath}(앱 캐시에 복사한 파일). 없거나 읽지 못하면 null.
    private fun readShared(intent: Intent?): Map<String, String>? {
        if (intent == null) return null
        val type = intent.type ?: ""
        if (type.startsWith("image/")) {
            val uri = sharedStream(intent) ?: return null
            val path = copyToCache(uri) ?: return null
            return mapOf("imagePath" to path)
        }
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.trim()
        if (text.isNullOrEmpty()) return null
        return mapOf("text" to text)
    }

    @Suppress("DEPRECATION")
    private fun sharedStream(intent: Intent): Uri? {
        val extra: Uri? = intent.getParcelableExtra(Intent.EXTRA_STREAM)
        if (extra != null) return extra
        val clip = intent.clipData ?: return null
        return if (clip.itemCount > 0) clip.getItemAt(0).uri else null
    }

    // 공유받은 사진을 앱 캐시에 복사한다 — 보낸 앱이 준 읽기 허락은 이 화면이 받은 동안만이라
    // Dart 가 OCR 하는 동안 끊기지 않게. content:// 만 받는다(file:// 로 앱 안쪽 파일을
    // 가리키는 공유를 막는다). 한 시간 넘은 복사본은 지운다(Dart 가 읽은 뒤 지우지만 남을 때).
    private fun copyToCache(uri: Uri): String? {
        if (uri.scheme != ContentResolver.SCHEME_CONTENT) return null
        return try {
            val dir = File(cacheDir, "shared")
            val stale = System.currentTimeMillis() - 60 * 60 * 1000L
            dir.listFiles()?.forEach { if (it.lastModified() < stale) it.delete() }
            dir.mkdirs()
            val file = File(dir, "shared_" + System.currentTimeMillis())
            val input = contentResolver.openInputStream(uri) ?: return null
            input.use { source ->
                FileOutputStream(file).use { sink -> source.copyTo(sink) }
            }
            file.absolutePath
        } catch (e: Exception) {
            null
        }
    }
    // ── 공유 받기 끝 ─────────────────────────────────────────────────
}
