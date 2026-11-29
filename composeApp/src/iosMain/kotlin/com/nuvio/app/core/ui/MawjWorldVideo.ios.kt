package com.nuvio.app.core.ui

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier

internal actual fun mawjWorldVideoAvailable(world: MawjWorld): Boolean = false

@Composable
internal actual fun MawjWorldVideo(world: MawjWorld, modifier: Modifier, playing: Boolean) = Unit
