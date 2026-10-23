package com.ratinum.daily_app

import android.app.Activity
import android.app.Notification
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.provider.Settings
import android.service.notification.NotificationListenerService
import android.service.notification.StatusBarNotification
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.io.File

// 결제 알림 자동 기록 — 다른 앱의 알림 가운데 금액과 결제 낱말이 함께 있는 것만 골라,
// 금액을 지운 60자 조각을 앱 전용 파일에 한 줄씩 쌓는다. 가게 이름 해석과 지출 저장은
// Flutter(PaymentCapture)가 큐를 비울 때 한다. 설정의 스위치가 꺼져 있으면 아무것도 쓰지
// 않는다. 알림 접근은 사용자가 시스템 설정에서 허용해야 이 서비스가 붙는다.
class PaymentNotificationListener : NotificationListenerService() {

    override fun onNotificationPosted(sbn: StatusBarNotification?) {
        try {
            val posted = sbn ?: return
            if (posted.packageName == packageName) return
            if (posted.isOngoing) return
            val notification = posted.notification ?: return
            // 묶음 요약은 아래 알림들과 같은 내용을 한 번 더 담는다.
            if ((notification.flags and Notification.FLAG_GROUP_SUMMARY) != 0) return
            if (!PaymentQueue.isEnabled(this)) return
            val extras = notification.extras ?: return
            val title = extras.getCharSequence(Notification.EXTRA_TITLE)?.toString() ?: ""
            val body = (
                extras.getCharSequence(Notification.EXTRA_BIG_TEXT)
                    ?: extras.getCharSequence(Notification.EXTRA_TEXT)
                )?.toString() ?: ""
            val record = PaymentQueue.redact(title, body, posted.packageName, posted.postTime)
                ?: return
            PaymentQueue.append(this, posted.key, record)
        } catch (e: Exception) {
            // 리스너가 죽으면 시스템이 연결을 끊는다 — 한 건을 놓치는 편이 낫다.
        }
    }
}

// 큐 파일(filesDir/payment_queue.jsonl). 리스너가 덧붙이고 'daily/payments' 의 drain 이
// 비운다. 같은 프로세스 안은 lock 으로, 채널이 없는 백그라운드 isolate(Dart 가 같은 파일을
// 직접 비운다)와는 이름 바꾸기로 한쪽만 가져가게 한다. 파일 이름·JSON 키를 바꾸면
// payment_gateway.dart·payment_parser.dart 도 함께 바꾼다.
object PaymentQueue {
    private const val FILE_NAME = "payment_queue.jsonl"
    private const val MAX_BYTES = 256L * 1024L
    private const val TEXT_LIMIT = 60

    // Flutter shared_preferences 의 저장 파일과 키(앞에 'flutter.' 가 붙는다).
    private const val PREFS_FILE = "FlutterSharedPreferences"
    private const val PREFS_ENABLED = "flutter.payment_capture_enabled"

    private val lock = Any()
    private val amountRegex = Regex("([\\d,]{2,})\\s*원")
    private val anyAmountRegex = Regex("[\\d,]+\\s*원")
    private val longNumberRegex = Regex("\\d{4,}")
    private val lineBreakRegex = Regex("\\s*[\\r\\n]+\\s*")
    private val spacesRegex = Regex("[ \\t]+")
    private val payWords = Regex("승인|결제|출금|사용|이체")
    private val cancelWords = Regex("취소|환불")

    // 메신저 알림은 대화일 수 있다('어제 결제한 4,500원 보내 줘'). 보낸 이(제목)가 카드사·
    // 은행·페이일 때만 본다 — 카드사 알림톡은 채널 이름('KB국민카드')이 제목으로 온다.
    private val messengers = setOf(
        "com.kakao.talk",
        "jp.naver.line.android",
        "org.telegram.messenger",
        "com.whatsapp",
        "com.facebook.orca",
        "com.instagram.android",
        "com.discord",
        "com.Slack",
        "com.microsoft.teams",
        "com.google.android.apps.dynamite",
    )
    private val issuerWords = Regex("카드|은행|뱅크|페이|토스|금고|신협|우체국|[Pp]ay|PAY")

    // 같은 알림이 고쳐져 곧바로 다시 올라오면(같은 key·같은 내용) 한 번만 쌓는다.
    private val recent = LinkedHashMap<String, Long>()

    fun isEnabled(context: Context): Boolean =
        context.getSharedPreferences(PREFS_FILE, Context.MODE_PRIVATE)
            .getBoolean(PREFS_ENABLED, false)

    // 결제 알림이 아니면 null. 남기는 것은 금액·금액과 네 자리 넘는 번호를 지운 60자
    // 조각·패키지·시각·취소 여부뿐이다(알림 글 원문은 남기지 않는다).
    fun redact(title: String, body: String, pkg: String, postedAt: Long): JSONObject? {
        if (pkg in messengers && !issuerWords.containsMatchIn(title)) return null
        val text = listOf(title, body).filter { it.isNotBlank() }.joinToString("\n")
        if (!payWords.containsMatchIn(text)) return null
        if (text.contains("(광고)") || text.contains("[광고]")) return null
        val cancel = cancelWords.containsMatchIn(text)
        if (!cancel && text.contains("입금") && !text.contains("출금")) return null
        val match = amountRegex.find(text) ?: return null
        val amount = match.groupValues[1].replace(",", "").toLongOrNull() ?: return null
        if (amount <= 0L) return null
        val redacted = text
            .replace(anyAmountRegex, " ")
            .replace(longNumberRegex, "")
            .replace(lineBreakRegex, "|")
            .replace(spacesRegex, " ")
            .trim()
            .take(TEXT_LIMIT)
        return JSONObject()
            .put("amount", amount)
            .put("text", redacted)
            .put("pkg", pkg)
            .put("postedAt", postedAt)
            .put("cancel", cancel)
    }

    fun append(context: Context, key: String, record: JSONObject) {
        synchronized(lock) {
            val signature = key + "|" + record.optLong("amount") + "|" + record.optString("text")
            val now = System.currentTimeMillis()
            val seen = recent[signature]
            if (seen != null && now - seen < 60_000L) return
            recent[signature] = now
            if (recent.size > 50) {
                val oldest = recent.keys.iterator()
                oldest.next()
                oldest.remove()
            }
            val file = File(context.filesDir, FILE_NAME)
            // 앱을 오래 안 열어도 파일이 끝없이 커지지 않게(한 줄 150바이트 안팎).
            if (file.length() > MAX_BYTES) return
            file.appendText(record.toString() + "\n")
        }
    }

    fun drain(context: Context): List<String> = synchronized(lock) {
        try {
            val file = File(context.filesDir, FILE_NAME)
            val taken = File(context.filesDir, "$FILE_NAME.native")
            if (!file.exists() || !file.renameTo(taken)) {
                emptyList()
            } else {
                val lines = taken.readLines().filter { it.isNotBlank() }
                taken.delete()
                lines
            }
        } catch (e: Exception) {
            emptyList()
        }
    }
}

// 'daily/payments' 채널 — 알림 접근 허용 여부, 시스템 설정 열기, 큐 비우기.
object PaymentChannel {
    fun register(activity: Activity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "daily/payments").setMethodCallHandler { call, result ->
            when (call.method) {
                "isEnabled" -> result.success(
                    NotificationManagerCompat.getEnabledListenerPackages(activity)
                        .contains(activity.packageName),
                )
                "openSettings" -> {
                    try {
                        activity.startActivity(
                            Intent(Settings.ACTION_NOTIFICATION_LISTENER_SETTINGS),
                        )
                        result.success(true)
                    } catch (e: ActivityNotFoundException) {
                        result.success(false)
                    }
                }
                "drain" -> result.success(PaymentQueue.drain(activity))
                else -> result.notImplemented()
            }
        }
    }
}
