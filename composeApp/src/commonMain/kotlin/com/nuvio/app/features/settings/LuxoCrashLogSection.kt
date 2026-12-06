package com.nuvio.app.features.settings

import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.nuvio.app.features.luxo.LuxoCrashEntry
import com.nuvio.app.features.luxo.LuxoCrashLog
import com.nuvio.app.features.luxo.LuxoFeaturesRepository
import com.nuvio.app.features.luxo.rememberLuxoFeatures

/**
 * Settings → Advanced → «قارئ الأعطال»: its switch, the saved reports (newest first) to read and
 * copy when needed, and clearing the log.
 */
@Composable
internal fun LuxoCrashLogSection(isTablet: Boolean) {
    val features = rememberLuxoFeatures()
    val entries by remember { LuxoCrashLog.ensureLoaded(); LuxoCrashLog.entries }.collectAsState()
    var open by remember { mutableStateOf<LuxoCrashEntry?>(null) }
    SettingsSection(title = "قارئ الأعطال", isTablet = isTablet) {
        SettingsGroup(isTablet = isTablet) {
            SettingsSwitchRow(
                title = "قارئ الأعطال",
                description = "يحفظ سبب أي إغلاق مفاجئ للتطبيق (خطأ، أو انهيار محرك الفيديو، أو نفاد الذاكرة) لقراءته لاحقاً من هنا",
                checked = features.crashReader,
                isTablet = isTablet,
                onCheckedChange = { v -> LuxoFeaturesRepository.update { it.copy(crashReader = v) } },
            )
            if (entries.isEmpty()) {
                SettingsGroupDivider(isTablet = isTablet)
                SettingsNavigationRow(
                    title = "لا توجد أعطال محفوظة",
                    description = null,
                    enabled = false,
                    isTablet = isTablet,
                    onClick = {},
                )
            } else {
                entries.forEach { entry ->
                    SettingsGroupDivider(isTablet = isTablet)
                    SettingsNavigationRow(
                        title = entry.headline,
                        description = entry.at.ifBlank { null },
                        isTablet = isTablet,
                        onClick = { open = entry },
                    )
                }
                SettingsGroupDivider(isTablet = isTablet)
                SettingsNavigationRow(
                    title = "مسح السجل",
                    description = "${entries.size} من آخر ١٠ أعطال",
                    isTablet = isTablet,
                    onClick = { LuxoCrashLog.clear() },
                )
            }
        }
    }
    open?.let { entry ->
        val clipboard = LocalClipboardManager.current
        AlertDialog(
            onDismissRequest = { open = null },
            title = { Text(entry.headline) },
            text = {
                Text(
                    (if (entry.at.isNotBlank()) entry.at + "\n\n" else "") + entry.text,
                    fontSize = 11.sp,
                    modifier = Modifier.heightIn(max = 420.dp).verticalScroll(rememberScrollState()),
                )
            },
            confirmButton = {
                TextButton(onClick = {
                    clipboard.setText(AnnotatedString(entry.text))
                    open = null
                }) { Text("نسخ") }
            },
            dismissButton = { TextButton(onClick = { open = null }) { Text("إغلاق") } },
        )
    }
}
