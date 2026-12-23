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
