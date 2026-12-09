package com.nuvio.app.features.player

import android.system.Os
import java.io.File

/**
 * Watches the GPU fences (sync_file descriptors) the app holds open.
 *
 * On some Qualcomm builds of recent Android (seen on a HONOR tablet, Android 17) a video path that
 * the app consumes itself leaves one fence open for every decoded frame, until the process reaches
 * the 32 768 open-file limit and the system aborts it (crash records with ~32 000 sync_file). The
 * players check the count every few seconds and, when it climbs at frame rate, switch off the part
 * of the pipeline that causes it (colour effects in ExoPlayer, hardware decoding in libmpv) and
 * write what they did to the in-app log.
 */
internal object MawjFenceGuard {
    /** The colour effect pipeline is off for the rest of the session once it was seen leaking. */
    @Volatile
    var exoEffectsOff = false

    /** Hardware decoding in libmpv is off for the rest of the session once it was seen leaking. */
    @Volatile
    var mpvHardwareOff = false

    /** Checking interval. */
    const val INTERVAL_MS = 10_000L

    /** Growth per interval that means "about one fence per frame" (≥ 20 per second). */
    const val LEAK_STEP = 200

    /** Below this many open fences nothing is done (normal use stays in the tens). */
    const val FLOOR = 1_500

    /** The number of sync_file descriptors this process holds open. */
    fun openFences(): Int {
        val names = File("/proc/self/fd").list() ?: return 0
        var count = 0
        for (name in names) {
            val target = runCatching { Os.readlink("/proc/self/fd/$name") }.getOrNull() ?: continue
            if (target.contains("sync_file")) count++
        }
        return count
    }
}
