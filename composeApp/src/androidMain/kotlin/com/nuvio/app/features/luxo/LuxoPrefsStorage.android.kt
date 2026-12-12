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
        if (!readerOn()) return
        val manager = context.getSystemService(Context.ACTIVITY_SERVICE) as? android.app.ActivityManager ?: return
        val prefs = preferences ?: return
        val seen = prefs.getLong("last_exit_seen_v3", 0L)
        val notable = setOf(
            android.app.ApplicationExitInfo.REASON_CRASH_NATIVE,
            android.app.ApplicationExitInfo.REASON_ANR,
            android.app.ApplicationExitInfo.REASON_LOW_MEMORY,
            android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE,
            android.app.ApplicationExitInfo.REASON_SIGNALED,
            android.app.ApplicationExitInfo.REASON_INITIALIZATION_FAILURE,
        )
        // The newest notable exit among the last few (a normal close after a crash must not hide it).
        val exits = manager.getHistoricalProcessExitReasons(context.packageName, 0, 8)
        val newest = exits.maxOfOrNull { it.timestamp } ?: return
        // A real crash wins over the system stopping the app (installing an update stops it too).
        val fresh = exits.filter { it.timestamp > seen && it.reason in notable }
        val strong = setOf(
            android.app.ApplicationExitInfo.REASON_CRASH_NATIVE,
            android.app.ApplicationExitInfo.REASON_ANR,
            android.app.ApplicationExitInfo.REASON_LOW_MEMORY,
            android.app.ApplicationExitInfo.REASON_EXCESSIVE_RESOURCE_USAGE,
        )
        val info = fresh.filter { it.reason in strong }.maxByOrNull { it.timestamp } ?: fresh.maxByOrNull { it.timestamp }
        prefs.edit().putLong("last_exit_seen_v3", newest).apply()
        if (info == null) return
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
            val bytes = info.traceInputStream?.use { it.readBytes() } ?: ByteArray(0)
            if (info.reason == android.app.ApplicationExitInfo.REASON_CRASH_NATIVE) {
                runCatching { TombstoneReader.summary(bytes) }.getOrNull()
                    ?: String(bytes, Charsets.UTF_8).take(5000)
            } else if (info.reason == android.app.ApplicationExitInfo.REASON_ANR) {
                anrSummary(String(bytes, Charsets.UTF_8))
            } else {
                String(bytes, Charsets.UTF_8).take(5000)
            }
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
                if (!readerOn()) return@runCatching
                val trace = android.util.Log.getStackTraceString(error).take(6000)
                val device = "${android.os.Build.MANUFACTURER} ${android.os.Build.MODEL} · Android ${android.os.Build.VERSION.RELEASE} · ${android.os.Build.SUPPORTED_ABIS.joinToString()}"
                preferences?.edit()?.putString("last_crash", "$device\n\n$trace")?.commit()
            }
            previous?.uncaughtException(thread, error)
        }
    }

    /** «قارئ الأعطال» (Settings → Advanced); on unless switched off. */
    private fun readerOn(): Boolean =
        runCatching { LuxoFeaturesRepository.current().crashReader }.getOrDefault(true)

    actual fun load(key: String): String? = preferences?.getString(key, null)

    actual fun save(key: String, value: String) {
        preferences?.edit()?.putString(key, value)?.apply()
    }

    actual fun all(): Map<String, String> =
        preferences?.all.orEmpty().mapNotNull { (key, value) -> (value as? String)?.let { key to it } }.toMap()
}

/**
 * Reads Android's native crash record (a protobuf «tombstone») just enough to name the thread that
 * crashed, the signal, the stack of that thread (function and library) and the last log lines before
 * it. That is what shows which part failed (for example libmpv, libass or libavcodec).
 */
internal object TombstoneReader {
    private class Pb(val b: ByteArray, var p: Int, val end: Int) {
        fun more() = p < end
        fun varint(): Long {
            var r = 0L
            var shift = 0
            while (p < end) {
                val x = b[p++].toInt() and 0xff
                r = r or ((x and 0x7f).toLong() shl shift)
                if (x < 0x80) return r
                shift += 7
            }
            return r
        }
        /** Returns (field, wire type); for length-delimited fields the payload as a sub-reader. */
        fun next(): Triple<Int, Int, Any?> {
            val key = varint()
            val field = (key ushr 3).toInt()
            return when (val wire = (key and 7).toInt()) {
                0 -> Triple(field, wire, varint())
                1 -> { p += 8; Triple(field, wire, null) }
                2 -> {
                    val len = varint().toInt()
                    val sub = Pb(b, p, minOf(end, p + len))
                    p += len
                    Triple(field, wire, sub)
                }
                5 -> { p += 4; Triple(field, wire, null) }
                else -> { p = end; Triple(field, wire, null) }
            }
        }
        fun string() = String(b, p, end - p, Charsets.UTF_8)
    }

    private class Frame(val fn: String, val off: Long, val file: String, val relPc: Long)
    private class ThreadInfo(val id: Long, val name: String, val frames: List<Frame>)

    private fun frame(r: Pb): Frame {
        var fn = ""; var off = 0L; var file = ""; var rel = 0L
        while (r.more()) {
            val (f, _, v) = r.next()
            when (f) {
                1 -> rel = v as Long
                4 -> fn = (v as Pb).string()
                5 -> off = v as Long
                6 -> file = (v as Pb).string()
            }
        }
        return Frame(fn, off, file, rel)
    }

    private fun thread(r: Pb): ThreadInfo {
        var id = 0L; var name = ""; val frames = mutableListOf<Frame>()
        while (r.more()) {
            val (f, _, v) = r.next()
            when (f) {
                1 -> id = v as Long
                2 -> name = (v as Pb).string()
                4 -> frames += frame(v as Pb)
            }
        }
        return ThreadInfo(id, name, frames)
    }

    /** One name for each kind of open file, without the numbers that make every entry unique. */
    private fun fdKind(path: String): String = when {
        path.startsWith("socket:") -> "socket"
        path.startsWith("pipe:") -> "pipe"
        path.startsWith("anon_inode:") -> path.substringAfter("anon_inode:").replace(Regex("\\d+"), "#")
        path.startsWith("/memfd:") || path.startsWith("memfd:") -> path.substringBefore(" (").replace(Regex("\\d+"), "#")
        else -> path.replace(Regex("\\d+"), "#")
    }

    fun summary(bytes: ByteArray): String? {
        val r = Pb(bytes, 0, bytes.size)
        var tid = -1L
        var signal = ""
        var fault = ""
        var abort = ""
        val causes = mutableListOf<String>()
        val threads = mutableListOf<ThreadInfo>()
        val logs = mutableListOf<String>()
        val fds = mutableListOf<String>()
        while (r.more()) {
            val (f, _, v) = r.next()
            when (f) {
                6 -> tid = v as Long
                10 -> {
                    val s = v as Pb
                    var name = ""; var code = ""; var addr = -1L
                    while (s.more()) {
                        val (g, _, w) = s.next()
                        when (g) {
                            2 -> name = (w as Pb).string()
                            4 -> code = (w as Pb).string()
                            9 -> addr = w as Long
                        }
                    }
                    signal = "$name $code"
                    if (addr >= 0) fault = "0x" + addr.toString(16)
                }
                14 -> abort = (v as Pb).string()
                15 -> {
                    val c = v as Pb
                    while (c.more()) {
                        val (g, _, w) = c.next()
                        if (g == 1) causes += (w as Pb).string()
                    }
                }
                16 -> {
                    val e = v as Pb
                    while (e.more()) {
                        val (g, _, w) = e.next()
                        if (g == 2) threads += thread(w as Pb)
                    }
                }
                19 -> {
                    val fd = v as Pb
                    var path = ""
                    var owner = ""
                    while (fd.more()) {
                        val (g, _, w) = fd.next()
                        when (g) {
                            2 -> path = (w as Pb).string()
                            3 -> owner = (w as Pb).string()
                        }
                    }
                    fds += fdKind(path) + if (owner.isNotBlank() && owner != "unowned") " · $owner" else ""
                }
                18 -> {
                    val buf = v as Pb
                    while (buf.more()) {
                        val (g, _, w) = buf.next()
                        if (g == 2) {
                            val m = w as Pb
                            var tag = ""; var msg = ""; var pri = 0L
                            while (m.more()) {
                                val (h, _, x) = m.next()
                                when (h) {
                                    4 -> pri = x as Long
                                    5 -> tag = (x as Pb).string()
                                    6 -> msg = (x as Pb).string().trim()
                                }
                            }
                            if (pri >= 5 || tag.contains("mpv", true)) logs += "$tag: $msg"
                        }
                    }
                }
            }
        }
        val crashed = threads.firstOrNull { it.id == tid } ?: return null
        return buildString {
            appendLine("الخيط: ${crashed.name} ($tid)")
            appendLine("الإشارة: $signal ${if (fault.isNotEmpty()) "عند $fault" else ""}".trim())
            causes.forEach { appendLine("السبب: $it") }
            if (abort.isNotBlank()) appendLine("رسالة: ${abort.take(400)}")
            appendLine()
            crashed.frames.take(28).forEachIndexed { i, fr ->
                val lib = fr.file.substringAfterLast('/')
                val fn = if (fr.fn.isNotBlank()) "${fr.fn.take(90)}+${fr.off}" else "pc 0x" + fr.relPc.toString(16)
                appendLine("#%02d %s  (%s)".format(i, fn, lib))
            }
            if (fds.isNotEmpty()) {
                appendLine()
                appendLine("الملفات المفتوحة: ${fds.size}")
                fds.groupingBy { it }.eachCount().entries.sortedByDescending { it.value }.take(10).forEach {
                    appendLine("${it.value} × ${it.key.take(120)}")
                }
            }
            if (logs.isNotEmpty()) {
                appendLine()
                appendLine("آخر السجل:")
                logs.takeLast(18).forEach { appendLine(it.take(200)) }
            }
        }.take(6000)
    }
}

/**
 * A freeze record (ANR) is a dump of every thread, mostly noise; the part that names the cause is the
 * main thread's stack (and, when it waits on a lock, the thread holding that lock). Keeps those.
 */
internal fun anrSummary(text: String): String {
    val head = text.substringBefore("--- CriticalEventLog").lines().filter { it.isNotBlank() }.take(8).joinToString("\n")
    fun block(start: Int): String {
        val end = text.indexOf("\n\n", start).let { if (it < 0) text.length else it }
        return text.substring(start, end).lines().take(70).joinToString("\n")
    }
    val mainAt = text.indexOf("\n\"main\" ")
    if (mainAt < 0) return text.take(6000)
    val main = block(mainAt + 1)
    val holder = Regex("held by thread (\\d+)").find(main)?.groupValues?.get(1)?.let { tid ->
        val at = Regex("\\n\"[^\"]*\" [^\\n]*tid=$tid ").find(text)?.range?.first
        at?.let { "\n\n— الخيط الذي يمسك القفل —\n" + block(it + 1) }
    }.orEmpty()
    return "$head\n\n— الخيط الرئيسي —\n$main$holder"
}
