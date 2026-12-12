package com.nuvio.app.features.plugins

import com.nuvio.app.core.i18n.blockingString

import kotlinx.coroutines.runBlocking
import kotlinx.serialization.json.Json
import nuvio.composeapp.generated.resources.Res
import nuvio.composeapp.generated.resources.plugins_manifest_name_missing
import nuvio.composeapp.generated.resources.plugins_manifest_no_providers
import nuvio.composeapp.generated.resources.plugins_manifest_version_missing
import org.jetbrains.compose.resources.getString

internal object PluginManifestParser {
    private val json = Json {
        ignoreUnknownKeys = true
    }

    fun parse(payload: String): PluginManifest {
        val manifest = json.decodeFromString<PluginManifest>(payload)
        require(manifest.name.isNotBlank()) {
            blockingString(Res.string.plugins_manifest_name_missing)
        }
        require(manifest.version.isNotBlank()) {
            blockingString(Res.string.plugins_manifest_version_missing)
        }
        require(manifest.scrapers.isNotEmpty()) {
            blockingString(Res.string.plugins_manifest_no_providers)
        }
        return manifest
    }
}
