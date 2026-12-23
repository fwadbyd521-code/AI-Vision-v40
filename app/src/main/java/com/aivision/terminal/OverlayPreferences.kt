package com.aivision.terminal

import android.content.Context
import android.graphics.RectF

class OverlayPreferences(context: Context) {

    private val prefs = context.getSharedPreferences("ai_vision_v40_prefs", Context.MODE_PRIVATE)

    var selectedPlatformId: String
        get() = prefs.getString(KEY_PLATFORM_ID, "universal") ?: "universal"
        set(value) = prefs.edit().putString(KEY_PLATFORM_ID, value).apply()

    var ttsEnabled: Boolean
        get() = prefs.getBoolean(KEY_TTS_ENABLED, true)
        set(value) = prefs.edit().putBoolean(KEY_TTS_ENABLED, value).apply()

    var autoScanIntervalMs: Long
        get() = prefs.getLong(KEY_AUTO_INTERVAL, 1000L).coerceIn(1000L, 10000L)
        set(value) = prefs.edit().putLong(KEY_AUTO_INTERVAL, value).apply()

    var hudOpacity: Float
        get() = prefs.getFloat(KEY_HUD_OPACITY, 0.96f).coerceIn(0.45f, 1.0f)
        set(value) = prefs.edit().putFloat(KEY_HUD_OPACITY, value).apply()

    fun savePosition(isLandscape: Boolean, x: Int, y: Int) {
        val suffix = if (isLandscape) "land" else "port"
        prefs.edit()
            .putInt("hud_x_$suffix", x)
            .putInt("hud_y_$suffix", y)
            .apply()
    }

    fun getPosition(isLandscape: Boolean, defaultX: Int, defaultY: Int): Pair<Int, Int> {
        val suffix = if (isLandscape) "land" else "port"
        return Pair(
            prefs.getInt("hud_x_$suffix", defaultX),
            prefs.getInt("hud_y_$suffix", defaultY)
        )
    }

    fun saveCustomRoi(platformId: String, isLandscape: Boolean, roi: RectF) {
        val key = roiKey(platformId, isLandscape)
        prefs.edit()
            .putString(key, "${roi.left},${roi.top},${roi.right},${roi.bottom}")
            .apply()
    }

    fun getCustomRoi(platformId: String, isLandscape: Boolean): RectF? {
        val raw = prefs.getString(roiKey(platformId, isLandscape), null) ?: return null
        val parts = raw.split(",")
        if (parts.size != 4) return null
        return runCatching {
            val l = parts[0].toFloat().coerceIn(0f, 0.9f)
            val t = parts[1].toFloat().coerceIn(0f, 0.9f)
            val r = parts[2].toFloat().coerceIn(l + 0.08f, 1f)
            val b = parts[3].toFloat().coerceIn(t + 0.08f, 1f)
            RectF(l, t, r, b)
        }.getOrNull()
    }

    fun clearCustomRoi(platformId: String, isLandscape: Boolean) {
        prefs.edit().remove(roiKey(platformId, isLandscape)).apply()
    }

    private fun roiKey(platformId: String, isLandscape: Boolean): String =
        "roi_${platformId}_${if (isLandscape) "land" else "port"}"

    companion object {
        private const val KEY_PLATFORM_ID = "selected_platform_id"
        private const val KEY_TTS_ENABLED = "tts_enabled"
        private const val KEY_AUTO_INTERVAL = "auto_scan_interval_ms"
        private const val KEY_HUD_OPACITY = "hud_opacity"
    }
}
