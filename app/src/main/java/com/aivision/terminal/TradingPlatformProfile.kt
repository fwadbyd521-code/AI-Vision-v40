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
