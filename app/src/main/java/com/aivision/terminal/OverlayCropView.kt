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
