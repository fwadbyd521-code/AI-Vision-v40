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
