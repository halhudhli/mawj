package com.nuvio.app.core.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.interop.UIKitViewController
import androidx.compose.ui.layout.ContentScale
import com.nuvio.app.features.player.NuvioPlayerBridgeFactory
import kotlinx.cinterop.ExperimentalForeignApi
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.mawj_world_sea_still
import org.jetbrains.compose.resources.painterResource

/*
 * «خلفية فيديو» on iPhone and iPad: the same filmed sea, played muted through the app's own player
 * bridge in its embedded (preview) mode, cropped to fill, and started again when it reaches the end.
 * The still first frame shows until the video draws.
 */

private fun videoPath(world: MawjWorld): String? = when (world) {
    MawjWorld.Sea -> "files/worlds/sea.mp4"
    else -> null
}

internal actual fun mawjWorldVideoAvailable(world: MawjWorld): Boolean = videoPath(world) != null

@OptIn(ExperimentalForeignApi::class)
@Composable
internal actual fun MawjWorldVideo(world: MawjWorld, modifier: Modifier, playing: Boolean) {
    val path = videoPath(world) ?: return
    val bridge = remember(world) { NuvioPlayerBridgeFactory.create() }
    var shown by remember(world) { mutableStateOf(false) }
    val playingNow by rememberUpdatedState(playing)
    Box(modifier) {
        if (bridge == null) {
            Still()
            return@Box
        }
        LaunchedEffect(bridge) {
            runCatching {
                bridge.setEmbeddedPreviewMode(true)
                bridge.setResizeMode(2) // Zoom: crop to fill
                bridge.setMuted(true)
                bridge.loadFileWithAudio(
                    videoUrl = Res.getUri(path),
                    audioUrl = null,
                    headersJson = null,
                    subtitlesJson = null,
                )
            }
        }
        LaunchedEffect(bridge, playing) {
            runCatching { if (playing) bridge.play() else bridge.pause() }
        }
        // Loop: start again at the end; reveal the video once it has a picture.
        LaunchedEffect(bridge) {
            while (isActive) {
                if (!shown) {
                    shown = runCatching { bridge.getVideoWidth() > 0 && bridge.getVideoHeight() > 0 }.getOrDefault(false)
                }
                if (runCatching { bridge.getIsEnded() }.getOrDefault(false)) {
                    runCatching {
                        bridge.seekTo(0L)
                        if (playingNow) bridge.play()
                    }
                }
                delay(250L)
            }
        }
        DisposableEffect(bridge) {
            onDispose { runCatching { bridge.pause(); bridge.destroy() } }
        }
        UIKitViewController(
            factory = { bridge.createPlayerViewController() },
            modifier = Modifier.fillMaxSize(),
            interactive = false,
        )
        // The still covers the native view until the first picture arrives.
        if (!shown) Still()
    }
}

@Composable
private fun Still() {
    Image(
        painter = painterResource(Res.drawable.mawj_world_sea_still),
        contentDescription = null,
        contentScale = ContentScale.Crop,
        modifier = Modifier.fillMaxSize(),
    )
}
