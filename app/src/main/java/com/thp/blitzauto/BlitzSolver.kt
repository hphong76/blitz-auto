package com.thp.blitzauto

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.RectF
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sqrt

data class Piece(
    val slotIndex: Int,
    val rows: Int,
    val cols: Int,
    val cells: List<Pair<Int, Int>>,
    val startX: Float,
    val startY: Float,
    val pickX: Float,
    val pickY: Float,
    val bounds: RectF,
    val avgR: Int,
    val avgG: Int,
    val avgB: Int,
    val avgChroma: Float,
    val avgLum: Float
)

data class Move(
    val piece: Piece,
    val row: Int,
    val col: Int,
    val targetCenterX: Float,
    val targetCenterY: Float,
    val score: Double,
    val clearsLine: Int,
    val clearsItems: Int
)

data class ScanResult(
    val board: Array<IntArray>,
    val items: Array<BooleanArray>,
    val filledCount: Int,
    val itemCount: Int,
    val pieces: List<Piece>
)

data class AutoFrameResult(
    val boardRect: RectF,
    val trayRect: RectF
)

data class FloatingLocateResult(
    val centerX: Float,
    val centerY: Float,
    val boxW: Float,
    val boxH: Float
)

object BlitzSolver {

    private data class BandSpan(val top: Int, val bot: Int)

    private data class Candidate(
        val r: Int,
        val c: Int,
        val cells: List<Pair<Int, Int>>,
        val cost: Double
    )

    private data class CompInfo(
        val nodes: IntArray,
        val len: Int,
        val minGx: Int,
        val maxGx: Int,
        val minGy: Int,
        val maxGy: Int,
        val avgR: Int,
        val avgG: Int,
        val avgB: Int,
        val avgChroma: Double,
        val avgLum: Double
    )

    private data class Placement(
        val row: Int,
        val col: Int,
        val mask: Long
    )

    private data class PlannedStep(
        val piece: Piece,
        val row: Int,
        val col: Int,
        val clears: Int,
        val itemsCleared: Int
    )

    private data class Node(
        val board: Long,
        val items: Long,
        val moves: List<PlannedStep>,
        val totalCleared: Int,
        val totalItemsCleared: Int,
        val clearSteps: Int,
        val score: Double,
        val setupScore: Double
    )

    private val ROW_MASKS = LongArray(8) { r -> 0xFFL shl (r * 8) }
    private val COL_MASKS = LongArray(8) { c -> 0x0101010101010101L shl c }

    private val MASKS_3X3: LongArray = buildShapeMasks(
        listOf(0 to 0, 0 to 1, 0 to 2, 1 to 0, 1 to 1, 1 to 2, 2 to 0, 2 to 1, 2 to 2), 3, 3
    )
    private val MASKS_1X5: LongArray = buildShapeMasks(
        listOf(0 to 0, 0 to 1, 0 to 2, 0 to 3, 0 to 4), 1, 5
    )
    private val MASKS_5X1: LongArray = buildShapeMasks(
        listOf(0 to 0, 1 to 0, 2 to 0, 3 to 0, 4 to 0), 5, 1
    )
    private val MASKS_2X2: LongArray = buildShapeMasks(
        listOf(0 to 0, 0 to 1, 1 to 0, 1 to 1), 2, 2
    )

    private fun buildShapeMasks(cells: List<Pair<Int, Int>>, rows: Int, cols: Int): LongArray {
        val list = ArrayList<Long>()
        for (r in 0..(8 - rows)) {
            for (c in 0..(8 - cols)) {
                var m = 0L
                for ((dr, dc) in cells) {
                    m = m or (1L shl ((r + dr) * 8 + (c + dc)))
                }
                list.add(m)
            }
        }
        return list.toLongArray()
    }

    private fun rgbDist(r1: Int, g1: Int, b1: Int, r2: Int, g2: Int, b2: Int): Double {
        val dr = (r1 - r2).toDouble()
        val dg = (g1 - g2).toDouble()
        val db = (b1 - b2).toDouble()
        return sqrt(dr * dr + dg * dg + db * db)
    }

    private fun colorDiff(r1: Int, g1: Int, b1: Int, r2: Int, g2: Int, b2: Int): Double {
        val rgbD = rgbDist(r1, g1, b1, r2, g2, b2)
        val lum1 = 0.299 * r1 + 0.587 * g1 + 0.114 * b1
        val lum2 = 0.299 * r2 + 0.587 * g2 + 0.114 * b2
        return maxOf(rgbD, abs(lum1 - lum2) * 1.45)
    }

    private fun pixelLum(p: Int): Double =
        0.299 * Color.red(p) + 0.587 * Color.green(p) + 0.114 * Color.blue(p)

    private fun pixelChroma(p: Int): Int {
        val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
        return maxOf(r, maxOf(g, b)) - minOf(r, minOf(g, b))
    }

    // Đo độ khớp 14 đường kẻ lưới 8x8 bên trong khung để ôm sát đúng 64 ô
    private fun scoreGridLineFit(bmp: Bitmap, rect: RectF): Double {
        val bL = (rect.left - 4f).toInt().coerceIn(0, bmp.width - 10)
        val bT = (rect.top - 4f).toInt().coerceIn(0, bmp.height - 10)
        val bR = (rect.right + 4f).toInt().coerceIn(bL + 9, bmp.width - 1)
        val bB = (rect.bottom + 4f).toInt().coerceIn(bT + 9, bmp.height - 1)
        val bw = bR - bL + 1
        val bh = bB - bT + 1
        val buf = IntArray(bw * bh)
        bmp.getPixels(buf, 0, bw, bL, bT, bw, bh)

        fun px(x: Int, y: Int): Int {
            val lx = (x - bL).coerceIn(0, bw - 1)
            val ly = (y - bT).coerceIn(0, bh - 1)
            return buf[ly * bw + lx]
        }

        val cw = rect.width() / 8f
        val ch = rect.height() / 8f
        if (cw < 30f || ch < 30f) return -999.0

        var seamSum = 0.0
        var midSum = 0.0
        var count = 0

        for (k in 1..7) {
            val gx = (rect.left + k * cw).toInt()
            val mx = (rect.left + (k - 0.5f) * cw).toInt()
            for (r in 0 until 8) {
                val py = (rect.top + (r + 0.5f) * ch).toInt()
                var bestSeam = 0.0
                for (dx in -2..2) {
                    val pL = px(gx + dx - 1, py); val pM = px(gx + dx, py); val pR = px(gx + dx + 1, py)
                    val dip = abs((pixelLum(pL) + pixelLum(pR)) / 2.0 - pixelLum(pM)) + abs(pixelLum(pR) - pixelLum(pL)) * 0.5
                    if (dip > bestSeam) bestSeam = dip
                }
                val mL = px(mx - 1, py); val mM = px(mx, py); val mR = px(mx + 1, py)
                val midDip = abs((pixelLum(mL) + pixelLum(mR)) / 2.0 - pixelLum(mM)) + abs(pixelLum(mR) - pixelLum(mL)) * 0.5
                seamSum += bestSeam.coerceAtMost(35.0)
                midSum += midDip.coerceAtMost(35.0)
                count++
            }
        }

        for (k in 1..7) {
            val gy = (rect.top + k * ch).toInt()
            val my = (rect.top + (k - 0.5f) * ch).toInt()
            for (c in 0 until 8) {
                val pxX = (rect.left + (c + 0.5f) * cw).toInt()
                var bestSeam = 0.0
                for (dy in -2..2) {
                    val pT = px(pxX, gy + dy - 1); val pM = px(pxX, gy + dy); val pB = px(pxX, gy + dy + 1)
                    val dip = abs((pixelLum(pT) + pixelLum(pB)) / 2.0 - pixelLum(pM)) + abs(pixelLum(pB) - pixelLum(pT)) * 0.5
                    if (dip > bestSeam) bestSeam = dip
                }
                val mT = px(pxX, my - 1); val mM = px(pxX, my); val mB = px(pxX, my + 1)
                val midDip = abs((pixelLum(mT) + pixelLum(mB)) / 2.0 - pixelLum(mM)) + abs(pixelLum(mB) - pixelLum(mT)) * 0.5
                seamSum += bestSeam.coerceAtMost(35.0)
                midSum += midDip.coerceAtMost(35.0)
                count++
            }
        }
        return if (count == 0) 0.0 else (seamSum - midSum) / count
    }

    fun isLikelyGameBoard(bmp: Bitmap, boardRect: RectF): Boolean {
        if (boardRect.width() < bmp.width * 0.45f || boardRect.height() < bmp.width * 0.45f) return false
        val cw = boardRect.width() / 8f
        val ch = boardRect.height() / 8f
        val centers = ArrayList<Triple<Int, Int, Int>>(64)
        for (r in 0 until 8) {
            val py = (boardRect.top + (r + 0.5f) * ch).toInt().coerceIn(0, bmp.height - 1)
            for (c in 0 until 8) {
                val px = (boardRect.left + (c + 0.5f) * cw).toInt().coerceIn(0, bmp.width - 1)
                val p = bmp.getPixel(px, py)
                centers.add(Triple(Color.red(p), Color.green(p), Color.blue(p)))
            }
        }
        var bestCluster = 0
        var bestRep = centers[0]
        for (s in centers) {
            var cnt = 0
            for (o in centers) {
                if (rgbDist(s.first, s.second, s.third, o.first, o.second, o.third) < 22.0) cnt++
            }
            if (cnt > bestCluster) { bestCluster = cnt; bestRep = s }
        }
        if (bestCluster < 6) return false
        var distinct = 0
        for (s in centers) {
            if (rgbDist(s.first, s.second, s.third, bestRep.first, bestRep.second, bestRep.third) > 26.0) distinct++
        }
        if (distinct >= 1) return true
        return scoreGridLineFit(bmp, boardRect) > 1.8
    }

    // Tự động bắt CẢ 2 hộp xanh đậm của Block Blitz (Hộp bàn cờ 8x8 ở trên + Hộp khay gạch dưới hàng 3 nút công cụ)
    fun autoDetectFrames(bmp: Bitmap, minScanY: Int = 0): AutoFrameResult? {
        val w = bmp.width
        val h = bmp.height
        if (w < 300 || h < 500) return null

        val yStart = maxOf((h * 0.14f).toInt(), minScanY).coerceAtMost((h * 0.35f).toInt())
        val yEnd = (h * 0.95f).toInt().coerceAtMost(h - 2)
        val scanH = yEnd - yStart
        if (scanH < 200) return null

        val buf = IntArray(w * scanH)
        bmp.getPixels(buf, 0, w, 0, yStart, w, scanH)

        val bgX = intArrayOf(
            (w * 0.008f).toInt(), (w * 0.015f).toInt(), (w * 0.022f).toInt(),
            (w * 0.978f).toInt(), (w * 0.985f).toInt(), (w * 0.992f).toInt()
        )
        val bgR = IntArray(scanH)
        val bgG = IntArray(scanH)
        val bgB = IntArray(scanH)
        val rs = IntArray(6); val gs = IntArray(6); val bs = IntArray(6)

        val rowIsContainer = BooleanArray(scanH)
        val xMin = (w * 0.12f).toInt()
        val xMax = (w * 0.88f).toInt()
        val xStep = 4
        val totalX = (xMax - xMin) / xStep + 1

        for (ry in 0 until scanH step 2) {
            val rowOff = ry * w
            for (k in 0 until 6) {
                val p = buf[rowOff + bgX[k]]
                rs[k] = Color.red(p); gs[k] = Color.green(p); bs[k] = Color.blue(p)
            }
            rs.sort(); gs.sort(); bs.sort()
            val br = (rs[2] + rs[3]) / 2
            val bg = (gs[2] + gs[3]) / 2
            val bb = (bs[2] + bs[3]) / 2
            bgR[ry] = br; bgG[ry] = bg; bgB[ry] = bb
            if (ry + 1 < scanH) { bgR[ry + 1] = br; bgG[ry + 1] = bg; bgB[ry + 1] = bb }

            var hits = 0
            var x = xMin
            while (x <= xMax) {
                val p = buf[rowOff + x]
                val d = colorDiff(Color.red(p), Color.green(p), Color.blue(p), br, bg, bb)
                if (d > 34.0) hits++
                x += xStep
            }
            val ok = hits.toFloat() / totalX >= 0.72f
            rowIsContainer[ry] = ok
            if (ry + 1 < scanH) rowIsContainer[ry + 1] = ok
        }

        // Thu thập tất cả dải hộp chữ nhật rộng theo chiều dọc (bàn cờ 8x8 + hộp khay gạch phía dưới)
        val spans = ArrayList<BandSpan>(6)
        var curTop = -1
        for (ry in 0 until scanH) {
            if (rowIsContainer[ry]) {
                if (curTop == -1) curTop = ry
            } else if (curTop != -1) {
                if (ry - curTop >= 70) spans.add(BandSpan(curTop, ry - 1))
                curTop = -1
            }
        }
        if (curTop != -1 && scanH - curTop >= 70) spans.add(BandSpan(curTop, scanH - 1))

        // Chọn dải bàn cờ 8x8 (hộp lớn nhất có chiều cao 50%..98% bề rộng màn hình)
        val boardSpan = spans
            .filter { (it.bot - it.top + 1) in (w * 0.48f).toInt()..(w * 0.98f).toInt() }
            .maxByOrNull { it.bot - it.top }
            ?: return null

        fun measureSpanHorizontal(sp: BandSpan): Pair<Int, Int>? {
            val spH = sp.bot - sp.top + 1
            val yStep = 4
            val ySamples = ((spH - 12) / yStep).coerceAtLeast(1)
            val colOk = BooleanArray(w)
            for (x in (w * 0.01f).toInt()..(w * 0.99f).toInt()) {
                var hits = 0
                var ry = sp.top + 6
                while (ry <= sp.bot - 6) {
                    val p = buf[ry * w + x]
                    if (colorDiff(Color.red(p), Color.green(p), Color.blue(p), bgR[ry], bgG[ry], bgB[ry]) > 34.0) {
                        hits++
                    }
                    ry += yStep
                }
                colOk[x] = hits.toFloat() / ySamples >= 0.65f
            }
            var bestL = -1; var bestR = -1; var curL = -1
            for (x in 0 until w) {
                if (colOk[x]) {
                    if (curL == -1) curL = x
                } else if (curL != -1) {
                    if (x - curL > bestR - bestL) { bestL = curL; bestR = x - 1 }
                    curL = -1
                }
            }
            if (curL != -1 && w - curL > bestR - bestL) { bestL = curL; bestR = w - 1 }
            return if (bestL >= 0 && bestR - bestL > w * 0.48f) Pair(bestL, bestR) else null
        }

        val bLR = measureSpanHorizontal(boardSpan) ?: return null
        val detW = bLR.second - bLR.first + 1
        val detH = boardSpan.bot - boardSpan.top + 1
        val ratioDiff = abs(detW - detH).toFloat() / maxOf(detW, detH)
        if (ratioDiff > 0.14f) return null

        val cx = (bLR.first + bLR.second) / 2f
        val rawSize = if (ratioDiff <= 0.04f) (detW + detH) / 2f else detW.toFloat()
        val cy = yStart + (boardSpan.top + boardSpan.bot) / 2f

        // Tinh chỉnh viền khung 8x8 bằng điểm sắc nét của 14 đường kẻ lưới bên trong
        var bestBoard = RectF(cx - rawSize * 0.49f, cy - rawSize * 0.49f, cx + rawSize * 0.49f, cy + rawSize * 0.49f)
        var bestGridScore = Double.NEGATIVE_INFINITY
        var ins = 0.003f
        while (ins <= 0.036f) {
            val s = rawSize * (1f - 2f * ins)
            val cand = RectF(cx - s / 2f, cy - s / 2f, cx + s / 2f, cy + s / 2f)
            val sc = scoreGridLineFit(bmp, cand)
            if (sc > bestGridScore) {
                bestGridScore = sc
                bestBoard = cand
            }
            ins += 0.003f
        }

        // Tìm HỘP KHAY XANH ĐẬM nằm phía dưới bàn cờ (tự vượt qua 3 nút xúc xắc/xoay/búa!)
        val traySpan = spans.firstOrNull { sp ->
            val spH = sp.bot - sp.top + 1
            sp.top > boardSpan.bot + 20 && spH in (w * 0.14f).toInt()..(w * 0.46f).toInt()
        }

        val trayRect: RectF = if (traySpan != null) {
            val tLR = measureSpanHorizontal(traySpan)
            val tl = (tLR?.first?.toFloat() ?: bestBoard.left) + 10f
            val tr = (tLR?.second?.toFloat() ?: bestBoard.right) - 10f
            val tt = (yStart + traySpan.top + 10f).coerceAtMost(h - 90f)
            val tb = (yStart + traySpan.bot - 10f).coerceAtMost(h - 10f)
            RectF(tl, tt, tr, tb)
        } else {
            val size = bestBoard.width()
            RectF(
                bestBoard.left,
                (bestBoard.bottom + size * 0.18f).coerceAtMost(h - 160f),
                bestBoard.right,
                (bestBoard.bottom + size * 0.48f).coerceAtMost(h - 40f)
            )
        }

        return AutoFrameResult(bestBoard, trayRect)
    }

    // Dò nút lớn căn giữa màu cam/xanh lá (Journey / Next / Continue) để tùy chọn tự qua màn
    fun findCenteredActionButton(bmp: Bitmap): Pair<Float, Float>? {
        val w = bmp.width
        val h = bmp.height
        val y0 = (h * 0.56f).toInt()
        val y1 = (h * 0.84f).toInt()
        val x0 = (w * 0.24f).toInt()
        val x1 = (w * 0.76f).toInt()
        val xSamples = (x1 - x0) / 8 + 1

        var bestTop = -1; var bestBot = -1; var curTop = -1
        for (y in y0..y1 step 4) {
            var orangeOrGreen = 0
            var x = x0
            while (x <= x1) {
                val p = bmp.getPixel(x, y)
                val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
                val isOrange = r > 205 && g in 105..195 && b < 75
                val isGreen = g > 175 && r < 145 && b < 90
                if (isOrange || isGreen) orangeOrGreen++
                x += 8
            }
            if (orangeOrGreen.toFloat() / xSamples >= 0.58f) {
                if (curTop == -1) curTop = y
            } else if (curTop != -1) {
                if (y - curTop > bestBot - bestTop) { bestTop = curTop; bestBot = y - 4 }
                curTop = -1
            }
        }
        if (curTop != -1 && y1 - curTop > bestBot - bestTop) { bestTop = curTop; bestBot = y1 }

        val btnH = bestBot - bestTop
        if (bestTop > 0 && btnH in 65..220) {
            return Pair(w / 2f, (bestTop + bestBot) / 2f)
        }
        return null
    }

    // Định vị gạch đang bay bằng So khớp Khuôn hình 2D (Integral Image) -> miễn nhiễm dải sáng nổ hàng & bóng mờ!
    fun locateFloatingBlock(
        beforeBmp: Bitmap,
        hoverBmp: Bitmap,
        piece: Piece,
        boardRect: RectF,
        hintCenterX: Float = -1f,
        hintCenterY: Float = -1f
    ): FloatingLocateResult? {
        if (beforeBmp.isRecycled || hoverBmp.isRecycled || piece.cells.isEmpty()) return null
        if (beforeBmp.width != hoverBmp.width || beforeBmp.height != hoverBmp.height) return null

        val w = hoverBmp.width
        val h = hoverBmp.height
        val cellW = boardRect.width() / 8f
        val cellH = boardRect.height() / 8f
        val expW = piece.cols * cellW
        val expH = piece.rows * cellH

        val roiL = (boardRect.left - cellW * 1.6f).toInt().coerceIn(4, w - 32)
        val roiR = (boardRect.right + cellW * 1.6f).toInt().coerceIn(roiL + 28, w - 4)
        val roiT = (boardRect.top - cellH * 1.8f).toInt().coerceIn(4, h - 32)
        val roiB = (boardRect.bottom + cellH * 2.6f).toInt().coerceIn(roiT + 28, h - 4)
        val roiW = roiR - roiL + 1
        val roiH = roiB - roiT + 1

        val beforeBuf = IntArray(roiW * roiH)
        val hoverBuf = IntArray(roiW * roiH)
        beforeBmp.getPixels(beforeBuf, 0, roiW, roiL, roiT, roiW, roiH)
        hoverBmp.getPixels(hoverBuf, 0, roiW, roiL, roiT, roiW, roiH)

        val exL = (piece.bounds.left - 24f - roiL).toInt()
        val exR = (piece.bounds.right + 24f - roiL).toInt()
        val exT = (piece.bounds.top - 24f - roiT).toInt()
        val exB = (piece.bounds.bottom + 24f - roiT).toInt()

        val step = 8
        val mw = (roiW - 1) / step + 1
        val mh = (roiH - 1) / step + 1
        val cwG = cellW / step
        val chG = cellH / step
        val maxGx0 = mw - (piece.cols * cwG).toInt() - 1
        val maxGy0 = mh - (piece.rows * chG).toInt() - 1
        if (maxGx0 <= 1 || maxGy0 <= 1) return null

        val fgScore = FloatArray(mw * mh)
        val minSolidLum = (piece.avgLum * 0.68f).coerceAtLeast(88f)

        for (gy in 0 until mh) {
            val ly = (gy * step).coerceAtMost(roiH - 1)
            val rOff = ly * roiW
            val mOff = gy * mw
            val inExY = ly in exT..exB
            for (gx in 0 until mw) {
                val lx = (gx * step).coerceAtMost(roiW - 1)
                if (inExY && lx in exL..exR) continue

                val pB = beforeBuf[rOff + lx]
                val pH = hoverBuf[rOff + lx]
                val hr = Color.red(pH); val hg = Color.green(pH); val hb = Color.blue(pH)
                val diff = rgbDist(hr, hg, hb, Color.red(pB), Color.green(pB), Color.blue(pB))
                if (diff < 32.0) continue

                val hLum = pixelLum(pH)
                val hCh = pixelChroma(pH)
                val colErr = rgbDist(hr, hg, hb, piece.avgR, piece.avgG, piece.avgB)

                fgScore[mOff + gx] = when {
                    hLum >= minSolidLum && colErr < 65.0 -> 1.25f
                    hLum >= minSolidLum && colErr < 105.0 -> 0.90f
                    hLum >= minSolidLum && (hCh >= 48 || hLum >= 175.0) -> 0.55f
                    else -> 0.12f
                }
            }
        }

        // Xây bảng tích phân 2D để chấm điểm bất kỳ ô nào trong O(1)
        val iw = mw + 1
        val integ = FloatArray((mw + 1) * (mh + 1))
        for (gy in 0 until mh) {
            var rowSum = 0f
            val mOff = gy * mw
            val prevRow = gy * iw
            val curRow = (gy + 1) * iw
            for (gx in 0 until mw) {
                rowSum += fgScore[mOff + gx]
                integ[curRow + gx + 1] = integ[prevRow + gx + 1] + rowSum
            }
        }

        fun rectAvg(x0: Int, y0: Int, x1: Int, y1: Int): Float {
            val ax0 = x0.coerceIn(0, mw - 1)
            val ay0 = y0.coerceIn(0, mh - 1)
            val ax1 = x1.coerceIn(ax0, mw - 1)
            val ay1 = y1.coerceIn(ay0, mh - 1)
            val s = integ[(ay1 + 1) * iw + (ax1 + 1)] -
                integ[ay0 * iw + (ax1 + 1)] -
                integ[(ay1 + 1) * iw + ax0] +
                integ[ay0 * iw + ax0]
            return s / ((ax1 - ax0 + 1) * (ay1 - ay0 + 1)).coerceAtLeast(1)
        }

        val occ = Array(piece.rows) { BooleanArray(piece.cols) }
        for ((pr, pc) in piece.cells) {
            if (pr in 0 until piece.rows && pc in 0 until piece.cols) occ[pr][pc] = true
        }
        val holeCount = piece.rows * piece.cols - piece.cells.size

        fun evalTemplateAt(gx0: Int, gy0: Int): Pair<Float, Float> {
            var occSum = 0f
            var holeSum = 0f
            for (rr in 0 until piece.rows) {
                val cy0 = (gy0 + (rr + 0.16f) * chG).toInt()
                val cy1 = (gy0 + (rr + 0.84f) * chG).toInt()
                for (cc in 0 until piece.cols) {
                    val cx0 = (gx0 + (cc + 0.16f) * cwG).toInt()
                    val cx1 = (gx0 + (cc + 0.84f) * cwG).toInt()
                    val avg = rectAvg(cx0, cy0, cx1, cy1)
                    if (occ[rr][cc]) occSum += avg else holeSum += avg
                }
            }
            val occMean = occSum / piece.cells.size
            val holeMean = if (holeCount > 0) holeSum / holeCount else 0f
            var score = occMean - 0.42f * holeMean
            if (hintCenterX > 0f && hintCenterY > 0f) {
                val cx = roiL + (gx0 + piece.cols * cwG * 0.5f) * step
                val cy = roiT + (gy0 + piece.rows * chG * 0.5f) * step
                val dist = hypot((cx - hintCenterX).toDouble(), (cy - hintCenterY).toDouble()).toFloat()
                score -= dist * 0.00018f
            }
            return Pair(score, occMean)
        }

        // Quét thô bước 2 (16px) rồi tinh chỉnh bước 1 (8px) quanh đỉnh cao nhất
        var bestGx = -1; var bestGy = -1
        var bestScore = -999f; var bestOcc = 0f

        var gy = 0
        while (gy <= maxGy0) {
            var gx = 0
            while (gx <= maxGx0) {
                val (sc, om) = evalTemplateAt(gx, gy)
                if (sc > bestScore) {
                    bestScore = sc; bestOcc = om; bestGx = gx; bestGy = gy
                }
                gx += 2
            }
            gy += 2
        }

        if (bestGx < 0) return null

        val fMinX = (bestGx - 3).coerceAtLeast(0)
        val fMaxX = (bestGx + 3).coerceAtMost(maxGx0)
        val fMinY = (bestGy - 3).coerceAtLeast(0)
        val fMaxY = (bestGy + 3).coerceAtMost(maxGy0)
        for (ry in fMinY..fMaxY) {
            for (rx in fMinX..fMaxX) {
                val (sc, om) = evalTemplateAt(rx, ry)
                if (sc > bestScore) {
                    bestScore = sc; bestOcc = om; bestGx = rx; bestGy = ry
                }
            }
        }

        if (bestOcc < 0.42f) return null

        val centerX = roiL + (bestGx + piece.cols * cwG * 0.5f) * step
        val centerY = roiT + (bestGy + piece.rows * chG * 0.5f) * step
        return FloatingLocateResult(centerX, centerY, expW, expH)
    }

    fun countChangedSamples(bmp1: Bitmap, bmp2: Bitmap, boardRect: RectF, trayRect: RectF): Int {
        if (bmp1.width != bmp2.width || bmp1.height != bmp2.height) return 999
        var changed = 0
        fun checkGrid(r: RectF, nx: Int, ny: Int, diffThresh: Double) {
            for (iy in 0 until ny) {
                val py = (r.top + r.height() * (iy + 0.5f) / ny).toInt().coerceIn(0, bmp1.height - 1)
                for (ix in 0 until nx) {
                    val px = (r.left + r.width() * (ix + 0.5f) / nx).toInt().coerceIn(0, bmp1.width - 1)
                    val p1 = bmp1.getPixel(px, py)
                    val p2 = bmp2.getPixel(px, py)
                    val d = rgbDist(
                        Color.red(p1), Color.green(p1), Color.blue(p1),
                        Color.red(p2), Color.green(p2), Color.blue(p2)
                    )
                    if (d > diffThresh) changed++
                }
            }
        }
        checkGrid(boardRect, 8, 8, 28.0)
        checkGrid(trayRect, 12, 4, 30.0)
        return changed
    }

    fun isFrameStable(bmp1: Bitmap, bmp2: Bitmap, boardRect: RectF, trayRect: RectF): Boolean {
        return countChangedSamples(bmp1, bmp2, boardRect, trayRect) <= 1
    }

    fun calibrateEmptyColor(bmp: Bitmap, boardRect: RectF, cfg: ConfigStore) {
        val bL = boardRect.left.toInt().coerceIn(0, bmp.width - 2)
        val bT = boardRect.top.toInt().coerceIn(0, bmp.height - 2)
        val bR = boardRect.right.toInt().coerceIn(bL + 1, bmp.width - 1)
        val bB = boardRect.bottom.toInt().coerceIn(bT + 1, bmp.height - 1)
        val bw = bR - bL + 1
        val bh = bB - bT + 1
        val buf = IntArray(bw * bh)
        bmp.getPixels(buf, 0, bw, bL, bT, bw, bh)

        fun pxAt(absX: Int, absY: Int): Int {
            val lx = (absX - bL).coerceIn(0, bw - 1)
            val ly = (absY - bT).coerceIn(0, bh - 1)
            return buf[ly * bw + lx]
        }

        val samples = ArrayList<Triple<Int, Int, Int>>(64)
        val cellW = boardRect.width() / 8f
        val cellH = boardRect.height() / 8f
        for (r in 0 until 8) {
            for (c in 0 until 8) {
                var sr = 0L; var sg = 0L; var sb = 0L
                val cLeft = boardRect.left + c * cellW
                val cTop = boardRect.top + r * cellH
                for (iy in 0..3) {
                    val py = (cTop + cellH * (0.24f + iy * 0.17f)).toInt()
                    for (ix in 0..3) {
                        val px = (cLeft + cellW * (0.24f + ix * 0.17f)).toInt()
                        val p = pxAt(px, py)
                        sr += Color.red(p); sg += Color.green(p); sb += Color.blue(p)
                    }
                }
                samples.add(Triple((sr / 16).toInt(), (sg / 16).toInt(), (sb / 16).toInt()))
            }
        }

        var best = samples[0]
        var bestScore = Double.NEGATIVE_INFINITY
        for (s in samples) {
            var cnt = 0
            for (o in samples) {
                if (rgbDist(s.first, s.second, s.third, o.first, o.second, o.third) < 18.0) cnt++
            }
            val chroma = maxOf(s.first, maxOf(s.second, s.third)) - minOf(s.first, minOf(s.second, s.third))
            val lum = 0.299 * s.first + 0.587 * s.second + 0.114 * s.third
            val score = cnt * 10.0 - chroma * 0.22 - lum * 0.08
            if (score > bestScore) { bestScore = score; best = s }
        }
        cfg.emptyR = best.first
        cfg.emptyG = best.second
        cfg.emptyB = best.third
        cfg.hasEmptySample = true
    }

    // Quét TOÀN BỘ hộp khay xanh đậm (không cắt 1/3 khay) -> nhận diện siêu chuẩn mọi khối kể cả 3x4 9 ô gắn ngọc nhiều màu!
    private fun detectAllTrayPieces(
        bmp: Bitmap,
        trayRect: RectF,
        boardCellAvg: Float,
        trayScale: Float
    ): List<Piece> {
        val tL = trayRect.left.toInt().coerceIn(4, bmp.width - 24)
        val tT = trayRect.top.toInt().coerceIn(4, bmp.height - 24)
        val tR = trayRect.right.toInt().coerceIn(tL + 20, bmp.width - 4)
        val tB = trayRect.bottom.toInt().coerceIn(tT + 20, bmp.height - 4)
        val sw = tR - tL + 1
        val sh = tB - tT + 1

        val buf = IntArray(sw * sh)
        bmp.getPixels(buf, 0, sw, tL, tT, sw, sh)

        fun pxAt(absX: Int, absY: Int): Int {
            val lx = (absX - tL).coerceIn(0, sw - 1)
            val ly = (absY - tT).coerceIn(0, sh - 1)
            return buf[ly * sw + lx]
        }

        // Tính màu nền hộp khay từ nhóm 45% pixel ít rực màu nhất dọc biên trên/dưới hộp khay
        val rHist = IntArray(256); val gHist = IntArray(256); val bHist = IntArray(256)
        var bgSamples = 0
        val sampleYs = intArrayOf(3, 6, sh - 7, sh - 4)
        for (ly in sampleYs) {
            val rowOff = ly.coerceIn(0, sh - 1) * sw
            for (lx in 4 until sw - 4 step 4) {
                val p = buf[rowOff + lx]
                rHist[Color.red(p)]++; gHist[Color.green(p)]++; bHist[Color.blue(p)]++
                bgSamples++
            }
        }
        fun med(hist: IntArray, tot: Int): Int {
            val half = tot / 2
            var s = 0
            for (v in 0..255) { s += hist[v]; if (s >= half) return v }
            return 30
        }
        val bgR = if (bgSamples > 0) med(rHist, bgSamples) else 26
        val bgG = if (bgSamples > 0) med(gHist, bgSamples) else 34
        val bgB = if (bgSamples > 0) med(bHist, bgSamples) else 62
        val bgLum = 0.299 * bgR + 0.587 * bgG + 0.114 * bgB
        val bgChroma = maxOf(bgR, maxOf(bgG, bgB)) - minOf(bgR, minOf(bgG, bgB))

        val step = 2
        val mw = (sw - 1) / step + 1
        val mh = (sh - 1) / step + 1
        if (mw < 10 || mh < 8) return emptyList()

        val rawMask = BooleanArray(mw * mh)
        val diffMap = FloatArray(mw * mh)
        val pxSample = IntArray(mw * mh)

        for (gy in 0 until mh) {
            val ly = (gy * step).coerceAtMost(sh - 1)
            val rowOff = ly * sw
            val mOff = gy * mw
            for (gx in 0 until mw) {
                val lx = (gx * step).coerceAtMost(sw - 1)
                val p = buf[rowOff + lx]
                val r = Color.red(p); val g = Color.green(p); val b = Color.blue(p)
                val d = colorDiff(r, g, b, bgR, bgG, bgB)
                val ch = pixelChroma(p)
                val lum = pixelLum(p)
                diffMap[mOff + gx] = d.toFloat()
                pxSample[mOff + gx] = p
                val isShadow = lum < bgLum - 8.0 && ch <= bgChroma + 16
                if (!isShadow && (d > 34.0 || (lum > bgLum + 30.0) || (d > 24.0 && ch > bgChroma + 26))) {
                    rawMask[mOff + gx] = true
                }
            }
        }

        val baseMini = (boardCellAvg * trayScale).coerceAtLeast(14f)
        val minCompPixels = ((baseMini / step) * (baseMini / step) * 0.26f).toInt().coerceIn(28, 120)
        val visited = BooleanArray(mw * mh)
        val queue = IntArray(mw * mh)
        val compNodes = IntArray(mw * mh)
        val comps = ArrayList<CompInfo>(6)

        for (i in rawMask.indices) {
            if (!rawMask[i] || visited[i]) continue
            var qh = 0; var qt = 0; var cLen = 0
            var cMinX = Int.MAX_VALUE; var cMaxX = -1
            var cMinY = Int.MAX_VALUE; var cMaxY = -1
            var sr = 0L; var sg = 0L; var sb = 0L; var sCh = 0L; var sLum = 0.0

            visited[i] = true
            queue[qt++] = i
            while (qh < qt) {
                val cur = queue[qh++]
                compNodes[cLen++] = cur
                val gx = cur % mw
                val gy = cur / mw
                if (gx < cMinX) cMinX = gx
                if (gx > cMaxX) cMaxX = gx
                if (gy < cMinY) cMinY = gy
                if (gy > cMaxY) cMaxY = gy

                val p = pxSample[cur]
                sr += Color.red(p); sg += Color.green(p); sb += Color.blue(p)
                sCh += pixelChroma(p); sLum += pixelLum(p)

                // Bán kính +-2 (4px): giữ liền cả gạch có khe nhỏ / gạch chéo, nhưng KHÔNG nối 2 viên cách nhau >30px
                for (dy in -2..2) {
                    val ny = gy + dy
                    if (ny !in 0 until mh) continue
                    val nRow = ny * mw
                    for (dx in -2..2) {
                        val nx = gx + dx
                        if (nx !in 0 until mw) continue
                        val ni = nRow + nx
                        if (rawMask[ni] && !visited[ni]) {
                            visited[ni] = true
                            queue[qt++] = ni
                        }
                    }
                }
            }

            if (cLen >= minCompPixels) {
                val wPx = (cMaxX - cMinX + 1) * step
                val hPx = (cMaxY - cMinY + 1) * step
                // Bỏ qua nếu vô tình dính cả khung viền hộp khay
                if (wPx > sw * 0.90f && hPx > sh * 0.85f) continue
                comps.add(
                    CompInfo(
                        nodes = compNodes.copyOf(cLen),
                        len = cLen,
                        minGx = cMinX, maxGx = cMaxX,
                        minGy = cMinY, maxGy = cMaxY,
                        avgR = (sr / cLen).toInt(),
                        avgG = (sg / cLen).toInt(),
                        avgB = (sb / cLen).toInt(),
                        avgChroma = sCh.toDouble() / cLen,
                        avgLum = sLum / cLen
                    )
                )
            }
        }

        if (comps.isEmpty()) return emptyList()

        // Gộp 2 cụm gần nhau cực sát (< 0.25 miniCell) phòng trường hợp 1 khối chéo có khe hở nhẹ
        val mergedGroups = ArrayList<MutableList<CompInfo>>(4)
        val used = BooleanArray(comps.size)
        val mergeGapPx = baseMini * 0.25
        for (i in comps.indices) {
            if (used[i]) continue
            used[i] = true
            val grp = mutableListOf(comps[i])
            var added = true
            while (added) {
                added = false
                for (j in comps.indices) {
                    if (used[j]) continue
                    val cj = comps[j]
                    var close = false
                    for (g in grp) {
                        val dxGap = maxOf(0, maxOf(g.minGx - cj.maxGx, cj.minGx - g.maxGx)) * step
                        val dyGap = maxOf(0, maxOf(g.minGy - cj.maxGy, cj.minGy - g.maxGy)) * step
                        if (sqrt((dxGap * dxGap + dyGap * dyGap).toDouble()) <= mergeGapPx) {
                            close = true; break
                        }
                    }
                    if (close) { used[j] = true; grp.add(cj); added = true }
                }
            }
            mergedGroups.add(grp)
        }

        // Sắp xếp từ trái sang phải để gán số thứ tự #1, #2, #3 ổn định
        mergedGroups.sortBy { g -> g.minOf { it.minGx } }

        fun verticalSeam(x: Int, y: Int): Double {
            val pL = pxAt(x - 2, y); val pM = pxAt(x, y); val pR = pxAt(x + 2, y)
            val dip = maxOf(0.0, (pixelLum(pL) + pixelLum(pR)) / 2.0 - pixelLum(pM)) * 1.6
            val grad = abs(pixelLum(pR) - pixelLum(pL)) * 0.65
            return maxOf(dip, grad)
        }

        fun horizontalSeam(x: Int, y: Int): Double {
            val pT = pxAt(x, y - 2); val pM = pxAt(x, y); val pB = pxAt(x, y + 2)
            val dip = maxOf(0.0, (pixelLum(pT) + pixelLum(pB)) / 2.0 - pixelLum(pM)) * 1.6
            val grad = abs(pixelLum(pB) - pixelLum(pT)) * 0.65
            return maxOf(dip, grad)
        }

        val pieces = ArrayList<Piece>(3)

        for ((slotIdx, grp) in mergedGroups.withIndex()) {
            if (slotIdx >= 3) break
            val keptMask = BooleanArray(mw * mh)
            var minGx = Int.MAX_VALUE; var maxGx = -1
            var minGy = Int.MAX_VALUE; var maxGy = -1
            var sr = 0L; var sg = 0L; var sb = 0L; var totN = 0L; var sCh = 0.0; var sLm = 0.0

            for (c in grp) {
                if (c.minGx < minGx) minGx = c.minGx
                if (c.maxGx > maxGx) maxGx = c.maxGx
                if (c.minGy < minGy) minGy = c.minGy
                if (c.maxGy > maxGy) maxGy = c.maxGy
                sr += c.avgR.toLong() * c.len
                sg += c.avgG.toLong() * c.len
                sb += c.avgB.toLong() * c.len
                sCh += c.avgChroma * c.len
                sLm += c.avgLum * c.len
                totN += c.len
                for (node in c.nodes) keptMask[node] = true
            }
            if (totN == 0L || maxGx <= minGx || maxGy <= minGy) continue

            // Gọt rìa nhiễu mảnh (< 25% chiều rộng 1 ô gạch)
            val minStrip = ((baseMini / step) * 0.25f).toInt().coerceAtLeast(3)
            fun rowSolid(gy: Int): Boolean {
                var cnt = 0; val b = gy * mw
                for (gx in minGx..maxGx) if (keptMask[b + gx]) cnt++
                return cnt >= minStrip
            }
            fun colSolid(gx: Int): Boolean {
                var cnt = 0
                for (gy in minGy..maxGy) if (keptMask[gy * mw + gx]) cnt++
                return cnt >= minStrip
            }
            while (minGy < maxGy && !rowSolid(minGy)) minGy++
            while (maxGy > minGy && !rowSolid(maxGy)) maxGy--
            while (minGx < maxGx && !colSolid(minGx)) minGx++
            while (maxGx > minGx && !colSolid(maxGx)) maxGx--

            val minX = tL + minGx * step
            val maxX = tL + maxGx * step
            val minY = tT + minGy * step
            val maxY = tT + maxGy * step
            val boxW = (maxX - minX + step).toFloat()
            val boxH = (maxY - minY + step).toFloat()
            if (boxW < 16f || boxH < 16f) continue

            // Fold error bỏ qua 1 ô khác màu nhất (khi >= 4 ô) để viên ngọc vàng trong khối tím không làm lệch fold!
            fun computeTrimmedFoldError(cells: List<Pair<Int, Int>>, cw: Float, ch: Float): Double {
                val kCount = cells.size
                if (kCount <= 1) return 0.22
                val patches = DoubleArray(kCount * 64)
                val meanT = DoubleArray(64)

                for (k in 0 until kCount) {
                    val (rr, cc) = cells[k]
                    val base = k * 64
                    var sumL = 0.0
                    for (sy in 0 until 8) {
                        val py = (minY + (rr + (sy + 0.5f) / 8f) * ch).toInt()
                        val rOff = sy * 8
                        for (sx in 0 until 8) {
                            val px = (minX + (cc + (sx + 0.5f) / 8f) * cw).toInt()
                            val lum = pixelLum(pxAt(px, py))
                            patches[base + rOff + sx] = lum
                            sumL += lum
                        }
                    }
                    val cMean = sumL / 64.0
                    for (idx in 0 until 64) {
                        val v = patches[base + idx] - cMean
                        patches[base + idx] = v
                        meanT[idx] += v
                    }
                }
                var varT = 0.0
                for (idx in 0 until 64) {
                    val m = meanT[idx] / kCount
                    meanT[idx] = m
                    varT += m * m
                }
                varT /= 64.0

                val cellErrs = DoubleArray(kCount)
                for (k in 0 until kCount) {
                    val base = k * 64
                    var s = 0.0
                    for (idx in 0 until 64) {
                        val d = patches[base + idx] - meanT[idx]
                        s += d * d
                    }
                    cellErrs[k] = s / 64.0
                }
                cellErrs.sort()
                val useK = if (kCount >= 4) kCount - 1 else kCount
                var sumErr = 0.0
                for (k in 0 until useK) sumErr += cellErrs[k]
                val avgBetween = sumErr / useK
                return sqrt(avgBetween) / (sqrt(varT) + 5.0)
            }

            fun evalCandidate(r: Int, c: Int): Candidate? {
                val cw = boxW / c
                val ch = boxH / r
                val avgCell = (cw + ch) / 2f
                if (avgCell < boardCellAvg * 0.24f || avgCell > boardCellAvg * 0.68f) return null

                // Các ô gạch trong Block Blitz là hình vuông chuẩn -> khóa tỉ lệ chặt
                val aspectErr = abs(cw - ch) / maxOf(cw, ch)
                if (aspectErr > 0.22f) return null

                val cells = ArrayList<Pair<Int, Int>>(r * c)
                val occ = Array(r) { BooleanArray(c) }
                var minR = r; var maxR = -1; var minC = c; var maxC = -1
                var ambigCount = 0
                var fillPenalty = 0.0

                for (rr in 0 until r) {
                    for (cc in 0 until c) {
                        val gL = (minGx + ((cc + 0.20f) * cw / step)).toInt().coerceIn(minGx, maxGx)
                        val gR = (minGx + ((cc + 0.80f) * cw / step)).toInt().coerceIn(gL, maxGx)
                        val gT = (minGy + ((rr + 0.20f) * ch / step)).toInt().coerceIn(minGy, maxGy)
                        val gB = (minGy + ((rr + 0.80f) * ch / step)).toInt().coerceIn(gT, maxGy)
                        var hit = 0; var tot = 0
                        for (gy in gT..gB) {
                            val rOff = gy * mw
                            for (gx in gL..gR) {
                                if (keptMask[rOff + gx]) hit++
                                tot++
                            }
                        }
                        val ratio = if (tot > 0) hit.toFloat() / tot else 0f
                        // Ô thật phải gần kín (>58%), ô trống phải gần rỗng (<18%); vùng lửng lơ nghĩa là chia sai lưới!
                        if (ratio in 0.18f..0.58f) {
                            ambigCount++
                            fillPenalty += 1.0 - abs(ratio - 0.38f) * 2.5
                        }
                        if (ratio >= 0.50f) {
                            cells.add(Pair(rr, cc))
                            occ[rr][cc] = true
                            if (rr < minR) minR = rr
                            if (rr > maxR) maxR = rr
                            if (cc < minC) minC = cc
                            if (cc > maxC) maxC = cc
                        }
                    }
                }

                if (cells.isEmpty() || cells.size > 12) return null
                if (minR != 0 || maxR != r - 1 || minC != 0 || maxC != c - 1) return null

                // Kiểm tra 8-liên thông (loại bỏ khối đứt gãy)
                if (cells.size > 1) {
                    val seen = BooleanArray(cells.size)
                    val bfsQ = IntArray(cells.size)
                    var bh = 0; var bt = 0
                    seen[0] = true; bfsQ[bt++] = 0
                    while (bh < bt) {
                        val (cr, cc) = cells[bfsQ[bh++]]
                        for (j in cells.indices) {
                            if (!seen[j]) {
                                val (nr, nc) = cells[j]
                                if (abs(cr - nr) <= 1 && abs(cc - nc) <= 1) {
                                    seen[j] = true; bfsQ[bt++] = j
                                }
                            }
                        }
                    }
                    if (bt != cells.size) return null
                }

                // Đo độ sắc rãnh tối giữa các ô liền kề trừ đi mặt phẳng giữa ô
                var seamSum = 0.0; var seamCnt = 0
                val fracs = floatArrayOf(0.32f, 0.50f, 0.68f)
                for (rr in 0 until r) {
                    for (cc in 0 until c - 1) {
                        if (occ[rr][cc] && occ[rr][cc + 1]) {
                            val sx = (minX + (cc + 1) * cw).toInt()
                            val m1 = (minX + (cc + 0.5f) * cw).toInt()
                            val m2 = (minX + (cc + 1.5f) * cw).toInt()
                            var pSum = 0.0; var fSum = 0.0
                            for (f in fracs) {
                                val sy = (minY + (rr + f) * ch).toInt()
                                var bp = 0.0
                                for (dx in -2..2) { val e = verticalSeam(sx + dx, sy); if (e > bp) bp = e }
                                pSum += bp
                                fSum += (verticalSeam(m1, sy) + verticalSeam(m2, sy)) / 2.0
                            }
                            seamSum += ((pSum / 3.0) / 38.0).coerceAtMost(1.8) - ((fSum / 3.0) / 38.0).coerceAtMost(1.1)
                            seamCnt++
                        }
                    }
                }
                for (cc in 0 until c) {
                    for (rr in 0 until r - 1) {
                        if (occ[rr][cc] && occ[rr + 1][cc]) {
                            val sy = (minY + (rr + 1) * ch).toInt()
                            val m1 = (minY + (rr + 0.5f) * ch).toInt()
                            val m2 = (minY + (rr + 1.5f) * ch).toInt()
                            var pSum = 0.0; var fSum = 0.0
                            for (f in fracs) {
                                val sx = (minX + (cc + f) * cw).toInt()
                                var bp = 0.0
                                for (dy in -2..2) { val e = horizontalSeam(sx, sy + dy); if (e > bp) bp = e }
                                pSum += bp
                                fSum += (horizontalSeam(sx, m1) + horizontalSeam(sx, m2)) / 2.0
                            }
                            seamSum += ((pSum / 3.0) / 38.0).coerceAtMost(1.8) - ((fSum / 3.0) / 38.0).coerceAtMost(1.1)
                            seamCnt++
                        }
                    }
                }

                val seamBonus = if (seamCnt > 0) seamSum / seamCnt else 0.0
                val foldErr = computeTrimmedFoldError(cells, cw, ch)
                val ambigRatio = ambigCount.toDouble() / (r * c)
                val scaleErr = abs(avgCell - baseMini) / baseMini

                val cost = aspectErr * 3.8 +
                    ambigRatio * 4.5 +
                    (fillPenalty / (r * c)) * 2.0 +
                    foldErr * 2.2 +
                    scaleErr * 0.85 -
                    seamBonus * 1.15
                return Candidate(r, c, cells, cost)
            }

            var bestCand: Candidate? = null
            for (r in 1..5) {
                for (c in 1..5) {
                    val cand = evalCandidate(r, c) ?: continue
                    if (bestCand == null || cand.cost < bestCand.cost) bestCand = cand
                }
            }

            val chosen = bestCand ?: run {
                val fc = (boxW / baseMini).roundToInt().coerceIn(1, 5)
                val fr = (boxH / baseMini).roundToInt().coerceIn(1, 5)
                val fb = ArrayList<Pair<Int, Int>>(fr * fc)
                for (rr in 0 until fr) for (cc in 0 until fc) fb.add(Pair(rr, cc))
                Candidate(fr, fc, fb, 9.9)
            }

            val bbCx = (minX + maxX) / 2f
            val bbCy = (minY + maxY) / 2f

            // Chọn điểm chạm cầm gạch nằm chắc chắn trên ô gạch thật gần tâm nhất
            val subW = boxW / chosen.c
            val subH = boxH / chosen.r
            var bestPickX = bbCx
            var bestPickY = bbCy
            var bestDist = Double.MAX_VALUE
            for ((cr, cc) in chosen.cells) {
                val px = minX + (cc + 0.5f) * subW
                val py = minY + (cr + 0.5f) * subH
                val d = hypot((px - bbCx).toDouble(), (py - bbCy).toDouble())
                if (d < bestDist) { bestDist = d; bestPickX = px; bestPickY = py }
            }

            pieces.add(
                Piece(
                    slotIndex = slotIdx,
                    rows = chosen.r,
                    cols = chosen.c,
                    cells = chosen.cells,
                    startX = bbCx,
                    startY = bbCy,
                    pickX = bestPickX,
                    pickY = bestPickY,
                    bounds = RectF(minX.toFloat(), minY.toFloat(), maxX.toFloat(), maxY.toFloat()),
                    avgR = (sr / totN).toInt(),
                    avgG = (sg / totN).toInt(),
                    avgB = (sb / totN).toInt(),
                    avgChroma = (sCh / totN).toFloat(),
                    avgLum = (sLm / totN).toFloat()
                )
            )
        }

        return pieces
    }

    fun scanScreen(bmp: Bitmap, cfg: ConfigStore): ScanResult {
        val boardRect = cfg.boardRect
        val trayRect = cfg.trayRect

        if (!cfg.hasEmptySample) calibrateEmptyColor(bmp, boardRect, cfg)

        val bL = boardRect.left.toInt().coerceIn(0, bmp.width - 2)
        val bT = boardRect.top.toInt().coerceIn(0, bmp.height - 2)
        val bR = boardRect.right.toInt().coerceIn(bL + 1, bmp.width - 1)
        val bB = boardRect.bottom.toInt().coerceIn(bT + 1, bmp.height - 1)
        val bw = bR - bL + 1
        val bh = bB - bT + 1
        val bBuf = IntArray(bw * bh)
        bmp.getPixels(bBuf, 0, bw, bL, bT, bw, bh)

        val cellW = boardRect.width() / 8f
        val cellH = boardRect.height() / 8f

        fun readBoard(er: Int, eg: Int, eb: Int, threshold: Double): Triple<Array<IntArray>, Array<BooleanArray>, Pair<Int, Int>> {
            val board = Array(8) { IntArray(8) }
            val items = Array(8) { BooleanArray(8) }
            var filled = 0
            var itemCnt = 0

            for (r in 0 until 8) {
                for (c in 0 until 8) {
                    val cLeft = boardRect.left + c * cellW
                    val cTop = boardRect.top + r * cellH
                    var sr = 0L; var sg = 0L; var sb = 0L
                    var hitPoints = 0
                    val lums = DoubleArray(16)
                    var idx = 0

                    for (iy in 0..3) {
                        val ly = ((cTop + cellH * (0.24f + iy * 0.17f)).toInt() - bT).coerceIn(0, bh - 1)
                        val rowOff = ly * bw
                        for (ix in 0..3) {
                            val lx = ((cLeft + cellW * (0.24f + ix * 0.17f)).toInt() - bL).coerceIn(0, bw - 1)
                            val p = bBuf[rowOff + lx]
                            val pr = Color.red(p); val pg = Color.green(p); val pb = Color.blue(p)
                            sr += pr; sg += pg; sb += pb
                            lums[idx++] = 0.299 * pr + 0.587 * pg + 0.114 * pb
                            if (colorDiff(pr, pg, pb, er, eg, eb) > threshold * 1.12) hitPoints++
                        }
                    }

                    val avgR = (sr / 16).toInt()
                    val avgG = (sg / 16).toInt()
                    val avgB = (sb / 16).toInt()
                    val avgDiff = colorDiff(avgR, avgG, avgB, er, eg, eb)
                    if (avgDiff > threshold || hitPoints >= 6) {
                        board[r][c] = 1
                        filled++

                        // Phát hiện ô có vật phẩm mục tiêu (ngọc tím, ngọc trắng, kim cương có tương phản lõi cực mạnh so với gạch trơn)
                        val minL = lums.min()
                        val maxL = lums.max()
                        if (maxL - minL > 95.0) {
                            items[r][c] = true
                            itemCnt++
                        }
                    }
                }
            }
            return Triple(board, items, Pair(filled, itemCnt))
        }

        val threshold = cfg.cellThreshold.toDouble()
        var res = readBoard(cfg.emptyR, cfg.emptyG, cfg.emptyB, threshold)
        if (res.third.first >= 58 && isLikelyGameBoard(bmp, boardRect)) {
            calibrateEmptyColor(bmp, boardRect, cfg)
            res = readBoard(cfg.emptyR, cfg.emptyG, cfg.emptyB, threshold)
        }

        val boardCellAvg = (cellW + cellH) / 2f
        val pieces = detectAllTrayPieces(bmp, trayRect, boardCellAvg, cfg.trayScale)
        return ScanResult(res.first, res.second, res.third.first, res.third.second, pieces)
    }

    private fun boardToLong(board: Array<IntArray>): Long {
        var bits = 0L
        for (r in 0 until 8) {
            for (c in 0 until 8) {
                if (board[r][c] != 0) bits = bits or (1L shl (r * 8 + c))
            }
        }
        return bits
    }

    private fun itemsToLong(items: Array<BooleanArray>): Long {
        var bits = 0L
        for (r in 0 until 8) {
            for (c in 0 until 8) {
                if (items[r][c]) bits = bits or (1L shl (r * 8 + c))
            }
        }
        return bits
    }

    private fun buildPiecePlacements(p: Piece): List<Placement> {
        val list = ArrayList<Placement>(64)
        val maxR = 8 - p.rows
        val maxC = 8 - p.cols
        for (r in 0..maxR) {
            for (c in 0..maxC) {
                var mask = 0L
                for ((dr, dc) in p.cells) {
                    mask = mask or (1L shl ((r + dr) * 8 + (c + dc)))
                }
                list.add(Placement(r, c, mask))
            }
        }
        return list
    }

    private fun placeAndClearBit(board: Long, items: Long, mask: Long): Triple<Long, Long, Pair<Int, Int>> {
        var nb = board or mask
        var clearMask = 0L
        var cleared = 0
        for (r in 0 until 8) {
            val rm = ROW_MASKS[r]
            if ((nb and rm) == rm) { clearMask = clearMask or rm; cleared++ }
        }
        for (c in 0 until 8) {
            val cm = COL_MASKS[c]
            if ((nb and cm) == cm) { clearMask = clearMask or cm; cleared++ }
        }
        var itemsCleared = 0
        var ni = items
        if (cleared > 0) {
            itemsCleared = java.lang.Long.bitCount(items and clearMask)
            nb = nb and clearMask.inv()
            ni = items and clearMask.inv()
        }
        return Triple(nb, ni, Pair(cleared, itemsCleared))
    }

    private fun evaluateBoardBit(
        b: Long,
        totalCleared: Int,
        totalItemsCleared: Int,
        clearSteps: Int,
        comboPriority: Boolean
    ): Pair<Double, Double> {
        val filled = java.lang.Long.bitCount(b)

        var transitions = java.lang.Long.bitCount((b xor (b ushr 8)) and 0x00FFFFFFFFFFFFFFL)
        var nearFull = 0
        for (r in 0 until 8) {
            val rowBits = ((b ushr (r * 8)) and 0xFFL).toInt()
            transitions += Integer.bitCount((rowBits xor (rowBits ushr 1)) and 0x7F)
            val cnt = Integer.bitCount(rowBits)
            if (cnt == 6 || cnt == 7) nearFull++
        }
        for (c in 0 until 8) {
            val cnt = java.lang.Long.bitCount(b and COL_MASKS[c])
            if (cnt == 6 || cnt == 7) nearFull++
        }

        var holes4 = 0; var holes3 = 0; var edgeContacts = 0
        for (r in 0 until 8) {
            val rShift = r * 8
            for (c in 0 until 8) {
                val bit = (b ushr (rShift + c)) and 1L
                if (bit == 1L) {
                    if (r == 0 || r == 7) edgeContacts++
                    if (c == 0 || c == 7) edgeContacts++
                } else {
                    val up = if (r == 0) 1 else ((b ushr (rShift - 8 + c)) and 1L).toInt()
                    val dn = if (r == 7) 1 else ((b ushr (rShift + 8 + c)) and 1L).toInt()
                    val lt = if (c == 0) 1 else ((b ushr (rShift + c - 1)) and 1L).toInt()
                    val rt = if (c == 7) 1 else ((b ushr (rShift + c + 1)) and 1L).toInt()
                    val walls = up + dn + lt + rt
                    if (walls == 4) holes4++ else if (walls == 3) holes3++
                }
            }
        }

        var vis = b
        val q = IntArray(64)
        var maxEmptyArea = 0
        var emptyRegions = 0
        for (id in 0 until 64) {
            if (((vis ushr id) and 1L) == 0L) {
                emptyRegions++
                var head = 0; var tail = 0
                vis = vis or (1L shl id); q[tail++] = id
                while (head < tail) {
                    val cur = q[head++]
                    val cr = cur ushr 3; val cc = cur and 7
                    if (cr > 0 && ((vis ushr (cur - 8)) and 1L) == 0L) { vis = vis or (1L shl (cur - 8)); q[tail++] = cur - 8 }
                    if (cr < 7 && ((vis ushr (cur + 8)) and 1L) == 0L) { vis = vis or (1L shl (cur + 8)); q[tail++] = cur + 8 }
                    if (cc > 0 && ((vis ushr (cur - 1)) and 1L) == 0L) { vis = vis or (1L shl (cur - 1)); q[tail++] = cur - 1 }
                    if (cc < 7 && ((vis ushr (cur + 1)) and 1L) == 0L) { vis = vis or (1L shl (cur + 1)); q[tail++] = cur + 1 }
                }
                if (tail > maxEmptyArea) maxEmptyArea = tail
            }
        }

        var fit3x3 = 0; for (m in MASKS_3X3) if ((b and m) == 0L) fit3x3++
        var fit1x5 = 0; for (m in MASKS_1X5) if ((b and m) == 0L) fit1x5++
        var fit5x1 = 0; for (m in MASKS_5X1) if ((b and m) == 0L) fit5x1++
        var fit2x2 = 0; for (m in MASKS_2X2) if ((b and m) == 0L) fit2x2++

        var survival = 0.0
        survival += if (fit3x3 == 0) -155.0 else minOf(fit3x3, 12) * 6.2
        survival += if (fit1x5 == 0) -55.0 else minOf(fit1x5, 10) * 2.2
        survival += if (fit5x1 == 0) -55.0 else minOf(fit5x1, 10) * 2.2
        survival += if (fit2x2 == 0) -90.0 else minOf(fit2x2, 16) * 0.9

        val densityPenalty = if (filled > 32) (filled - 32) * 4.5 else 0.0
        survival += maxEmptyArea * 1.35 +
            edgeContacts * 0.55 +
            nearFull * 2.8 -
            (emptyRegions - 1).coerceAtLeast(0) * 9.0 -
            filled * 2.2 -
            densityPenalty -
            transitions * 2.35 -
            holes4 * 17.5 -
            holes3 * 5.5

        val clearScore = if (totalCleared > 0) {
            val mandatoryKeep = if (comboPriority) 240.0 else 55.0
            mandatoryKeep +
                totalCleared * 68.0 +
                totalCleared * totalCleared * 24.0 +
                clearSteps * 34.0 +
                totalItemsCleared * 45.0
        } else 0.0

        val finalScore = survival + clearScore
        val setupScore = survival + clearScore + nearFull * 18.0
        return Pair(finalScore, setupScore)
    }

    private fun <T> permutations(list: List<T>): List<List<T>> {
        if (list.size <= 1) return listOf(list)
        val result = mutableListOf<List<T>>()
        for (i in list.indices) {
            val rest = list.toMutableList().apply { removeAt(i) }
            for (p in permutations(rest)) result.add(listOf(list[i]) + p)
        }
        return result
    }

    fun findBestMoves(
        scan: ScanResult,
        boardRect: RectF,
        forbiddenFirst: Set<Triple<Int, Int, Int>> = emptySet(),
        comboPriority: Boolean = true
    ): List<Move> {
        if (scan.pieces.isEmpty()) return emptyList()

        val initialBits = boardToLong(scan.board)
        val initialItems = itemsToLong(scan.items)
        val placementMap = HashMap<Int, List<Placement>>(3)
        for (p in scan.pieces) placementMap[p.slotIndex] = buildPiecePlacements(p)

        val perms = permutations(scan.pieces)
        var bestGlobal: Node? = null

        for (order in perms) {
            var beam = listOf(Node(initialBits, initialItems, emptyList(), 0, 0, 0, 0.0, 0.0))
            for ((stepIdx, piece) in order.withIndex()) {
                val placements = placementMap[piece.slotIndex] ?: continue
                val next = ArrayList<Node>(256)
                val isLastStep = (stepIdx == order.lastIndex)

                for (node in beam) {
                    val b = node.board
                    for (pl in placements) {
                        if ((b and pl.mask) != 0L) continue
                        if (stepIdx == 0 && forbiddenFirst.contains(Triple(piece.slotIndex, pl.row, pl.col))) {
                            continue
                        }
                        val (nb, ni, clrPair) = placeAndClearBit(b, node.items, pl.mask)
                        val totClr = node.totalCleared + clrPair.first
                        val totItems = node.totalItemsCleared + clrPair.second
                        val clrSteps = node.clearSteps + if (clrPair.first > 0) 1 else 0
                        val (sc, setupSc) = evaluateBoardBit(nb, totClr, totItems, clrSteps, comboPriority)
                        next.add(
                            Node(
                                nb, ni,
                                node.moves + PlannedStep(piece, pl.row, pl.col, clrPair.first, clrPair.second),
                                totClr, totItems, clrSteps, sc, setupSc
                            )
                        )
                    }
                }
                if (next.isEmpty()) break

                if (isLastStep) {
                    next.sortByDescending { it.score }
                    beam = listOf(next[0])
                } else {
                    val byScore = next.sortedByDescending { it.score }
                    val kept = ArrayList<Node>(36)
                    val seenBoards = HashSet<Long>(64)
                    for (n in byScore) {
                        if (kept.size >= 22) break
                        if (seenBoards.add(n.board)) kept.add(n)
                    }
                    if (comboPriority) {
                        val bySetup = next.sortedByDescending { it.setupScore }
                        for (n in bySetup) {
                            if (kept.size >= 36) break
                            if (seenBoards.add(n.board)) kept.add(n)
                        }
                    }
                    beam = kept
                }
            }

            val top = beam.firstOrNull()
            if (top != null && top.moves.isNotEmpty()) {
                val better = when {
                    bestGlobal == null -> true
                    top.moves.size != bestGlobal.moves.size -> top.moves.size > bestGlobal.moves.size
                    comboPriority && (top.totalCleared > 0) != (bestGlobal.totalCleared > 0) -> top.totalCleared > 0
                    else -> top.score > bestGlobal.score
                }
                if (better) bestGlobal = top
            }
        }

        val chosen = bestGlobal ?: return emptyList()
        val cellW = boardRect.width() / 8f
        val cellH = boardRect.height() / 8f

        return chosen.moves.map { step ->
            val centerCol = step.col + step.piece.cols / 2f
            val centerRow = step.row + step.piece.rows / 2f
            Move(
                step.piece,
                step.row,
                step.col,
                boardRect.left + centerCol * cellW,
                boardRect.top + centerRow * cellH,
                chosen.score,
                step.clears,
                step.itemsCleared
            )
        }
    }
}
