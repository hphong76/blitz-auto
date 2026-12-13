package com.thp.blitzauto

import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.view.View
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.sin

class BlitzHudView(context: Context) : View(context) {

    private var boardRect = RectF()
    private var scan: ScanResult? = null
    private var plannedMoves: List<Move> = emptyList()
    private var modeBanner: String = ""

    private val gridPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(95, 110, 220, 255)
        style = Paint.Style.STROKE
        strokeWidth = 2f
    }
    private val emptyDotPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(175, 80, 240, 155)
        style = Paint.Style.FILL
    }
    private val occFillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(95, 225, 45, 55)
        style = Paint.Style.FILL
    }
    private val occStrokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(230, 255, 95, 100)
        style = Paint.Style.STROKE
        strokeWidth = 3f
    }
    private val occXShadowPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(190, 20, 10, 15)
        style = Paint.Style.STROKE
        strokeWidth = 7f
        strokeCap = Paint.Cap.ROUND
    }
    private val occXPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(245, 255, 110, 115)
        style = Paint.Style.STROKE
        strokeWidth = 4f
        strokeCap = Paint.Cap.ROUND
    }
    private val targetFillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(115, 55, 255, 145)
        style = Paint.Style.FILL
    }
    private val targetBorderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(95, 255, 165)
        style = Paint.Style.STROKE
        strokeWidth = 6f
    }
    private val nextMoveBorderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(175, 255, 215, 70)
        style = Paint.Style.STROKE
        strokeWidth = 3.5f
        pathEffect = DashPathEffect(floatArrayOf(12f, 10f), 0f)
    }
    private val pieceBoxPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(220, 80, 200, 255)
        style = Paint.Style.STROKE
        strokeWidth = 4f
    }
    private val pieceBestBoxPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(90, 255, 155)
        style = Paint.Style.STROKE
        strokeWidth = 5.5f
    }
    private val pieceCellPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(210, 255, 255, 255)
        style = Paint.Style.STROKE
        strokeWidth = 2.5f
    }
    private val arrowLinePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(90, 245, 255)
        style = Paint.Style.STROKE
        strokeWidth = 7f
        strokeCap = Paint.Cap.ROUND
        pathEffect = DashPathEffect(floatArrayOf(22f, 14f), 0f)
    }
    private val arrowHeadPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(90, 245, 255)
        style = Paint.Style.FILL
    }
    private val pillBgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(225, 14, 22, 36)
        style = Paint.Style.FILL
    }
    private val coordTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.argb(220, 180, 225, 255)
        textSize = 26f
        isFakeBoldText = true
        textAlign = Paint.Align.CENTER
    }
    private val labelTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.WHITE
        textSize = 24f
        isFakeBoldText = true
        textAlign = Paint.Align.CENTER
    }

    fun updateAnalysis(boardRect: RectF, scan: ScanResult?, moves: List<Move>, banner: String = "") {
        this.boardRect = RectF(boardRect)
        this.scan = scan
        this.plannedMoves = moves
        this.modeBanner = banner
        postInvalidate()
    }

    fun clearAnalysis() {
        this.scan = null
        this.plannedMoves = emptyList()
        this.modeBanner = ""
        postInvalidate()
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val sc = scan ?: return
        if (boardRect.width() < 50f || boardRect.height() < 50f) return

        val cw = boardRect.width() / 8f
        val ch = boardRect.height() / 8f
        val cols = arrayOf("A", "B", "C", "D", "E", "F", "G", "H")
        val bestMove = plannedMoves.firstOrNull()
        val totalTrayClears = plannedMoves.sumOf { it.clearsLine }

        for (c in 0 until 8) {
            canvas.drawText(cols[c], boardRect.left + (c + 0.5f) * cw, boardRect.top - 12f, coordTextPaint)
        }
        for (r in 0 until 8) {
            canvas.drawText("${r + 1}", boardRect.left - 22f, boardRect.top + (r + 0.5f) * ch + 9f, coordTextPaint)
        }

        for (r in 0 until 8) {
            for (c in 0 until 8) {
                val l = boardRect.left + c * cw
                val t = boardRect.top + r * ch
                val cellRect = RectF(l + 3f, t + 3f, l + cw - 3f, t + ch - 3f)

                if (sc.board[r][c] == 1) {
                    canvas.drawRoundRect(cellRect, 8f, 8f, occFillPaint)
                    canvas.drawRoundRect(cellRect, 8f, 8f, occStrokePaint)
                    val pad = cw * 0.28f
                    canvas.drawLine(l + pad, t + pad, l + cw - pad, t + ch - pad, occXShadowPaint)
                    canvas.drawLine(l + cw - pad, t + pad, l + pad, t + ch - pad, occXShadowPaint)
                    canvas.drawLine(l + pad, t + pad, l + cw - pad, t + ch - pad, occXPaint)
                    canvas.drawLine(l + cw - pad, t + pad, l + pad, t + ch - pad, occXPaint)
                    if (sc.items[r][c]) {
                        labelTextPaint.color = Color.rgb(255, 235, 95)
                        canvas.drawText("★", l + cw - 18f, t + 26f, labelTextPaint)
                    }
                } else {
                    canvas.drawRect(l, t, l + cw, t + ch, gridPaint)
                    canvas.drawCircle(l + cw * 0.5f, t + ch * 0.5f, 5.5f, emptyDotPaint)
                }
            }
        }

        if (plannedMoves.size >= 2) {
            val m2 = plannedMoves[1]
            for ((dr, dc) in m2.piece.cells) {
                val nr = m2.row + dr; val nc = m2.col + dc
                val l = boardRect.left + nc * cw; val t = boardRect.top + nr * ch
                canvas.drawRoundRect(RectF(l + 6f, t + 6f, l + cw - 6f, t + ch - 6f), 8f, 8f, nextMoveBorderPaint)
            }
        }

        val chosenSlot = bestMove?.piece?.slotIndex ?: -1
        for (p in sc.pieces) {
            val isChosen = p.slotIndex == chosenSlot
            val box = RectF(p.bounds.left - 5f, p.bounds.top - 5f, p.bounds.right + 5f, p.bounds.bottom + 5f)
            canvas.drawRoundRect(box, 10f, 10f, if (isChosen) pieceBestBoxPaint else pieceBoxPaint)

            val subW = p.bounds.width() / p.cols
            val subH = p.bounds.height() / p.rows
            for ((pr, pc) in p.cells) {
                val sl = p.bounds.left + pc * subW + 2f
                val st = p.bounds.top + pr * subH + 2f
                canvas.drawRect(sl, st, sl + subW - 4f, st + subH - 4f, pieceCellPaint)
            }

            val tag = "#${p.slotIndex + 1} [${p.rows}x${p.cols}:${p.cells.size}ô]"
            val tw = labelTextPaint.measureText(tag)
            val pill = RectF(p.startX - tw / 2f - 12f, box.bottom + 6f, p.startX + tw / 2f + 12f, box.bottom + 38f)
            canvas.drawRoundRect(pill, 10f, 10f, pillBgPaint)
            labelTextPaint.color = if (isChosen) Color.rgb(110, 255, 175) else Color.rgb(140, 225, 255)
            canvas.drawText(tag, p.startX, pill.bottom - 8f, labelTextPaint)
        }

        bestMove?.let { mv ->
            for ((dr, dc) in mv.piece.cells) {
                val nr = mv.row + dr; val nc = mv.col + dc
                val l = boardRect.left + nc * cw; val t = boardRect.top + nr * ch
                val rct = RectF(l + 4f, t + 4f, l + cw - 4f, t + ch - 4f)
                canvas.drawRoundRect(rct, 10f, 10f, targetFillPaint)
                canvas.drawRoundRect(rct, 10f, 10f, targetBorderPaint)
            }

            val sx = mv.piece.startX; val sy = mv.piece.startY
            val ex = mv.targetCenterX; val ey = mv.targetCenterY
            canvas.drawLine(sx, sy, ex, ey, arrowLinePaint)

            val angle = atan2((ey - sy).toDouble(), (ex - sx).toDouble())
            val headLen = 28f
            val path = Path().apply {
                moveTo(ex, ey)
                lineTo((ex - headLen * cos(angle - Math.PI / 6.0)).toFloat(), (ey - headLen * sin(angle - Math.PI / 6.0)).toFloat())
                lineTo((ex - headLen * cos(angle + Math.PI / 6.0)).toFloat(), (ey - headLen * sin(angle + Math.PI / 6.0)).toFloat())
                close()
            }
            canvas.drawPath(path, arrowHeadPaint)

            val colName = cols[mv.col.coerceIn(0, 7)]
            val clrTag = when {
                mv.clearsItems > 0 -> " 💎ĂN ${mv.clearsLine}"
                mv.clearsLine > 0 -> " 🔥ĂN ${mv.clearsLine}"
                totalTrayClears > 0 -> " ⚡MỒI"
                else -> ""
            }
            val moveTag = "★ #${mv.piece.slotIndex + 1} -> $colName${mv.row + 1}$clrTag"
            val tw = labelTextPaint.measureText(moveTag)
            val pill = RectF(ex - tw / 2f - 14f, ey - 19f, ex + tw / 2f + 14f, ey + 17f)
            canvas.drawRoundRect(pill, 12f, 12f, pillBgPaint)
            labelTextPaint.color = if (totalTrayClears > 0) Color.rgb(255, 225, 95) else Color.rgb(120, 255, 175)
            canvas.drawText(moveTag, ex, pill.bottom - 8f, labelTextPaint)
        }

        val seqText = if (plannedMoves.isNotEmpty()) {
            plannedMoves.mapIndexed { idx, m ->
                val fire = if (m.clearsLine > 0) "🔥" else ""
                "${idx + 1}:#${m.piece.slotIndex + 1}→${cols[m.col.coerceIn(0, 7)]}${m.row + 1}$fire"
            }.joinToString("  ")
        } else {
            "● Trống:${64 - sc.filledCount}  ✕ Gạch:${sc.filledCount}"
        }
        val prefix = if (modeBanner.isNotEmpty()) "$modeBanner | " else ""
        val legend = "$prefix$seqText"
        val lw = labelTextPaint.measureText(legend)
        val lPill = RectF(
            boardRect.centerX() - lw / 2f - 16f,
            boardRect.bottom + 8f,
            boardRect.centerX() + lw / 2f + 16f,
            boardRect.bottom + 42f
        )
        canvas.drawRoundRect(lPill, 12f, 12f, pillBgPaint)
        labelTextPaint.color = Color.rgb(230, 245, 255)
        canvas.drawText(legend, boardRect.centerX(), lPill.bottom - 9f, labelTextPaint)
    }
}
