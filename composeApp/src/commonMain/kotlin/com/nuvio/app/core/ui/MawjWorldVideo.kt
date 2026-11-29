package com.nuvio.app.core.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

/*
 * «خلفية فيديو»: a world can have a real filmed background (a short calm loop) instead of the drawn one.
 * Android only for now; other platforms keep the drawn world.
 */

/** True when [world] has a video background on this platform. */
internal expect fun mawjWorldVideoAvailable(world: MawjWorld): Boolean

/**
 * The world's video filling [modifier] (cropped to cover, no sound, looping). Shows the still first
 * frame until the video draws, and holds it whenever [playing] is false or the app is in the
 * background.
 */
@Composable
internal expect fun MawjWorldVideo(world: MawjWorld, modifier: Modifier, playing: Boolean)
