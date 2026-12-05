package com.nuvio.app.features.luxo

import android.content.Context
import android.content.SharedPreferences

internal actual object LuxoPrefsStorage {
    private const val preferencesName = "luxo_customization"
    private var preferences: SharedPreferences? = null

    /** App-private folder for Luxo's cached files (e.g. fonts). */
    internal var filesDir: java.io.File? = null
        private set

    internal var appContext: Context? = null
        private set

    fun initialize(context: Context) {
        if (appContext == null) appContext = context.applicationContext
        if (filesDir == null) filesDir = context.applicationContext.filesDir
        if (preferences == null) {
            preferences = context.applicationContext.getSharedPreferences(preferencesName, Context.MODE_PRIVATE)
            installCrashRecorder()
            runCatching { recordLastExitReason(context.applicationContext) }
        }
    }

    /**
     * Crashes the recorder above cannot catch (the video engine failing natively, the system closing
     * the app for memory, or a freeze) are kept by Android itself (Android 11+). On launch the last
     * such exit, if new, is saved the same way, so the next launch shows why the app closed.
     */
    private fun recordLastExitReason(context: Context) {
        if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.R) return
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as? android.app.ActivityManager ?: return
        val info = manager.getHistoricalProcessExitReasons(context.packageName, 0, 1).firstOrNull() ?: return
        val prefs = preferences ?: return
        val seen = prefs.getLong("last_exit_seen", 0L)
        if (info.timestamp <= seen) return
        prefs.edit().putLong("last_exit_seen", info.timestamp).apply()
        val reason = when (info.reason) {
            android.app.ApplicationExitInfo.REASON_CRASH_NATIVE -> "انهيار في مكوّن أساسي (غالباً محرك الفيديو)"
            android.app.ApplicationExitInfo.REASON_ANR -> "توقّف التطبيق عن الاستجابة"
            android.app.ApplicationExitInfo.REASON_LOW_MEMORY -> "أغلقه النظام لنفاد الذاكرة"
            android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE -> "أغلقه النظام لاستهلاك زائد"
            android.app.ApplicationExitInfo.REASON_SIGNALED -> "أُوقف بإشارة من النظام"
            android.app.ApplicationExitInfo.REASON_INITIALIZATION_FAILURE -> "فشل في بدء التشغيل"
            else -> return // a normal exit, a Kotlin crash (already recorded), or the user closing it
        }
        // A Kotlin crash saved by the recorder is more precise: keep it.
        if (!prefs.getString("last_crash", null).isNullOrBlank()) return
        val trace = runCatching {
            info.traceInputStream?.bufferedReader()?.use { it.readText() }?.take(5000)
        }.getOrNull().orEmpty()
        val device = "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL} · Android ${android.os.Build.VERSION.RELEASE}"
        val memory = "الذاكرة وقت الإغلاق: ${info.pss / 1024} MB"
        prefs.edit().putString(
            "last_crash",
            "$device\n\nسبب الإغلاق: $reason\n${info.description.orEmpty()}\n$memory\n\n$trace",
        ).apply()
    }

    /** Saves the stack trace of a crash so the next launch can show it (and it can be sent to us). */
    private fun installCrashRecorder() {
        val previous = Thread.getDefaultUncaughtExceptionHandler()
        Thread.setDefaultUncaughtExceptionHandler { thread, error ->
            runCatching {
                val trace = android.util.Log.getStackTraceString(error).take(6000)
                val device = "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL} · Android ${android.os.Build.VERSION.RELEASE} · ${android.os.Build.SUPPORTED_ABIS.joinToString()}"
                preferences?.edit()?.putString("last_crash", "$device\n\n$trace")?.commit()
            }
            previous?.uncaughtException(thread, error)
        }
    }

    actual fun load(key: String): String? = preferences?.getString(key, null)

    actual fun save(key: String, value: String) {
        preferences?.edit()?.putString(key, value)?.apply()
    }

    actual fun all(): Map<String, String> =
        preferences?.all.orEmpty().mapNotNull { (key, value) -> (value as? String)?.let { key to it } }.toMap()
}
