#!/bin/bash
set -e

echo "Installing AI Vision Terminal v4.0 (Android 15 / API 35)..."
mkdir -p app/src/main/java/com/aivision/terminal
mkdir -p app/src/main/res/layout
mkdir -p app/src/main/res/drawable
mkdir -p app/src/main/res/values
mkdir -p .github/workflows

cat << 'EOF_AIVISION' > app/src/main/java/com/aivision/terminal/OverlayPreferences.kt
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
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/java/com/aivision/terminal/TradingPlatformProfile.kt
package com.aivision.terminal

import android.graphics.RectF

data class TradingPlatformProfile(
    val id: String,
    val displayName: String,
    val packageName: String,
    val portraitRoi: RectF,
    val landscapeRoi: RectF
) {
    fun resolveRoi(isLandscape: Boolean, prefs: OverlayPreferences): RectF {
        return prefs.getCustomRoi(id, isLandscape) ?: if (isLandscape) landscapeRoi else portraitRoi
    }

    companion object {
        val ALL: List<TradingPlatformProfile> = listOf(
            TradingPlatformProfile(
                id = "universal",
                displayName = "تلقائي شامل",
                packageName = "*",
                portraitRoi = RectF(0.03f, 0.16f, 0.83f, 0.78f),
                landscapeRoi = RectF(0.04f, 0.12f, 0.86f, 0.84f)
            ),
            TradingPlatformProfile(
                id = "tradingview",
                displayName = "TradingView",
                packageName = "com.tradingview.tradingviewapp",
                portraitRoi = RectF(0.02f, 0.14f, 0.83f, 0.80f),
                landscapeRoi = RectF(0.05f, 0.10f, 0.89f, 0.86f)
            ),
            TradingPlatformProfile(
                id = "mt5",
                displayName = "MetaTrader 5",
                packageName = "net.metaquotes.metatrader5",
                portraitRoi = RectF(0.02f, 0.13f, 0.84f, 0.81f),
                landscapeRoi = RectF(0.03f, 0.11f, 0.88f, 0.86f)
            ),
            TradingPlatformProfile(
                id = "mt4",
                displayName = "MetaTrader 4",
                packageName = "net.metaquotes.metatrader4",
                portraitRoi = RectF(0.02f, 0.14f, 0.84f, 0.81f),
                landscapeRoi = RectF(0.03f, 0.12f, 0.88f, 0.86f)
            ),
            TradingPlatformProfile(
                id = "binance",
                displayName = "Binance",
                packageName = "com.binance.dev",
                portraitRoi = RectF(0.02f, 0.18f, 0.85f, 0.74f),
                landscapeRoi = RectF(0.03f, 0.14f, 0.89f, 0.82f)
            ),
            TradingPlatformProfile(
                id = "bybit",
                displayName = "Bybit",
                packageName = "com.bybit.app",
                portraitRoi = RectF(0.02f, 0.18f, 0.84f, 0.74f),
                landscapeRoi = RectF(0.03f, 0.14f, 0.88f, 0.82f)
            ),
            TradingPlatformProfile(
                id = "okx",
                displayName = "OKX",
                packageName = "com.okinc.okex.gp",
                portraitRoi = RectF(0.02f, 0.17f, 0.84f, 0.74f),
                landscapeRoi = RectF(0.03f, 0.13f, 0.89f, 0.82f)
            ),
            TradingPlatformProfile(
                id = "pocket_option",
                displayName = "Pocket Option",
                packageName = "com.pocketoption.trading",
                portraitRoi = RectF(0.01f, 0.22f, 0.84f, 0.63f),
                landscapeRoi = RectF(0.03f, 0.11f, 0.83f, 0.87f)
            ),
            TradingPlatformProfile(
                id = "quotex",
                displayName = "Quotex",
                packageName = "io.quotex.app",
                portraitRoi = RectF(0.01f, 0.20f, 0.83f, 0.64f),
                landscapeRoi = RectF(0.03f, 0.11f, 0.82f, 0.86f)
            ),
            TradingPlatformProfile(
                id = "olymptrade",
                displayName = "Olymp Trade",
                packageName = "com.ticno.olymptrade",
                portraitRoi = RectF(0.01f, 0.21f, 0.83f, 0.64f),
                landscapeRoi = RectF(0.03f, 0.11f, 0.83f, 0.86f)
            ),
            TradingPlatformProfile(
                id = "exness",
                displayName = "Exness Trade",
                packageName = "com.exness.android.pa",
                portraitRoi = RectF(0.02f, 0.16f, 0.84f, 0.76f),
                landscapeRoi = RectF(0.03f, 0.12f, 0.87f, 0.84f)
            )
        )

        fun byId(id: String): TradingPlatformProfile =
            ALL.firstOrNull { it.id == id } ?: ALL.first()

        fun nextAfter(currentId: String): TradingPlatformProfile {
            val idx = ALL.indexOfFirst { it.id == currentId }
            return ALL[(idx + 1) % ALL.size]
        }
    }
}
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/java/com/aivision/terminal/ChartAnalyzer.kt
package com.aivision.terminal

import android.graphics.Bitmap
import android.graphics.Color
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

object ChartAnalyzer {

    data class CandleSlice(
        val xCenter: Float,
        val highY: Float,
        val lowY: Float,
        val isBull: Boolean,
        val pixelDensity: Float
    )

    data class Result(
        val signalText: String,
        val spokenText: String,
        val signalBackground: Int,
        val score: Int,
        val bullishCandles: Int,
        val bearishCandles: Int,
        val detectedTheme: String,
        val supportText: String,
        val resistanceText: String,
        val trendText: String,
        val regimeText: String,
        val patternText: String,
        val conflict: String?,
        val breakdown: String
    )

    fun analyze(bitmap: Bitmap, platform: TradingPlatformProfile): Result {
        val w = bitmap.width
        val h = bitmap.height
        if (w < 16 || h < 16) {
            return emptyResult("منطقة التحليل صغيرة جدًا", "داكن")
        }

        // 1. Sample background luminance (adapts to dark & light trading themes)
        val step = max(1, min(w, h) / 36)
        var lumSum = 0.0
        var lumCount = 0
        val pixels = IntArray(w * h)
        bitmap.getPixels(pixels, 0, w, 0, 0, w, h)

        var y = 0
        while (y < h) {
            var x = 0
            while (x < w) {
                val c = pixels[y * w + x]
                val lum = 0.299 * Color.red(c) + 0.587 * Color.green(c) + 0.114 * Color.blue(c)
                lumSum += lum
                lumCount++
                x += step
            }
            y += step
        }
        val avgLum = if (lumCount > 0) lumSum / lumCount else 20.0
        val isLightBg = avgLum > 145.0
        val themeLabel = if (isLightBg) "فاتح" else "داكن"

        // 2. Column projection HSV clustering
        val colBull = IntArray(w)
        val colBear = IntArray(w)
        val colMinY = IntArray(w) { h }
        val colMaxY = IntArray(w) { -1 }
        val yHist = IntArray(h)
        val hsv = FloatArray(3)

        var bullishPixels = 0
        var bearishPixels = 0
        val xStride = if (w > 720) 2 else 1
        val yStride = if (h > 420) 2 else 1

        var cx = 0
        while (cx < w) {
            var cy = 0
            while (cy < h) {
                val px = pixels[cy * w + cx]
                Color.colorToHSV(px, hsv)
                val hue = hsv[0]
                val sat = hsv[1]
                val value = hsv[2]
                val r = Color.red(px)
                val g = Color.green(px)
                val b = Color.blue(px)

                val validSatVal = sat >= 0.24f && if (isLightBg) value in 0.14f..0.94f else value >= 0.22f
                if (validSatVal) {
                    val isBull = hue in 82f..192f && g >= r * 0.95f
                    val isBear = (hue >= 325f || hue <= 26f) && r >= g * 1.15f && r >= b * 1.05f
                    if (isBull) {
                        bullishPixels++
                        colBull[cx]++
                        if (cy < colMinY[cx]) colMinY[cx] = cy
                        if (cy > colMaxY[cx]) colMaxY[cx] = cy
                        yHist[cy]++
                    } else if (isBear) {
                        bearishPixels++
                        colBear[cx]++
                        if (cy < colMinY[cx]) colMinY[cx] = cy
                        if (cy > colMaxY[cx]) colMaxY[cx] = cy
                        yHist[cy]++
                    }
                }
                cy += yStride
            }
            cx += xStride
        }

        val totalCandlePixels = bullishPixels + bearishPixels
        if (totalCandlePixels < 40) {
            return emptyResult("لم يتم العثور على شموع واضحة — اضبط منطقة القص", themeLabel)
        }

        // 3. Reconstruct discrete candlestick slices from horizontal runs (step by xStride)
        val candles = mutableListOf<CandleSlice>()
        val minRun = max(2, h / 140)
        var inCandle = false
        var startX = 0
        var endX = 0
        var runBull = 0
        var runBear = 0
        var runMinY = h
        var runMaxY = -1
        var gap = 0
        val mergeGap = xStride * 2

        var sx = 0
        while (sx < w) {
            val active = (colBull[sx] + colBear[sx]) >= minRun
            if (active) {
                if (!inCandle) {
                    inCandle = true
                    startX = sx
                    endX = sx + xStride
                    runBull = colBull[sx]
                    runBear = colBear[sx]
                    runMinY = colMinY[sx]
                    runMaxY = colMaxY[sx]
                } else {
                    endX = sx + xStride
                    runBull += colBull[sx]
                    runBear += colBear[sx]
                    if (colMinY[sx] < runMinY) runMinY = colMinY[sx]
                    if (colMaxY[sx] > runMaxY) runMaxY = colMaxY[sx]
                }
                gap = 0
            } else if (inCandle) {
                gap += xStride
                if (gap >= mergeGap) {
                    val span = max(xStride, endX - startX)
                    if (runMaxY > runMinY) {
                        val density = (runBull + runBear).toFloat() / max(1, span * (runMaxY - runMinY))
                        candles.add(
                            CandleSlice(
                                xCenter = (startX + endX) / 2f / w,
                                highY = runMinY.toFloat() / h,
                                lowY = runMaxY.toFloat() / h,
                                isBull = runBull >= runBear,
                                pixelDensity = density
                            )
                        )
                    }
                    inCandle = false
                    gap = 0
                }
            }
            sx += xStride
        }
        if (inCandle && runMaxY > runMinY) {
            val span = max(xStride, endX - startX)
            candles.add(
                CandleSlice(
                    xCenter = (startX + endX) / 2f / w,
                    highY = runMinY.toFloat() / h,
                    lowY = runMaxY.toFloat() / h,
                    isBull = runBull >= runBear,
                    pixelDensity = (runBull + runBear).toFloat() / max(1, span * (runMaxY - runMinY))
                )
            )
        }

        val bullCount = candles.count { it.isBull }
        val bearCount = candles.size - bullCount

        // 4. Support & Resistance level percentages inside chart box
        var resY = (h * 0.15f).toInt()
        var supY = (h * 0.85f).toInt()
        for (yy in 0 until h) {
            if (yHist[yy] >= 3) { resY = yy; break }
        }
        for (yy in h - 1 downTo 0) {
            if (yHist[yy] >= 3) { supY = yy; break }
        }
        val resRatio = (resY.toFloat() / h).coerceIn(0.05f, 0.48f)
        val supRatio = (supY.toFloat() / h).coerceIn(0.52f, 0.95f)

        // 5. Trend slope & recent momentum
        val mids = candles.map { (it.highY + it.lowY) / 2f }
        var trendSlope = 0f
        if (mids.size >= 4) {
            val split = mids.size / 2
            val early = mids.subList(0, split).average().toFloat()
            val late = mids.subList(split, mids.size).average().toFloat()
            trendSlope = early - late
        }

        val recentSize = max(3, (candles.size * 0.35f).toInt())
        val recent = if (candles.size >= recentSize) candles.takeLast(recentSize) else candles
        val recentBull = recent.count { it.isBull }
        val recentBear = recent.size - recentBull
        val recentRatio = if (recent.isNotEmpty()) (recentBull - recentBear).toFloat() / recent.size else 0f
        val pixelRatio = (bullishPixels - bearishPixels).toFloat() / totalCandlePixels
        val momentum = (recentRatio * 0.6f + pixelRatio * 0.25f + trendSlope * 2.2f).coerceIn(-1f, 1f)

        // 6. Pattern detection
        var pattern = "استمرار طبيعي"
        if (candles.size >= 2) {
            val last = candles.last()
            val prev = candles[candles.size - 2]
            val lastRange = max(0.01f, last.lowY - last.highY)
            val prevRange = max(0.01f, prev.lowY - prev.highY)
            pattern = when {
                last.isBull && !prev.isBull && lastRange > prevRange * 1.15f -> "ابتلاع شرائي"
                !last.isBull && prev.isBull && lastRange > prevRange * 1.15f -> "ابتلاع بيعي"
                last.pixelDensity < 0.32f && lastRange > 0.08f -> if (last.isBull) "مطرقة شرائية" else "شهاب بيعي"
                lastRange < 0.045f -> "دوجي / تردد"
                candles.size >= 3 && candles.takeLast(3).all { it.isBull } -> "3 شموع صاعدة"
                candles.size >= 3 && candles.takeLast(3).all { !it.isBull } -> "3 شموع هابطة"
                else -> "حركة عادية"
            }
        }

        val lastMid = mids.lastOrNull() ?: 0.5f
        val conflict = when {
            trendSlope > 0.09f && recentRatio < -0.35f -> "تضارب: اتجاه صاعد مع زخم أخير هابط"
            trendSlope < -0.09f && recentRatio > 0.35f -> "تضارب: اتجاه هابط مع ارتداد صاعد"
            momentum > 0.25f && abs(lastMid - resRatio) < 0.055f -> "تحذير: السعر ملاصق لمقاومة"
            momentum < -0.25f && abs(supRatio - lastMid) < 0.055f -> "تحذير: السعر ملاصق لدعم"
            else -> null
        }

        val aligned = (trendSlope >= 0f && recentRatio >= 0f) || (trendSlope <= 0f && recentRatio <= 0f)
        val rawScore = 42 + (abs(momentum) * 42f).roundToInt() +
            (if (aligned) 16 else -10) +
            min(14, candles.size / 3) -
            (if (conflict != null) 12 else 0)
        val score = rawScore.coerceIn(18, 97)

        val (signalText, spoken, bg) = when {
            momentum >= 0.42f && score >= 74 -> Triple("STRONG BUY · شراء قوي", "شراء قوي مؤكد", R.drawable.bg_signal_buy)
            momentum >= 0.16f && score >= 56 -> Triple("BUY · شراء", "إشارة شراء", R.drawable.bg_signal_buy)
            momentum <= -0.42f && score >= 74 -> Triple("STRONG SELL · بيع قوي", "بيع قوي مؤكد", R.drawable.bg_signal_sell)
            momentum <= -0.16f && score >= 56 -> Triple("SELL · بيع", "إشارة بيع", R.drawable.bg_signal_sell)
            else -> Triple("WAIT · انتظار", "", R.drawable.bg_signal_wait)
        }

        val trendText = when {
            trendSlope > 0.07f -> "صاعد ↗"
            trendSlope < -0.07f -> "هابط ↘"
            else -> "عرضي →"
        }
        val regime = when {
            abs(trendSlope) > 0.14f -> "اتجاه قوي"
            abs(trendSlope) > 0.06f -> "زخم متوسط"
            else -> "نطاق عرضي"
        }

        val bullPct = (bullishPixels * 100f / totalCandlePixels).roundToInt()
        val breakdown = "[${platform.displayName}] شراء $bullPct% / بيع ${100 - bullPct}% · شموع: ${candles.size} · ميل: ${"%.1f".format(trendSlope * 100)}%"

        return Result(
            signalText = signalText,
            spokenText = spoken,
            signalBackground = bg,
            score = score,
            bullishCandles = bullCount,
            bearishCandles = bearCount,
            detectedTheme = themeLabel,
            supportText = "دعم: قاع ${((1f - supRatio) * 100).roundToInt()}%",
            resistanceText = "مقاومة: قمة ${((1f - resRatio) * 100).roundToInt()}%",
            trendText = trendText,
            regimeText = regime,
            patternText = pattern,
            conflict = conflict,
            breakdown = breakdown
        )
    }

    private fun emptyResult(msg: String, theme: String) = Result(
        signalText = "WAIT · انتظار",
        spokenText = "",
        signalBackground = R.drawable.bg_signal_wait,
        score = 15,
        bullishCandles = 0,
        bearishCandles = 0,
        detectedTheme = theme,
        supportText = "دعم: --",
        resistanceText = "مقاومة: --",
        trendText = "غير محدد",
        regimeText = "تباين منخفض",
        patternText = "لا يوجد",
        conflict = msg,
        breakdown = "ارفع وضوح الشموع أو أعد تحديد منطقة القص."
    )
}
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/java/com/aivision/terminal/OverlayCropView.kt
package com.aivision.terminal

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.RectF
import android.view.MotionEvent
import android.view.View
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

class OverlayCropView(
    context: Context,
    initialNormalized: RectF,
    private val onConfirm: (RectF) -> Unit,
    private val onCancel: () -> Unit
) : View(context) {

    private val rectNorm = RectF(initialNormalized)
    private val boxPx = RectF()
    private val dimPaint = Paint().apply { color = Color.parseColor("#88000000") }
    private val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.parseColor("#3B82F6")
        style = Paint.Style.STROKE
        strokeWidth = 4f
        pathEffect = DashPathEffect(floatArrayOf(14f, 10f), 0f)
    }
    private val handlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.parseColor("#60A5FA")
        style = Paint.Style.FILL
    }
    private val btnSavePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#2563EB") }
    private val btnCancelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply { color = Color.parseColor("#334155") }
    private val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = 36f
        textAlign = Paint.Align.CENTER
        isFakeBoldText = true
    }

    private val btnSaveRect = RectF()
    private val btnCancelRect = RectF()

    private var dragMode = 0 // 0=none, 1=move, 2=LT, 3=RT, 4=LB, 5=RB
    private var lastX = 0f
    private var lastY = 0f
    private val hitRadius = 56f

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val w = width.toFloat()
        val h = height.toFloat()
        boxPx.set(rectNorm.left * w, rectNorm.top * h, rectNorm.right * w, rectNorm.bottom * h)

        // Dim outside region
        canvas.drawRect(0f, 0f, w, boxPx.top, dimPaint)
        canvas.drawRect(0f, boxPx.bottom, w, h, dimPaint)
        canvas.drawRect(0f, boxPx.top, boxPx.left, boxPx.bottom, dimPaint)
        canvas.drawRect(boxPx.right, boxPx.top, w, boxPx.bottom, dimPaint)

        // Active ROI frame + corner handles
        canvas.drawRect(boxPx, borderPaint)
        val r = 16f
        canvas.drawCircle(boxPx.left, boxPx.top, r, handlePaint)
        canvas.drawCircle(boxPx.right, boxPx.top, r, handlePaint)
        canvas.drawCircle(boxPx.left, boxPx.bottom, r, handlePaint)
        canvas.drawCircle(boxPx.right, boxPx.bottom, r, handlePaint)

        canvas.drawText("اسحب المربع أو الزوايا فوق الشموع فقط", w / 2f, max(90f, boxPx.top - 30f), textPaint)

        // Confirm / Cancel controls
        val bw = min(280f, w * 0.36f)
        val bh = 96f
        val by = min(h - bh - 48f, boxPx.bottom + 36f)
        btnSaveRect.set(w / 2f + 12f, by, w / 2f + 12f + bw, by + bh)
        btnCancelRect.set(w / 2f - 12f - bw, by, w / 2f - 12f, by + bh)

        canvas.drawRoundRect(btnSaveRect, 18f, 18f, btnSavePaint)
        canvas.drawRoundRect(btnCancelRect, 18f, 18f, btnCancelPaint)
        canvas.drawText("حفظ المنطقة", btnSaveRect.centerX(), btnSaveRect.centerY() + 12f, textPaint)
        canvas.drawText("إلغاء", btnCancelRect.centerX(), btnCancelRect.centerY() + 12f, textPaint)
    }

    @SuppressLint("ClickableViewAccessibility")
    override fun onTouchEvent(event: MotionEvent): Boolean {
        val x = event.x
        val y = event.y
        val w = width.toFloat().coerceAtLeast(1f)
        val h = height.toFloat().coerceAtLeast(1f)

        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                if (btnSaveRect.contains(x, y)) {
                    onConfirm(RectF(rectNorm))
                    return true
                }
                if (btnCancelRect.contains(x, y)) {
                    onCancel()
                    return true
                }
                dragMode = when {
                    hypot(x - boxPx.left, y - boxPx.top) < hitRadius -> 2
                    hypot(x - boxPx.right, y - boxPx.top) < hitRadius -> 3
                    hypot(x - boxPx.left, y - boxPx.bottom) < hitRadius -> 4
                    hypot(x - boxPx.right, y - boxPx.bottom) < hitRadius -> 5
                    boxPx.contains(x, y) -> 1
                    else -> 0
                }
                lastX = x
                lastY = y
                return dragMode != 0
            }

            MotionEvent.ACTION_MOVE -> {
                val dx = (x - lastX) / w
                val dy = (y - lastY) / h
                lastX = x
                lastY = y

                val minSize = 0.14f
                when (dragMode) {
                    1 -> {
                        val nw = rectNorm.width()
                        val nh = rectNorm.height()
                        val nl = (rectNorm.left + dx).coerceIn(0f, 1f - nw)
                        val nt = (rectNorm.top + dy).coerceIn(0f, 1f - nh)
                        rectNorm.set(nl, nt, nl + nw, nt + nh)
                    }
                    2 -> {
                        rectNorm.left = (rectNorm.left + dx).coerceIn(0f, rectNorm.right - minSize)
                        rectNorm.top = (rectNorm.top + dy).coerceIn(0f, rectNorm.bottom - minSize)
                    }
                    3 -> {
                        rectNorm.right = (rectNorm.right + dx).coerceIn(rectNorm.left + minSize, 1f)
                        rectNorm.top = (rectNorm.top + dy).coerceIn(0f, rectNorm.bottom - minSize)
                    }
                    4 -> {
                        rectNorm.left = (rectNorm.left + dx).coerceIn(0f, rectNorm.right - minSize)
                        rectNorm.bottom = (rectNorm.bottom + dy).coerceIn(rectNorm.top + minSize, 1f)
                    }
                    5 -> {
                        rectNorm.right = (rectNorm.right + dx).coerceIn(rectNorm.left + minSize, 1f)
                        rectNorm.bottom = (rectNorm.bottom + dy).coerceIn(rectNorm.top + minSize, 1f)
                    }
                }
                invalidate()
                return true
            }

            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                dragMode = 0
                return true
            }
        }
        return super.onTouchEvent(event)
    }
}
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/java/com/aivision/terminal/MainActivity.kt
package com.aivision.terminal

import android.Manifest
import android.app.Activity
import android.content.Intent
import android.content.pm.PackageManager
import android.media.projection.MediaProjectionConfig
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import android.view.View
import android.widget.AdapterView
import android.widget.ArrayAdapter
import android.widget.Button
import android.widget.Spinner
import android.widget.TextView
import android.widget.Toast
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.appcompat.app.AppCompatActivity
import androidx.core.content.ContextCompat

class MainActivity : AppCompatActivity() {

    private lateinit var tvStatus: TextView
    private lateinit var tvPermHint: TextView
    private lateinit var spinnerPlatform: Spinner
    private lateinit var prefs: OverlayPreferences

    private val screenCaptureLauncher =
        registerForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
            if (result.resultCode == Activity.RESULT_OK && result.data != null) {
                val serviceIntent = Intent(this, OverlayService::class.java).apply {
                    action = OverlayService.ACTION_START_PROJECTION
                    putExtra(OverlayService.EXTRA_RESULT_CODE, result.resultCode)
                    putExtra(OverlayService.EXTRA_RESULT_DATA, result.data)
                    putExtra(OverlayService.EXTRA_PLATFORM_ID, prefs.selectedPlatformId)
                }
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                    startForegroundService(serviceIntent)
                } else {
                    startService(serviceIntent)
                }
                updateStatusLabel(true)
            } else {
                Toast.makeText(this, "تم إلغاء إذن التقاط الشاشة", Toast.LENGTH_SHORT).show()
            }
        }

    private val notifPermLauncher =
        registerForActivityResult(ActivityResultContracts.RequestPermission()) { isGranted ->
            if (!isGranted) {
                Toast.makeText(this, "يُنصح بتفعيل الإشعارات لإبقاء الخدمة مستقرة", Toast.LENGTH_SHORT).show()
            }
            refreshPermissionHint()
        }

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContentView(R.layout.activity_main)
        prefs = OverlayPreferences(this)

        tvStatus = findViewById(R.id.tvStatus)
        tvPermHint = findViewById(R.id.tvPermHint)
        spinnerPlatform = findViewById(R.id.spinnerPlatform)

        setupPlatformSpinner()
        requestNotificationPermissionIfNeeded()

        findViewById<Button>(R.id.btnOverlayPerm).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                val intent = Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName")
                )
                startActivity(intent)
            } else {
                Toast.makeText(this, "إذن الظهور فوق التطبيقات مفعّل بالفعل", Toast.LENGTH_SHORT).show()
            }
        }

        findViewById<Button>(R.id.btnBatteryPerm).setOnClickListener {
            val pm = getSystemService(POWER_SERVICE) as PowerManager
            if (!pm.isIgnoringBatteryOptimizations(packageName)) {
                val intent = Intent(
                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                    Uri.parse("package:$packageName")
                )
                runCatching { startActivity(intent) }
            } else {
                Toast.makeText(this, "التطبيق مستثنى من تحسين البطارية بالفعل", Toast.LENGTH_SHORT).show()
            }
        }

        findViewById<Button>(R.id.btnStartHud).setOnClickListener {
            if (!Settings.canDrawOverlays(this)) {
                Toast.makeText(this, "فعّل إذن الظهور فوق التطبيقات أولًا", Toast.LENGTH_SHORT).show()
                return@setOnClickListener
            }
            val mgr = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            val captureIntent = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                mgr.createScreenCaptureIntent(MediaProjectionConfig.createConfigForDefaultDisplay())
            } else {
                mgr.createScreenCaptureIntent()
            }
            screenCaptureLauncher.launch(captureIntent)
        }

        findViewById<Button>(R.id.btnStopHud).setOnClickListener {
            stopService(Intent(this, OverlayService::class.java))
            updateStatusLabel(false)
        }
    }

    override fun onResume() {
        super.onResume()
        updateStatusLabel(OverlayService.isRunning)
        refreshPermissionHint()
    }

    private fun setupPlatformSpinner() {
        val names = TradingPlatformProfile.ALL.map { it.displayName }
        val adapter = ArrayAdapter(this, android.R.layout.simple_spinner_dropdown_item, names)
        spinnerPlatform.adapter = adapter
        val savedIdx = TradingPlatformProfile.ALL.indexOfFirst { it.id == prefs.selectedPlatformId }
        if (savedIdx >= 0) spinnerPlatform.setSelection(savedIdx)

        spinnerPlatform.onItemSelectedListener = object : AdapterView.OnItemSelectedListener {
            override fun onItemSelected(parent: AdapterView<*>?, view: View?, position: Int, id: Long) {
                val chosen = TradingPlatformProfile.ALL[position]
                prefs.selectedPlatformId = chosen.id
                if (OverlayService.isRunning) {
                    val i = Intent(this@MainActivity, OverlayService::class.java).apply {
                        action = OverlayService.ACTION_SET_PLATFORM
                        putExtra(OverlayService.EXTRA_PLATFORM_ID, chosen.id)
                    }
                    startService(i)
                }
            }
            override fun onNothingSelected(parent: AdapterView<*>?) {}
        }
    }

    private fun updateStatusLabel(running: Boolean) {
        val platform = TradingPlatformProfile.byId(prefs.selectedPlatformId).displayName
        tvStatus.text = if (running) {
            "الحالة: النافذة العائمة تعمل فوق ($platform)"
        } else {
            "الحالة: متوقف"
        }
    }

    private fun refreshPermissionHint() {
        val overlayOk = Settings.canDrawOverlays(this)
        val notifOk = Build.VERSION.SDK_INT < Build.VERSION_CODES.TIRAMISU ||
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS) ==
            PackageManager.PERMISSION_GRANTED
        tvPermHint.text = "الظهور فوق التطبيقات: ${if (overlayOk) "مفعّل" else "مطلوب"} · الإشعارات: ${if (notifOk) "مفعّلة" else "مطلوبة"}"
    }

    private fun requestNotificationPermissionIfNeeded() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            if (ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
            ) {
                notifPermLauncher.launch(Manifest.permission.POST_NOTIFICATIONS)
            }
        }
    }
}
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/java/com/aivision/terminal/OverlayService.kt
package com.aivision.terminal

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Intent
import android.content.pm.ServiceInfo
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.hardware.display.VirtualDisplay
import android.media.ImageReader
import android.media.projection.MediaProjection
import android.media.projection.MediaProjectionManager
import android.os.Build
import android.os.Handler
import android.os.HandlerThread
import android.os.IBinder
import android.os.Looper
import android.speech.tts.TextToSpeech
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.LayoutInflater
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.WindowManager
import android.view.animation.DecelerateInterpolator
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import android.widget.Toast
import androidx.core.app.NotificationCompat
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.abs

class OverlayService : Service() {

    companion object {
        const val CHANNEL_ID = "ai_vision_channel_v40"
        const val NOTIF_ID = 1001
        const val EXTRA_RESULT_CODE = "result_code"
        const val EXTRA_RESULT_DATA = "result_data"
        const val EXTRA_PLATFORM_ID = "platform_id"

        const val ACTION_START_PROJECTION = "com.aivision.terminal.START_PROJECTION"
        const val ACTION_SCAN_NOW = "com.aivision.terminal.SCAN_NOW"
        const val ACTION_UNLOCK_TOUCH = "com.aivision.terminal.UNLOCK_TOUCH"
        const val ACTION_SET_PLATFORM = "com.aivision.terminal.SET_PLATFORM"
        const val ACTION_STOP = "com.aivision.terminal.STOP"

        @Volatile
        var isRunning: Boolean = false
    }

    private lateinit var prefs: OverlayPreferences
    private lateinit var windowManager: WindowManager
    private lateinit var hudView: View
    private lateinit var hudPanel: LinearLayout
    private lateinit var hudBubble: LinearLayout
    private lateinit var dragHandle: LinearLayout
    private lateinit var params: WindowManager.LayoutParams

    private var cropView: OverlayCropView? = null
    private lateinit var tvPlatformTitle: TextView
    private lateinit var tvBubbleText: TextView
    private lateinit var bubbleDot: View
    private lateinit var tvSignalPill: TextView
    private lateinit var tvScore: TextView
    private lateinit var progressScore: ProgressBar
    private lateinit var tvCandlePixels: TextView
    private lateinit var tvThemeDetected: TextView
    private lateinit var tvSupport: TextView
    private lateinit var tvResistance: TextView
    private lateinit var tvTrend: TextView
    private lateinit var tvRegime: TextView
    private lateinit var tvConflictWarning: TextView
    private lateinit var tvBreakdown: TextView
    private lateinit var tvUpdated: TextView
    private lateinit var viewPulse: View
    private lateinit var btnAutoScan: TextView
    private lateinit var btnTtsToggle: TextView
    private lateinit var btnLock: TextView

    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private var screenW = 0
    private var screenH = 0
    private var screenDpi = 0

    private val mainHandler = Handler(Looper.getMainLooper())
    private lateinit var workerThread: HandlerThread
    private lateinit var workerHandler: Handler
    private val isScanning = AtomicBoolean(false)
    private val timeFormat = SimpleDateFormat("HH:mm:ss", Locale.US)

    private var tts: TextToSpeech? = null
    private var activePlatform: TradingPlatformProfile = TradingPlatformProfile.ALL.first()
    private var autoScanEnabled = false
    private var isTouchLocked = false
    private var isMinimized = false
    private var signalLockUntil = 0L
    private var lastLockedSignal = "WAIT"

    private val autoScanRunnable = object : Runnable {
        override fun run() {
            if (autoScanEnabled) {
                triggerScan(fullScreen = false)
                mainHandler.postDelayed(this, prefs.autoScanIntervalMs)
            }
        }
    }

    private val projectionCallback = object : MediaProjection.Callback() {
        override fun onStop() {
            mainHandler.post {
                autoScanEnabled = false
                mainHandler.removeCallbacks(autoScanRunnable)
                releaseCaptureResources()
                toast("توقفت جلسة التقاط الشاشة من النظام")
                stopSelf()
            }
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        isRunning = true
        prefs = OverlayPreferences(this)
        activePlatform = TradingPlatformProfile.byId(prefs.selectedPlatformId)

        workerThread = HandlerThread("ChartVisionWorkerV40").apply { start() }
        workerHandler = Handler(workerThread.looper)

        createNotificationChannel()
        val notif = buildNotification()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(NOTIF_ID, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(NOTIF_ID, notif)
        }

        tts = TextToSpeech(this) { status ->
            if (status == TextToSpeech.SUCCESS) {
                tts?.language = Locale("ar")
            }
        }

        initWindow()
        initViews()
        attachDrag(dragHandle, allowTapToExpand = false)
        attachDrag(hudBubble, allowTapToExpand = true)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        when (intent?.action) {
            ACTION_STOP -> {
                stopSelf()
                return START_NOT_STICKY
            }
            ACTION_SCAN_NOW -> {
                triggerScan(fullScreen = false)
                return START_NOT_STICKY
            }
            ACTION_UNLOCK_TOUCH -> {
                setTouchLock(false)
                return START_NOT_STICKY
            }
            ACTION_SET_PLATFORM -> {
                intent.getStringExtra(EXTRA_PLATFORM_ID)?.let { switchPlatform(it) }
                return START_NOT_STICKY
            }
        }

        if (intent != null) {
            intent.getStringExtra(EXTRA_PLATFORM_ID)?.let { switchPlatform(it) }
            val code = intent.getIntExtra(EXTRA_RESULT_CODE, 0)
            val data = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                intent.getParcelableExtra(EXTRA_RESULT_DATA, Intent::class.java)
            } else {
                @Suppress("DEPRECATION")
                intent.getParcelableExtra(EXTRA_RESULT_DATA)
            }
            if (code != 0 && data != null) {
                setupProjection(code, data)
            }
        }
        return START_NOT_STICKY
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        refreshScreenMetrics()
        recreateVirtualDisplayIfReady()
        val isLand = isLandscape()
        val (savedX, savedY) = prefs.getPosition(isLand, 20, 120)
        params.x = savedX.coerceIn(0, (screenW - dpToPx(120)).coerceAtLeast(0))
        params.y = savedY.coerceIn(0, (screenH - dpToPx(64)).coerceAtLeast(0))
        runCatching { windowManager.updateViewLayout(hudView, params) }
    }

    override fun onDestroy() {
        isRunning = false
        autoScanEnabled = false
        mainHandler.removeCallbacksAndMessages(null)
        removeCropOverlay()
        releaseCaptureResources()
        workerThread.quitSafely()
        if (::hudView.isInitialized) {
            runCatching { windowManager.removeView(hudView) }
        }
        tts?.stop()
        tts?.shutdown()
        super.onDestroy()
    }

    private fun isLandscape(): Boolean =
        resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                CHANNEL_ID,
                getString(R.string.notif_channel_name),
                NotificationManager.IMPORTANCE_LOW
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(ch)
        }
    }

    private fun actionPendingIntent(action: String, reqCode: Int): PendingIntent {
        val i = Intent(this, OverlayService::class.java).apply { this.action = action }
        return PendingIntent.getService(this, reqCode, i, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }

    private fun buildNotification(): Notification {
        val openApp = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java), PendingIntent.FLAG_IMMUTABLE
        )
        return NotificationCompat.Builder(this, CHANNEL_ID)
            .setContentTitle("AI Vision Terminal · ${activePlatform.displayName}")
            .setContentText(if (isTouchLocked) "النافذة مقفلة للضغط من خلالها — اضغط إلغاء القفل" else "النافذة العائمة نشطة فوق التطبيقات")
            .setSmallIcon(android.R.drawable.ic_menu_view)
            .setContentIntent(openApp)
            .setOngoing(true)
            .addAction(0, "مسح الآن", actionPendingIntent(ACTION_SCAN_NOW, 1))
            .addAction(0, "إلغاء القفل", actionPendingIntent(ACTION_UNLOCK_TOUCH, 2))
            .addAction(0, "إيقاف", actionPendingIntent(ACTION_STOP, 3))
            .build()
    }

    private fun updateNotification() {
        val nm = getSystemService(NOTIFICATION_SERVICE) as NotificationManager
        nm.notify(NOTIF_ID, buildNotification())
    }

    private fun overlayWindowType(): Int =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        else @Suppress("DEPRECATION") WindowManager.LayoutParams.TYPE_PHONE

    private fun initWindow() {
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        refreshScreenMetrics()
        val inflater = getSystemService(LAYOUT_INFLATER_SERVICE) as LayoutInflater
        hudView = inflater.inflate(R.layout.overlay_hud, null)

        val (savedX, savedY) = prefs.getPosition(isLandscape(), 20, 140)
        params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = savedX
            y = savedY
        }
        windowManager.addView(hudView, params)
        hudView.alpha = prefs.hudOpacity
    }

    private fun initViews() {
        hudPanel = hudView.findViewById(R.id.hudPanel)
        hudBubble = hudView.findViewById(R.id.hudBubble)
        dragHandle = hudView.findViewById(R.id.dragHandle)
        tvPlatformTitle = hudView.findViewById(R.id.tvPlatformTitle)
        tvBubbleText = hudView.findViewById(R.id.tvBubbleText)
        bubbleDot = hudView.findViewById(R.id.bubbleDot)
        tvSignalPill = hudView.findViewById(R.id.tvSignalPill)
        tvScore = hudView.findViewById(R.id.tvScore)
        progressScore = hudView.findViewById(R.id.progressScore)
        tvCandlePixels = hudView.findViewById(R.id.tvCandlePixels)
        tvThemeDetected = hudView.findViewById(R.id.tvThemeDetected)
        tvSupport = hudView.findViewById(R.id.tvSupport)
        tvResistance = hudView.findViewById(R.id.tvResistance)
        tvTrend = hudView.findViewById(R.id.tvTrend)
        tvRegime = hudView.findViewById(R.id.tvRegime)
        tvConflictWarning = hudView.findViewById(R.id.tvConflictWarning)
        tvBreakdown = hudView.findViewById(R.id.tvBreakdown)
        tvUpdated = hudView.findViewById(R.id.tvUpdated)
        viewPulse = hudView.findViewById(R.id.viewPulse)
        btnAutoScan = hudView.findViewById(R.id.btnAutoScan)
        btnTtsToggle = hudView.findViewById(R.id.btnTtsToggle)
        btnLock = hudView.findViewById(R.id.btnLock)

        tvPlatformTitle.text = "AI Vision · ${activePlatform.displayName}"
        btnTtsToggle.text = if (prefs.ttsEnabled) "صوت: ON" else "صوت: OFF"

        hudView.findViewById<View>(R.id.btnClose).setOnClickListener { stopSelf() }
        hudView.findViewById<View>(R.id.btnMin).setOnClickListener { toggleMinimize(true) }
        hudView.findViewById<View>(R.id.btnScanChart).setOnClickListener { triggerScan(fullScreen = false) }
        hudView.findViewById<View>(R.id.btnScanScreen).setOnClickListener { triggerScan(fullScreen = true) }
        hudView.findViewById<View>(R.id.btnPlatformCycle).setOnClickListener {
            val next = TradingPlatformProfile.nextAfter(activePlatform.id)
            switchPlatform(next.id)
            toast("المنصة: ${next.displayName}")
        }
        hudView.findViewById<View>(R.id.btnCalibrateRoi).setOnClickListener { showCropOverlay() }
        hudView.findViewById<View>(R.id.btnOpacity).setOnClickListener {
            val next = when {
                prefs.hudOpacity > 0.88f -> 0.72f
                prefs.hudOpacity > 0.65f -> 0.54f
                else -> 0.96f
            }
            prefs.hudOpacity = next
            hudView.alpha = next
        }
        btnLock.setOnClickListener { setTouchLock(true) }

        btnAutoScan.setOnClickListener {
            mainHandler.removeCallbacks(autoScanRunnable)
            if (!autoScanEnabled) {
                autoScanEnabled = true
                prefs.autoScanIntervalMs = 1000L
                btnAutoScan.text = "حي: 1s"
                toast("بدأ التحليل المباشر فوق المنصة (1 FPS)")
                mainHandler.post(autoScanRunnable)
            } else if (prefs.autoScanIntervalMs <= 1200L) {
                prefs.autoScanIntervalMs = 2000L
                btnAutoScan.text = "حي: 2s"
                mainHandler.post(autoScanRunnable)
            } else if (prefs.autoScanIntervalMs <= 2500L) {
                prefs.autoScanIntervalMs = 4000L
                btnAutoScan.text = "حي: 4s"
                mainHandler.post(autoScanRunnable)
            } else {
                autoScanEnabled = false
                btnAutoScan.text = "تلقائي: OFF"
            }
        }
        btnTtsToggle.setOnClickListener {
            val enabled = !prefs.ttsEnabled
            prefs.ttsEnabled = enabled
            btnTtsToggle.text = if (enabled) "صوت: ON" else "صوت: OFF"
        }
    }

    private fun toggleMinimize(minimize: Boolean) {
        isMinimized = minimize
        hudPanel.visibility = if (minimize) View.GONE else View.VISIBLE
        hudBubble.visibility = if (minimize) View.VISIBLE else View.GONE
        if (minimize) {
            snapToNearestEdge()
        } else {
            val maxX = (screenW - hudView.width).coerceAtLeast(0)
            params.x = params.x.coerceIn(0, maxX)
            runCatching { windowManager.updateViewLayout(hudView, params) }
        }
    }

    private fun setTouchLock(lock: Boolean) {
        isTouchLocked = lock
        params.flags = if (lock) {
            params.flags or WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE
        } else {
            params.flags and WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE.inv()
        }
        btnLock.text = if (lock) "🔒" else "🔓"
        hudView.alpha = if (lock) (prefs.hudOpacity * 0.72f).coerceAtLeast(0.4f) else prefs.hudOpacity
        runCatching { windowManager.updateViewLayout(hudView, params) }
        updateNotification()
        if (lock) {
            toast("تم قفل اللمس — اضغط «إلغاء القفل» من الإشعار للعودة")
        }
    }

    private fun switchPlatform(id: String) {
        activePlatform = TradingPlatformProfile.byId(id)
        prefs.selectedPlatformId = activePlatform.id
        if (::tvPlatformTitle.isInitialized) {
            tvPlatformTitle.text = "AI Vision · ${activePlatform.displayName}"
        }
        updateNotification()
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun attachDrag(target: View, allowTapToExpand: Boolean) {
        val touchSlop = ViewConfiguration.get(this).scaledTouchSlop
        var startX = 0
        var startY = 0
        var downX = 0f
        var downY = 0f
        var moved = false

        target.setOnTouchListener { _, e ->
            when (e.actionMasked) {
                MotionEvent.ACTION_DOWN -> {
                    startX = params.x
                    startY = params.y
                    downX = e.rawX
                    downY = e.rawY
                    moved = false
                    true
                }
                MotionEvent.ACTION_MOVE -> {
                    val dx = e.rawX - downX
                    val dy = e.rawY - downY
                    if (abs(dx) > touchSlop || abs(dy) > touchSlop) {
                        moved = true
                    }
                    val maxX = (screenW - hudView.width.coerceAtLeast(dpToPx(64))).coerceAtLeast(0)
                    val maxY = (screenH - hudView.height.coerceAtLeast(dpToPx(48))).coerceAtLeast(0)
                    params.x = (startX + dx.toInt()).coerceIn(0, maxX)
                    params.y = (startY + dy.toInt()).coerceIn(0, maxY)
                    runCatching { windowManager.updateViewLayout(hudView, params) }
                    true
                }
                MotionEvent.ACTION_UP -> {
                    if (!moved && allowTapToExpand) {
                        toggleMinimize(false)
                    } else {
                        if (isMinimized) snapToNearestEdge()
                        prefs.savePosition(isLandscape(), params.x, params.y)
                    }
                    true
                }
                else -> false
            }
        }
    }

    private fun snapToNearestEdge() {
        val viewW = hudView.width.coerceAtLeast(dpToPx(96))
        val targetX = if (params.x + viewW / 2 < screenW / 2) dpToPx(8) else (screenW - viewW - dpToPx(8)).coerceAtLeast(0)
        ValueAnimator.ofInt(params.x, targetX).apply {
            duration = 180L
            interpolator = DecelerateInterpolator()
            addUpdateListener { anim ->
                params.x = anim.animatedValue as Int
                runCatching { windowManager.updateViewLayout(hudView, params) }
            }
            start()
        }
    }

    private fun showCropOverlay() {
        if (cropView != null) return
        val currentRoi = activePlatform.resolveRoi(isLandscape(), prefs)
        val view = OverlayCropView(
            context = this,
            initialNormalized = currentRoi,
            onConfirm = { newRoi ->
                prefs.saveCustomRoi(activePlatform.id, isLandscape(), newRoi)
                removeCropOverlay()
                toast("تم حفظ منطقة الشارت لمنصة ${activePlatform.displayName}")
            },
            onCancel = { removeCropOverlay() }
        )
        val cropParams = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            overlayWindowType(),
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN,
            PixelFormat.TRANSLUCENT
        )
        cropView = view
        windowManager.addView(view, cropParams)
    }

    private fun removeCropOverlay() {
        cropView?.let { runCatching { windowManager.removeView(it) } }
        cropView = null
    }

    private fun refreshScreenMetrics() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val bounds = windowManager.currentWindowMetrics.bounds
            screenW = bounds.width()
            screenH = bounds.height()
            screenDpi = resources.configuration.densityDpi
        } else {
            val metrics = DisplayMetrics()
            @Suppress("DEPRECATION")
            windowManager.defaultDisplay.getRealMetrics(metrics)
            screenW = metrics.widthPixels
            screenH = metrics.heightPixels
            screenDpi = metrics.densityDpi
        }
    }

    @SuppressLint("WrongConstant")
    private fun setupProjection(resultCode: Int, data: Intent) {
        releaseCaptureResources()
        val mgr = getSystemService(MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val proj = mgr.getMediaProjection(resultCode, data) ?: return
        proj.registerCallback(projectionCallback, mainHandler)
        mediaProjection = proj
        recreateVirtualDisplayIfReady()
        // Auto-start live 1 FPS analysis immediately once VirtualDisplay warms up
        autoScanEnabled = true
        mainHandler.removeCallbacks(autoScanRunnable)
        mainHandler.post {
            if (::btnAutoScan.isInitialized) btnAutoScan.text = "حي: 1s"
        }
        mainHandler.postDelayed(autoScanRunnable, 600L)
    }

    @SuppressLint("WrongConstant")
    private fun recreateVirtualDisplayIfReady() {
        val proj = mediaProjection ?: return
        runCatching { virtualDisplay?.release() }
        runCatching { imageReader?.close() }
        refreshScreenMetrics()
        if (screenW <= 0 || screenH <= 0) return
        val reader = ImageReader.newInstance(screenW, screenH, PixelFormat.RGBA_8888, 2)
        imageReader = reader
        virtualDisplay = proj.createVirtualDisplay(
            "ai_vision_v40_display",
            screenW, screenH, screenDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            reader.surface, null, workerHandler
        )
    }

    private fun releaseCaptureResources() {
        runCatching { virtualDisplay?.release() }
        virtualDisplay = null
        runCatching { imageReader?.close() }
        imageReader = null
        runCatching {
            mediaProjection?.unregisterCallback(projectionCallback)
            mediaProjection?.stop()
        }
        mediaProjection = null
    }

    private fun triggerScan(fullScreen: Boolean) {
        if (mediaProjection == null || imageReader == null) {
            toast("أعد تشغيل الخدمة من التطبيق لتفعيل التقاط الشاشة")
            return
        }
        if (!isScanning.compareAndSet(false, true)) return
        setPulse(true)
        // Fade out cleanly instead of layout-thrashing visibility toggling
        hudView.alpha = 0f
        mainHandler.postDelayed({
            workerHandler.post {
                val rawBitmap = acquireScreenBitmap()
                mainHandler.post {
                    hudView.alpha = if (isTouchLocked) (prefs.hudOpacity * 0.72f) else prefs.hudOpacity
                }
                if (rawBitmap == null) {
                    finishScanError("تعذر التقاط إطار جديد — حرّك الشارت وحاول مجددًا")
                    return@post
                }
                try {
                    val roi = if (fullScreen) {
                        android.graphics.RectF(0.02f, 0.08f, 0.90f, 0.88f)
                    } else {
                        activePlatform.resolveRoi(isLandscape(), prefs)
                    }
                    val left = (rawBitmap.width * roi.left).toInt().coerceIn(0, rawBitmap.width - 1)
                    val top = (rawBitmap.height * roi.top).toInt().coerceIn(0, rawBitmap.height - 1)
                    val cropW = (rawBitmap.width * roi.width()).toInt().coerceIn(1, rawBitmap.width - left)
                    val cropH = (rawBitmap.height * roi.height()).toInt().coerceIn(1, rawBitmap.height - top)

                    val cropped = Bitmap.createBitmap(rawBitmap, left, top, cropW, cropH)
                    val result = try {
                        ChartAnalyzer.analyze(cropped, activePlatform)
                    } finally {
                        cropped.recycle()
                    }
                    mainHandler.post {
                        applyResult(result)
                        setPulse(false)
                        isScanning.set(false)
                    }
                } catch (ex: Exception) {
                    finishScanError("خطأ في التحليل: ${ex.localizedMessage ?: "غير معروف"}")
                } finally {
                    rawBitmap.recycle()
                }
            }
        }, 150L)
    }

    private fun finishScanError(msg: String) {
        mainHandler.post {
            setPulse(false)
            isScanning.set(false)
            toast(msg)
        }
    }

    private fun acquireScreenBitmap(): Bitmap? {
        val reader = imageReader ?: return null
        val image = reader.acquireLatestImage() ?: return null
        return try {
            val plane = image.planes[0]
            val buffer = plane.buffer
            val pixelStride = plane.pixelStride
            val rowStride = plane.rowStride
            val rowPadding = rowStride - pixelStride * screenW
            val paddedW = screenW + rowPadding / pixelStride
            val fullBmp = Bitmap.createBitmap(paddedW, screenH, Bitmap.Config.ARGB_8888)
            fullBmp.copyPixelsFromBuffer(buffer)
            if (rowPadding == 0) {
                fullBmp
            } else {
                val clean = Bitmap.createBitmap(fullBmp, 0, 0, screenW, screenH)
                fullBmp.recycle()
                clean
            }
        } catch (_: Exception) {
            null
        } finally {
            image.close()
        }
    }

    private fun setPulse(active: Boolean) {
        mainHandler.post {
            val color = if (active) Color.parseColor("#3B82F6") else Color.parseColor("#64748B")
            viewPulse.backgroundTintList = ColorStateList.valueOf(color)
        }
    }

    private fun applyResult(r: ChartAnalyzer.Result) {
        val now = System.currentTimeMillis()
        if (prefs.ttsEnabled && r.spokenText.isNotEmpty() && now > signalLockUntil) {
            if (r.signalText != lastLockedSignal) {
                lastLockedSignal = r.signalText
                signalLockUntil = now + 14000L
                tts?.speak(r.spokenText, TextToSpeech.QUEUE_FLUSH, null, "SignalTTS")
            }
        } else if (r.signalText.contains("WAIT")) {
            lastLockedSignal = "WAIT"
        }

        tvSignalPill.text = r.signalText
        tvSignalPill.setBackgroundResource(r.signalBackground)
        tvScore.text = r.score.toString()
        progressScore.progress = r.score
        tvCandlePixels.text = "صاعدة: ${r.bullishCandles} | هابطة: ${r.bearishCandles}"
        tvThemeDetected.text = "الثيم: ${r.detectedTheme}"
        tvSupport.text = r.supportText
        tvResistance.text = r.resistanceText
        tvTrend.text = "الاتجاه: ${r.trendText}"
        tvRegime.text = "النظام: ${r.regimeText} · النمط: ${r.patternText}"
        tvBreakdown.text = r.breakdown
        tvUpdated.text = "آخر مسح: ${timeFormat.format(Date())}"

        val shortCode = when {
            r.signalText.contains("BUY") -> "BUY"
            r.signalText.contains("SELL") -> "SELL"
            else -> "WAIT"
        }
        tvBubbleText.text = "$shortCode ${r.score}%"
        val dotColor = when (shortCode) {
            "BUY" -> Color.parseColor("#22C55E")
            "SELL" -> Color.parseColor("#EF4444")
            else -> Color.parseColor("#94A3B8")
        }
        bubbleDot.backgroundTintList = ColorStateList.valueOf(dotColor)

        if (r.conflict != null) {
            tvConflictWarning.visibility = View.VISIBLE
            tvConflictWarning.text = "تنبيه: ${r.conflict}"
        } else {
            tvConflictWarning.visibility = View.GONE
        }
    }

    private fun dpToPx(dp: Int): Int = (dp * resources.displayMetrics.density).toInt()
    private fun toast(msg: String) = mainHandler.post { Toast.makeText(this, msg, Toast.LENGTH_SHORT).show() }
}
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/AndroidManifest.xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />
    <uses-permission android:name="android.permission.VIBRATE" />

    <application
        android:allowBackup="true"
        android:icon="@android:drawable/ic_menu_view"
        android:label="@string/app_name"
        android:supportsRtl="true"
        android:theme="@style/Theme.Material3.Dark.NoActionBar">

        <activity
            android:name=".MainActivity"
            android:exported="true"
            android:launchMode="singleTop"
            android:configChanges="orientation|screenSize|smallestScreenSize|screenLayout">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".OverlayService"
            android:enabled="true"
            android:exported="false"
            android:stopWithTask="false"
            android:foregroundServiceType="mediaProjection" />
    </application>
</manifest>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/build.gradle.kts
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.aivision.terminal"
    compileSdk = 35

    defaultConfig {
        applicationId = "com.aivision.terminal"
        minSdk = 26
        targetSdk = 35
        versionCode = 6
        versionName = "4.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.15.0")
    implementation("androidx.appcompat:appcompat:1.7.0")
    implementation("com.google.android.material:material:1.12.0")
    implementation("androidx.activity:activity-ktx:1.9.3")
}
EOF_AIVISION

cat << 'EOF_AIVISION' > settings.gradle.kts
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}

rootProject.name = "AIVisionTerminal"
include(":app")
EOF_AIVISION

cat << 'EOF_AIVISION' > build.gradle.kts
plugins {
    id("com.android.application") version "8.7.3" apply false
    id("org.jetbrains.kotlin.android") version "2.0.21" apply false
}
EOF_AIVISION

cat << 'EOF_AIVISION' > gradle.properties
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
kotlin.code.style=official
android.nonTransitiveRClass=true
EOF_AIVISION

cat << 'EOF_AIVISION' > .github/workflows/build-apk.yml
name: Build Android APK

on:
  workflow_dispatch:
  push:
    branches: [ main, master ]

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout repository
        uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v4
        with:
          distribution: 'temurin'
          java-version: '17'

      - name: Setup Gradle
        uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: '8.9'

      - name: Build Debug APK
        run: gradle assembleDebug --no-daemon

      - name: Upload APK artifact
        uses: actions/upload-artifact@v4
        with:
          name: AIVisionTerminal-v4.0-debug
          path: app/build/outputs/apk/debug/app-debug.apk
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/values/strings.xml
<resources>
    <string name="app_name">AI Vision Terminal</string>
    <string name="notif_channel_name">خدمة النافذة العائمة</string>
</resources>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/layout/activity_main.xml
<?xml version="1.0" encoding="utf-8"?>
<ScrollView xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="match_parent"
    android:layout_height="match_parent"
    android:background="#0B0F17"
    android:fillViewport="true">

    <LinearLayout
        android:layout_width="match_parent"
        android:layout_height="wrap_content"
        android:orientation="vertical"
        android:padding="20dp">

        <TextView
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:text="AI Vision Terminal v4.0"
            android:textColor="#F8FAFC"
            android:textSize="24sp"
            android:textStyle="bold" />

        <TextView
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:layout_marginTop="4dp"
            android:text="محلل شارت عائم قابل للسحب يعمل على جميع منصات التداول (Android 15)"
            android:textColor="#94A3B8"
            android:textSize="13sp" />

        <LinearLayout
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:layout_marginTop="20dp"
            android:background="@drawable/bg_hud_card"
            android:orientation="vertical"
            android:padding="16dp">

            <TextView
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:text="المنصة الافتراضية"
                android:textColor="#CBD5E1"
                android:textSize="13sp"
                android:textStyle="bold" />

            <Spinner
                android:id="@+id/spinnerPlatform"
                android:layout_width="match_parent"
                android:layout_height="48dp"
                android:layout_marginTop="8dp"
                android:background="@drawable/bg_btn_subtle"
                android:paddingHorizontal="12dp" />

            <TextView
                android:id="@+id/tvStatus"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="14dp"
                android:text="الحالة: متوقف"
                android:textColor="#E2E8F0"
                android:textSize="14sp"
                android:textStyle="bold" />

            <TextView
                android:id="@+id/tvPermHint"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="4dp"
                android:text="تحقق من إذن الظهور فوق التطبيقات وإذن الإشعارات قبل البدء."
                android:textColor="#94A3B8"
                android:textSize="12sp" />
        </LinearLayout>

        <Button
            android:id="@+id/btnOverlayPerm"
            android:layout_width="match_parent"
            android:layout_height="52dp"
            android:layout_marginTop="18dp"
            android:backgroundTint="#1E293B"
            android:text="1. تفعيل إذن الظهور فوق التطبيقات"
            android:textColor="#F8FAFC" />

        <Button
            android:id="@+id/btnBatteryPerm"
            android:layout_width="match_parent"
            android:layout_height="48dp"
            android:layout_marginTop="10dp"
            android:backgroundTint="#1E293B"
            android:text="2. استثناء التطبيق من تحسين البطارية"
            android:textColor="#CBD5E1" />

        <Button
            android:id="@+id/btnStartHud"
            android:layout_width="match_parent"
            android:layout_height="56dp"
            android:layout_marginTop="16dp"
            android:backgroundTint="#2563EB"
            android:text="تشغيل النافذة العائمة والتقاط الشاشة"
            android:textColor="#FFFFFF"
            android:textStyle="bold" />

        <Button
            android:id="@+id/btnStopHud"
            android:layout_width="match_parent"
            android:layout_height="50dp"
            android:layout_marginTop="10dp"
            android:backgroundTint="#7F1D1D"
            android:text="إيقاف الخدمة وإغلاق النافذة"
            android:textColor="#FEE2E2" />
    </LinearLayout>
</ScrollView>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/layout/overlay_hud.xml
<?xml version="1.0" encoding="utf-8"?>
<FrameLayout xmlns:android="http://schemas.android.com/apk/res/android"
    android:layout_width="wrap_content"
    android:layout_height="wrap_content">

    <!-- Expanded HUD Panel -->
    <LinearLayout
        android:id="@+id/hudPanel"
        android:layout_width="320dp"
        android:layout_height="wrap_content"
        android:background="@drawable/bg_hud_card"
        android:elevation="12dp"
        android:orientation="vertical"
        android:padding="12dp">

        <!-- Dedicated Drag Handle Header -->
        <LinearLayout
            android:id="@+id/dragHandle"
            android:layout_width="match_parent"
            android:layout_height="38dp"
            android:gravity="center_vertical"
            android:orientation="horizontal">

            <View
                android:id="@+id/viewPulse"
                android:layout_width="9dp"
                android:layout_height="9dp"
                android:background="@drawable/bg_pulse_dot" />

            <TextView
                android:id="@+id/tvPlatformTitle"
                android:layout_width="0dp"
                android:layout_height="wrap_content"
                android:layout_marginHorizontal="8dp"
                android:layout_weight="1"
                android:ellipsize="end"
                android:singleLine="true"
                android:text="AI Vision · تلقائي"
                android:textColor="#F8FAFC"
                android:textSize="13sp"
                android:textStyle="bold" />

            <TextView
                android:id="@+id/btnLock"
                android:layout_width="30dp"
                android:layout_height="30dp"
                android:gravity="center"
                android:text="🔓"
                android:textSize="13sp" />

            <TextView
                android:id="@+id/btnOpacity"
                android:layout_width="30dp"
                android:layout_height="30dp"
                android:gravity="center"
                android:text="◐"
                android:textColor="#CBD5E1"
                android:textSize="15sp" />

            <TextView
                android:id="@+id/btnMin"
                android:layout_width="30dp"
                android:layout_height="30dp"
                android:gravity="center"
                android:text="—"
                android:textColor="#E2E8F0"
                android:textSize="16sp"
                android:textStyle="bold" />

            <TextView
                android:id="@+id/btnClose"
                android:layout_width="30dp"
                android:layout_height="30dp"
                android:gravity="center"
                android:text="✕"
                android:textColor="#FCA5A5"
                android:textSize="14sp" />
        </LinearLayout>

        <View
            android:layout_width="match_parent"
            android:layout_height="1dp"
            android:layout_marginVertical="6dp"
            android:background="#1F2A3D" />

        <LinearLayout
            android:id="@+id/hudBody"
            android:layout_width="match_parent"
            android:layout_height="wrap_content"
            android:orientation="vertical">

            <!-- Signal Row -->
            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:gravity="center_vertical"
                android:orientation="horizontal">

                <TextView
                    android:id="@+id/tvSignalPill"
                    android:layout_width="0dp"
                    android:layout_height="wrap_content"
                    android:layout_weight="1"
                    android:background="@drawable/bg_signal_wait"
                    android:gravity="center"
                    android:paddingHorizontal="12dp"
                    android:paddingVertical="7dp"
                    android:text="WAIT · انتظار"
                    android:textColor="#FFFFFF"
                    android:textSize="14sp"
                    android:textStyle="bold" />

                <LinearLayout
                    android:layout_width="wrap_content"
                    android:layout_height="wrap_content"
                    android:layout_marginStart="12dp"
                    android:gravity="center"
                    android:orientation="vertical">

                    <TextView
                        android:id="@+id/tvScore"
                        android:layout_width="wrap_content"
                        android:layout_height="wrap_content"
                        android:fontFamily="monospace"
                        android:text="--"
                        android:textColor="#F8FAFC"
                        android:textSize="22sp"
                        android:textStyle="bold" />

                    <TextView
                        android:layout_width="wrap_content"
                        android:layout_height="wrap_content"
                        android:text="الثقة %"
                        android:textColor="#94A3B8"
                        android:textSize="10sp" />
                </LinearLayout>
            </LinearLayout>

            <ProgressBar
                android:id="@+id/progressScore"
                style="?android:attr/progressBarStyleHorizontal"
                android:layout_width="match_parent"
                android:layout_height="6dp"
                android:layout_marginTop="8dp"
                android:max="100"
                android:progress="0"
                android:progressDrawable="@drawable/progress_score" />

            <!-- Metrics Grid -->
            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="10dp"
                android:orientation="horizontal">

                <TextView
                    android:id="@+id/tvCandlePixels"
                    android:layout_width="0dp"
                    android:layout_height="wrap_content"
                    android:layout_weight="1"
                    android:fontFamily="monospace"
                    android:text="صاعدة: 0 | هابطة: 0"
                    android:textColor="#CBD5E1"
                    android:textSize="11sp" />

                <TextView
                    android:id="@+id/tvThemeDetected"
                    android:layout_width="wrap_content"
                    android:layout_height="wrap_content"
                    android:text="الثيم: --"
                    android:textColor="#94A3B8"
                    android:textSize="11sp" />
            </LinearLayout>

            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="6dp"
                android:orientation="horizontal">

                <TextView
                    android:id="@+id/tvSupport"
                    android:layout_width="0dp"
                    android:layout_height="wrap_content"
                    android:layout_weight="1"
                    android:fontFamily="monospace"
                    android:text="دعم: --"
                    android:textColor="#86EFAC"
                    android:textSize="11sp" />

                <TextView
                    android:id="@+id/tvResistance"
                    android:layout_width="0dp"
                    android:layout_height="wrap_content"
                    android:layout_weight="1"
                    android:fontFamily="monospace"
                    android:gravity="end"
                    android:text="مقاومة: --"
                    android:textColor="#FCA5A5"
                    android:textSize="11sp" />
            </LinearLayout>

            <TextView
                android:id="@+id/tvTrend"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="6dp"
                android:text="الاتجاه: بانتظار أول مسح"
                android:textColor="#E2E8F0"
                android:textSize="12sp" />

            <TextView
                android:id="@+id/tvRegime"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="2dp"
                android:text="النمط: --"
                android:textColor="#94A3B8"
                android:textSize="11sp" />

            <TextView
                android:id="@+id/tvConflictWarning"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="6dp"
                android:background="@drawable/bg_warning_box"
                android:padding="6dp"
                android:textColor="#FCD34D"
                android:textSize="11sp"
                android:visibility="gone" />

            <TextView
                android:id="@+id/tvBreakdown"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="6dp"
                android:text="اسحب النافذة من الشريط العلوي وضعها بعيدًا عن الشموع."
                android:textColor="#64748B"
                android:textSize="10sp" />

            <!-- Primary Action Row -->
            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="10dp"
                android:orientation="horizontal">

                <TextView
                    android:id="@+id/btnScanChart"
                    android:layout_width="0dp"
                    android:layout_height="38dp"
                    android:layout_marginEnd="6dp"
                    android:layout_weight="1"
                    android:background="@drawable/bg_btn_primary"
                    android:gravity="center"
                    android:text="مسح الشارت"
                    android:textColor="#FFFFFF"
                    android:textSize="12sp"
                    android:textStyle="bold" />

                <TextView
                    android:id="@+id/btnScanScreen"
                    android:layout_width="0dp"
                    android:layout_height="38dp"
                    android:layout_weight="1"
                    android:background="@drawable/bg_btn_subtle"
                    android:gravity="center"
                    android:text="مسح كامل"
                    android:textColor="#E2E8F0"
                    android:textSize="12sp" />
            </LinearLayout>

            <!-- Secondary Control Row -->
            <LinearLayout
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="6dp"
                android:orientation="horizontal">

                <TextView
                    android:id="@+id/btnPlatformCycle"
                    android:layout_width="0dp"
                    android:layout_height="34dp"
                    android:layout_marginEnd="4dp"
                    android:layout_weight="1"
                    android:background="@drawable/bg_btn_subtle"
                    android:gravity="center"
                    android:text="تبديل المنصة"
                    android:textColor="#93C5FD"
                    android:textSize="11sp" />

                <TextView
                    android:id="@+id/btnCalibrateRoi"
                    android:layout_width="0dp"
                    android:layout_height="34dp"
                    android:layout_marginEnd="4dp"
                    android:layout_weight="1"
                    android:background="@drawable/bg_btn_subtle"
                    android:gravity="center"
                    android:text="تحديد المنطقة"
                    android:textColor="#CBD5E1"
                    android:textSize="11sp" />

                <TextView
                    android:id="@+id/btnAutoScan"
                    android:layout_width="0dp"
                    android:layout_height="34dp"
                    android:layout_marginEnd="4dp"
                    android:layout_weight="0.9"
                    android:background="@drawable/bg_btn_subtle"
                    android:gravity="center"
                    android:text="تلقائي: OFF"
                    android:textColor="#CBD5E1"
                    android:textSize="10sp" />

                <TextView
                    android:id="@+id/btnTtsToggle"
                    android:layout_width="0dp"
                    android:layout_height="34dp"
                    android:layout_weight="0.8"
                    android:background="@drawable/bg_btn_subtle"
                    android:gravity="center"
                    android:text="صوت: ON"
                    android:textColor="#CBD5E1"
                    android:textSize="10sp" />
            </LinearLayout>

            <TextView
                android:id="@+id/tvUpdated"
                android:layout_width="match_parent"
                android:layout_height="wrap_content"
                android:layout_marginTop="6dp"
                android:fontFamily="monospace"
                android:gravity="center"
                android:text="آخر مسح: --:--:--"
                android:textColor="#64748B"
                android:textSize="10sp" />
        </LinearLayout>
    </LinearLayout>

    <!-- Minimized Draggable Floating Bubble -->
    <LinearLayout
        android:id="@+id/hudBubble"
        android:layout_width="wrap_content"
        android:layout_height="46dp"
        android:background="@drawable/bg_bubble"
        android:elevation="12dp"
        android:gravity="center_vertical"
        android:orientation="horizontal"
        android:paddingHorizontal="14dp"
        android:visibility="gone">

        <View
            android:id="@+id/bubbleDot"
            android:layout_width="8dp"
            android:layout_height="8dp"
            android:background="@drawable/bg_pulse_dot" />

        <TextView
            android:id="@+id/tvBubbleText"
            android:layout_width="wrap_content"
            android:layout_height="wrap_content"
            android:layout_marginStart="8dp"
            android:fontFamily="monospace"
            android:text="AI · --"
            android:textColor="#F8FAFC"
            android:textSize="12sp"
            android:textStyle="bold" />
    </LinearLayout>
</FrameLayout>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_hud_card.xml
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#EB111827" />
    <corners android:radius="14dp" />
    <stroke android:width="1dp" android:color="#263349" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_bubble.xml
<shape xmlns:android="http://schemas.android.com/apk/res/android"
    android:shape="rectangle">
    <solid android:color="#F0161E2E" />
    <corners android:radius="23dp" />
    <stroke android:width="1.5dp" android:color="#3B82F6" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_signal_buy.xml
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#15803D" />
    <corners android:radius="8dp" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_signal_sell.xml
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#B91C1C" />
    <corners android:radius="8dp" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_signal_wait.xml
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#334155" />
    <corners android:radius="8dp" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_btn_primary.xml
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#2563EB" />
    <corners android:radius="8dp" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_btn_subtle.xml
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#1E293B" />
    <corners android:radius="8dp" />
    <stroke android:width="1dp" android:color="#2D3C54" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_warning_box.xml
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">
    <solid android:color="#2A210D" />
    <corners android:radius="6dp" />
    <stroke android:width="1dp" android:color="#B45309" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/bg_pulse_dot.xml
<?xml version="1.0" encoding="utf-8"?>
<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="oval">
    <solid android:color="#64748B" />
</shape>
EOF_AIVISION

cat << 'EOF_AIVISION' > app/src/main/res/drawable/progress_score.xml
<?xml version="1.0" encoding="utf-8"?>
<layer-list xmlns:android="http://schemas.android.com/apk/res/android">
    <item android:id="@android:id/background">
        <shape android:shape="rectangle">
            <solid android:color="#1E293B" />
            <corners android:radius="3dp" />
        </shape>
    </item>
    <item android:id="@android:id/progress">
        <clip>
            <shape android:shape="rectangle">
                <solid android:color="#3B82F6" />
                <corners android:radius="3dp" />
            </shape>
        </clip>
    </item>
</layer-list>
EOF_AIVISION

echo "AI Vision Terminal v4.0 patch complete!"
echo "Build with: ./gradlew assembleDebug"
