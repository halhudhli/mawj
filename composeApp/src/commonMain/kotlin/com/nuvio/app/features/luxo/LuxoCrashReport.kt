package com.nuvio.app.features.luxo

import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.datetime.TimeZone
import kotlinx.datetime.toLocalDateTime
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json

/** One saved report: when it was found and the whole text. */
@Serializable
data class LuxoCrashEntry(val at: String, val text: String) {
    /** The line that says what happened, for the list. */
    val headline: String
        get() = text.lineSequence().firstOrNull { it.startsWith("سبب الإغلاق") }?.substringAfter(":")?.trim()
            ?: text.lineSequence().firstOrNull { it.isNotBlank() && !it.contains("Android") }?.take(80)
            ?: "خطأ"
}

/**
 * «قارئ الأعطال»: what the crash recorder and Android's exit record leave behind is kept quietly in a
 * log (the last ten) to be read later from Settings → Advanced, instead of interrupting at launch.
 */
object LuxoCrashLog {
    private const val KEY = "crash_log_v1"
    private const val MAX = 10
    private val json = Json { ignoreUnknownKeys = true }
    private val _entries = MutableStateFlow<List<LuxoCrashEntry>>(emptyList())
    val entries: StateFlow<List<LuxoCrashEntry>> = _entries.asStateFlow()
    private var loaded = false

    fun ensureLoaded() {
        if (loaded) return
        loaded = true
        val raw = LuxoPrefsStorage.load(KEY) ?: return
        runCatching { json.decodeFromString<List<LuxoCrashEntry>>(raw) }.onSuccess { _entries.value = it }
    }

    /** Moves a report left by the last run into the log. */
    fun collect() {
        ensureLoaded()
        val pending = LuxoPrefsStorage.load("last_crash")?.takeIf { it.isNotBlank() } ?: return
        LuxoPrefsStorage.save("last_crash", "")
        val at = runCatching {
            val t = kotlin.time.Clock.System.now().toLocalDateTime(TimeZone.currentSystemDefault())
            fun two(n: Int) = n.toString().padStart(2, '0')
            "${t.year}-${two(t.month.ordinal + 1)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}"
        }.getOrDefault("")
        save((listOf(LuxoCrashEntry(at, pending)) + _entries.value).take(MAX))
    }

    fun clear() = save(emptyList())

    private fun save(list: List<LuxoCrashEntry>) {
        _entries.value = list
        LuxoPrefsStorage.save(KEY, json.encodeToString(list))
    }
}

/** At launch: files the last run's report into the log, silently. */
@Composable
fun LuxoCrashCollector() {
    LaunchedEffect(Unit) { runCatching { LuxoCrashLog.collect() } }
}
