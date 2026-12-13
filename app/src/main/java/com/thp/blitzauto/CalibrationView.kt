package com.thp.blitzauto

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.MotionEvent
import android.view.View
import kotlin.math.hypot

class CalibrationView(
    context: Context,
    initialBoard: RectF,
    initialTray: RectF
) : View(context) {

    val boardRect = RectF(initialBoard)
    val trayRect = RectF(initialTray)

    private val bgPaint = Paint().apply { color = Color.argb(115, 0, 0, 0) }
    private val boardStroke = Paint().apply {
        color = Color.rgb(0, 235, 130)
        style = Paint.Style.STROKE
        strokeWidth = 6f
    }
    private val gridPaint = Paint().apply {
        color = Color.argb(175, 0, 235, 130)
        style = Paint.Style.STROKE
        strokeWidth = 2f
    }
    private val trayStroke = Paint().apply {
        color = Color.rgb(255, 205, 40)
        style = Paint.Style.STROKE
        strokeWidth = 6f
    }
    private val handlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        style = Paint.Style.FILL
    }
    private val handleRingPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(20, 25, 35)
        style = Paint.Style.STROKE
        strokeWidth = 4f
    }
    private val labelPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = 30f
        isFakeBoldText = true
    }

    private var activeTarget = 0
    private var lastX = 0f
    private var lastY = 0f

    fun setRects(b: RectF, t: RectF) {
        boardRect.set(b)
        trayRect.set(t)
        invalidate()
    }

    private fun drawHandle(canvas: Canvas, x: Float, y: Float) {
        canvas.drawCircle(x, y, 26f, handlePaint)
        canvas.drawCircle(x, y, 26f, handleRingPaint)
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        canvas.drawRect(0f, 0f, width.toFloat(), height.toFloat(), bgPaint)

        canvas.drawRect(boardRect, boardStroke)
        val cw = boardRect.width() / 8f
        val ch = boardRect.height() / 8f
        for (i in 1..7) {
            canvas.drawLine(boardRect.left + i * cw, boardRect.top, boardRect.left + i * cw, boardRect.bottom, gridPaint)
            canvas.drawLine(boardRect.left, boardRect.top + i * ch, boardRect.right, boardRect.top + i * ch, gridPaint)
        }
        drawHandle(canvas, boardRect.left, boardRect.top)
        drawHandle(canvas, boardRect.right, boardRect.bottom)
        canvas.drawText("BÀN CỜ 8x8 (Kéo 2 chấm trắng hoặc kéo giữa)", boardRect.left, (boardRect.top - 18f).coerceAtLeast(48f), labelPaint)

        canvas.drawRect(trayRect, trayStroke)
        drawHandle(canvas, trayRect.left, trayRect.top)
        drawHandle(canvas, trayRect.right, trayRect.bottom)
        canvas.drawText("HỘP KHAY GẠCH (ôm bên trong nền xanh đậm)", trayRect.left, (trayRect.top - 16f).coerceAtLeast(48f), labelPaint)
    }

    override fun onTouchEvent(event: MotionEvent): Boolean {
        val x = event.x
        val y = event.y
        when (event.action) {
            MotionEvent.ACTION_DOWN -> {
                activeTarget = when {
                    hypot(x - boardRect.right, y - boardRect.bottom) <= 75f -> 2
                    hypot(x - boardRect.left, y - boardRect.top) <= 75f -> 3
                    hypot(x - trayRect.right, y - trayRect.bottom) <= 75f -> 5
                    hypot(x - trayRect.left, y - trayRect.top) <= 75f -> 6
                    boardRect.contains(x, y) -> 1
                    trayRect.contains(x, y) -> 4
                    else -> 0
                }
                lastX = x; lastY = y
                return activeTarget != 0
            }
            MotionEvent.ACTION_MOVE -> {
                val dx = x - lastX
                val dy = y - lastY
                when (activeTarget) {
                    1 -> boardRect.offset(dx, dy)
                    2 -> {
                        val size = ((boardRect.right + dx) - boardRect.left).coerceAtLeast(240f)
                        boardRect.right = boardRect.left + size
                        boardRect.bottom = boardRect.top + size
                    }
                    3 -> {
                        val newL = (boardRect.left + dx).coerceAtMost(boardRect.right - 240f)
                        val size = (boardRect.right - newL).coerceAtLeast(240f)
                        boardRect.left = boardRect.right - size
                        boardRect.top = boardRect.bottom - size
                    }
                    4 -> trayRect.offset(dx, dy)
                    5 -> {
                        trayRect.right = (trayRect.right + dx).coerceAtLeast(trayRect.left + 220f)
                        trayRect.bottom = (trayRect.bottom + dy).coerceAtLeast(trayRect.top + 80f)
                    }
                    6 -> {
                        trayRect.left = (trayRect.left + dx).coerceAtMost(trayRect.right - 220f)
                        trayRect.top = (trayRect.top + dy).coerceAtMost(trayRect.bottom - 80f)
                    }
                }
                lastX = x; lastY = y
                invalidate()
                return activeTarget != 0
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> activeTarget = 0
        }
        return super.onTouchEvent(event)
    }
}
