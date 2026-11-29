package com.nuvio.app.core.ui

import android.net.Uri
import android.view.TextureView
import androidx.compose.foundation.Image
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.requiredSize
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.viewinterop.AndroidView
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.media3.common.MediaItem
import androidx.media3.common.Player
import androidx.media3.exoplayer.ExoPlayer
import com.nuvio.app.R

private const val VIDEO_ASPECT = 1152f / 720f

private fun videoRes(world: MawjWorld): Int? = when (world) {
    MawjWorld.Sea -> R.raw.mawj_world_sea
    else -> null
}

private fun stillRes(world: MawjWorld): Int? = when (world) {
    MawjWorld.Sea -> R.drawable.mawj_world_sea_still
    else -> null
}

internal actual fun mawjWorldVideoAvailable(world: MawjWorld): Boolean = videoRes(world) != null

@Composable
internal actual fun MawjWorldVideo(world: MawjWorld, modifier: Modifier, playing: Boolean) {
    val video = videoRes(world) ?: return
    val still = stillRes(world)
    val context = LocalContext.current
    var firstFrame by remember(world) { mutableStateOf(false) }
    val player = remember(world) {
        ExoPlayer.Builder(context.applicationContext).build().apply {
            volume = 0f
            repeatMode = Player.REPEAT_MODE_ONE
            setMediaItem(MediaItem.fromUri(Uri.parse("android.resource://${context.packageName}/$video")))
            prepare()
        }
    }
    DisposableEffect(player) {
        val listener = object : Player.Listener {
            override fun onRenderedFirstFrame() {
                firstFrame = true
            }
        }
        player.addListener(listener)
        onDispose {
            player.removeListener(listener)
            player.release()
        }
    }
    // Hold the picture while the app is in the background (no decoding behind a closed app).
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    var resumed by remember { mutableStateOf(lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) }
    DisposableEffect(lifecycle) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_RESUME -> resumed = true
                Lifecycle.Event.ON_PAUSE -> resumed = false
                else -> Unit
            }
        }
        lifecycle.addObserver(observer)
        onDispose { lifecycle.removeObserver(observer) }
    }
    LaunchedEffect(player, playing, resumed) {
        player.playWhenReady = playing && resumed
    }

    BoxWithConstraints(modifier.clipToBounds(), contentAlignment = Alignment.Center) {
        // Cover the whole area at the video's own shape, cropping what spills over.
        val boxAspect = maxWidth / maxHeight
        val w = if (boxAspect > VIDEO_ASPECT) maxWidth else maxHeight * VIDEO_ASPECT
        val h = if (boxAspect > VIDEO_ASPECT) maxWidth / VIDEO_ASPECT else maxHeight
        if (still != null) {
            Image(
                painter = painterResource(still),
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize(),
            )
        }
        Box(Modifier.requiredSize(w, h).graphicsLayer { alpha = if (firstFrame) 1f else 0f }) {
            AndroidView(
                factory = { ctx -> TextureView(ctx).also { player.setVideoTextureView(it) } },
                modifier = Modifier.fillMaxSize(),
            )
        }
    }
}
