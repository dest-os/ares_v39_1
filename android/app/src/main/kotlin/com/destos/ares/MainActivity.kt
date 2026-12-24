package com.destos.ares

import android.app.ActivityManager
import android.app.ApplicationExitInfo
import android.content.Context
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Ana etkinlik. Ek olarak "ares/diagnostics" kanalıyla Android'in tuttuğu son
 * çıkış/çökme kayıtlarını (özellikle native çökme izini) Dart tarafına verir.
 */
class MainActivity : FlutterActivity() {

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "ares/diagnostics")
            .setMethodCallHandler { call, result ->
                if (call.method == "lastExitReasons") {
                    result.success(readExitReasons())
                } else {
                    result.notImplemented()
                }
            }
    }

    private fun readExitReasons(): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) {
            return "Android 11 altındaki cihazlarda çıkış kaydı tutulmaz."
        }
        return try {
            val manager = getSystemService(Context.ACTIVITY_SERVICE) as ActivityManager
            val reasons = manager.getHistoricalProcessExitReasons(packageName, 0, 5)
            if (reasons.isEmpty()) {
                return "Çıkış kaydı yok."
            }
            val builder = StringBuilder()
            for (info in reasons) {
                builder.append("Zaman: ").append(info.timestamp).append('\n')
                builder.append("Neden: ").append(info.reason)
                    .append(" (").append(reasonName(info.reason)).append(")\n")
                builder.append("Açıklama: ").append(info.description ?: "-").append('\n')
                builder.append("Durum: ").append(info.status).append('\n')
                if (info.reason == ApplicationExitInfo.REASON_CRASH_NATIVE) {
                    builder.append(readTrace(info)).append('\n')
                }
                builder.append("---\n")
            }
            builder.toString()
        } catch (e: Exception) {
            "Çıkış kaydı okunamadı: " + e.toString()
        }
    }

    private fun reasonName(reason: Int): String {
        return when (reason) {
            ApplicationExitInfo.REASON_CRASH -> "JAVA_CRASH"
            ApplicationExitInfo.REASON_CRASH_NATIVE -> "NATIVE_CRASH"
            ApplicationExitInfo.REASON_ANR -> "ANR"
            ApplicationExitInfo.REASON_LOW_MEMORY -> "LOW_MEMORY"
            ApplicationExitInfo.REASON_SIGNALED -> "SIGNALED"
            ApplicationExitInfo.REASON_USER_REQUESTED -> "USER_REQUESTED"
            ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "EXCESSIVE_RESOURCE_USAGE"
            ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "INITIALIZATION_FAILURE"
            ApplicationExitInfo.REASON_PERMISSION_CHANGE -> "PERMISSION_CHANGE"
            ApplicationExitInfo.REASON_EXIT_SELF -> "EXIT_SELF"
            ApplicationExitInfo.REASON_DEPENDENCY_DIED -> "DEPENDENCY_DIED"
            else -> "DIGER"
        }
    }

    private fun readTrace(info: ApplicationExitInfo): String {
        return try {
            val stream = info.traceInputStream
            if (stream == null) {
                "(iz kaydı yok)"
            } else {
                val bytes = stream.use { it.readBytes() }
                "Iz (okunabilir parçalar): " + extractStrings(bytes)
            }
        } catch (e: Exception) {
            "(iz okunamadı: " + e.toString() + ")"
        }
    }

    /**
     * Çökme izindeki okunabilir metin parçalarını ayıklar. Gürültü sayılan bilinen sistem
     * satırları atılır; abort mesajı, kütüphane ve işlev adları kalır.
     */
    private fun extractStrings(bytes: ByteArray): String {
        val seen = LinkedHashSet<String>()
        val current = StringBuilder()
        for (b in bytes) {
            val c = b.toInt() and 0xFF
            if (c in 32..126) {
                current.append(c.toChar())
            } else {
                addIfUseful(current.toString(), seen)
                current.setLength(0)
            }
            if (seen.size >= 120) {
                break
            }
        }
        addIfUseful(current.toString(), seen)
        return seen.joinToString(" | ")
    }

    private fun addIfUseful(text: String, seen: MutableSet<String>) {
        if (text.length < 8) {
            return
        }
        for (noise in NOISE) {
            if (text.contains(noise)) {
                return
            }
        }
        if (HEX.matches(text)) {
            return
        }
        seen.add(text)
    }

    companion object {
        private val NOISE = listOf(
            "bionic/libc.so", "libflutter.so", "libhwui.so", "libutils.so",
            "libbinder.so", "libgui.so", "libc++.so", "libandroid_runtime.so",
            "perfetto", "__start_thread", "pthread_cond_wait", "sem_wait", "libGLES"
        )
        private val HEX = Regex("^[0-9a-f]{20,}$")
    }
}
