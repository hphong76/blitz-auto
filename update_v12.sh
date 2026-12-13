#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/blitzauto

# 1. Nâng phiên bản lên BlitzAuto v1.2
sed -i 's/v1\.1/v1.2/g' .github/workflows/build.yml
sed -i 's/versionCode = [0-9]*/versionCode = 3/; s/versionName = "[^"]*"/versionName = "1.2"/' app/build.gradle.kts
sed -i 's/v1\.1/v1.2/g' app/src/main/res/values/strings.xml

# 2. ConfigStore.kt — Reset thông số bị trôi của v1.1 sang key sạch v12
cat << 'EOF' > app/src/main/java/com/thp/blitzauto/ConfigStore.kt
package com.thp.blitzauto

import android.content.Context
import android.graphics.RectF

class ConfigStore(context: Context) {
    private val prefs = context.getSharedPreferences("blitzauto_prefs", Context.MODE_PRIVATE)

    var boardRect: RectF
        get() = RectF(
            prefs.getFloat("b_l", 45f),
            prefs.getFloat("b_t", 520f),
            prefs.getFloat("b_r", 1035f),
            prefs.getFloat("b_b", 1510f)
        )
        set(r) {
            prefs.edit()
                .putFloat("b_l", r.left)
                .putFloat("b_t", r.top)
                .putFloat("b_r", r.right)
                .putFloat("b_b", r.bottom)
                .apply()
        }

    var trayRect: RectF
        get() = RectF(
            prefs.getFloat("t_l", 45f),
            prefs.getFloat("t_t", 1820f),
            prefs.getFloat("t_r", 1035f),
            prefs.getFloat("t_b", 2110f)
        )
        set(r) {
            prefs.edit()
                .putFloat("t_l", r.left)
                .putFloat("t_t", r.top)
                .putFloat("t_r", r.right)
                .putFloat("t_b", r.bottom)
                .apply()
        }

    var dragOffsetCells: Float
        get() = prefs.getFloat("drag_offset_cells_v12", 1.80f).coerceIn(0.30f, 5.20f)
        set(v) { prefs.edit().putFloat("drag_offset_cells_v12", v.coerceIn(0.30f, 5.20f)).apply() }

    fun getOffsetYPx(rect: RectF = boardRect): Float {
        val cellH = (rect.height() / 8f).coerceAtLeast(50f)
        return dragOffsetCells * cellH
    }

    var dragOffsetX: Float
        get() = prefs.getFloat("drag_offset_x_v12", 0f)
        set(v) { prefs.edit().putFloat("drag_offset_x_v12", v.coerceIn(-120f, 120f)).apply() }

    var dragGainX: Float
        get() = prefs.getFloat("drag_gain_x_v12", 1.30f).coerceIn(0.70f, 1.75f)
        set(v) { prefs.edit().putFloat("drag_gain_x_v12", v.coerceIn(0.70f, 1.75f)).apply() }

    var dragGainY: Float
        get() = prefs.getFloat("drag_gain_y_v12", 1.25f).coerceIn(0.70f, 1.75f)
        set(v) { prefs.edit().putFloat("drag_gain_y_v12", v.coerceIn(0.70f, 1.75f)).apply() }

    var trayScale: Float
        get() = prefs.getFloat("tray_scale", 0.39f).coerceIn(0.28f, 0.62f)
        set(v) { prefs.edit().putFloat("tray_scale", v.coerceIn(0.28f, 0.62f)).apply() }

    var cellThreshold: Int
        get() = prefs.getInt("cell_threshold", 26).coerceIn(10, 80)
        set(v) { prefs.edit().putInt("cell_threshold", v.coerceIn(10, 80)).apply() }

    var hudEnabled: Boolean
        get() = prefs.getBoolean("hud_enabled", true)
        set(v) { prefs.edit().putBoolean("hud_enabled", v).apply() }

    var comboPriority: Boolean
        get() = prefs.getBoolean("combo_priority", true)
        set(v) { prefs.edit().putBoolean("combo_priority", v).apply() }

    var autoSyncFrame: Boolean
        get() = prefs.getBoolean("auto_sync_frame", false)
        set(v) { prefs.edit().putBoolean("auto_sync_frame", v).apply() }

    var closedLoopAim: Boolean
        get() = prefs.getBoolean("closed_loop_aim", true)
        set(v) { prefs.edit().putBoolean("closed_loop_aim", v).apply() }

    var autoNextLevel: Boolean
        get() = prefs.getBoolean("auto_next_level", false)
        set(v) { prefs.edit().putBoolean("auto_next_level", v).apply() }

    var moveDelayMs: Long
        get() = prefs.getLong("move_delay_ms", 380L).coerceIn(200L, 1200L)
        set(v) { prefs.edit().putLong("move_delay_ms", v.coerceIn(200L, 1200L)).apply() }

    var hasEmptySample: Boolean
        get() = prefs.getBoolean("has_empty_sample", false)
        set(v) { prefs.edit().putBoolean("has_empty_sample", v).apply() }

    var emptyR: Int
        get() = prefs.getInt("empty_r", 26)
        set(v) { prefs.edit().putInt("empty_r", v).apply() }

    var emptyG: Int
        get() = prefs.getInt("empty_g", 34)
        set(v) { prefs.edit().putInt("empty_g", v).apply() }

    var emptyB: Int
        get() = prefs.getInt("empty_b", 62)
        set(v) { prefs.edit().putInt("empty_b", v).apply() }

    fun resetDragPhysics() {
        dragOffsetCells = 1.80f
        dragOffsetX = 0f
        dragGainX = 1.30f
        dragGainY = 1.25f
    }
}
EOF

# 3. BlitzAutoService.kt — Tăng nhịp giữ chờ Unity Lerp dừng hẳn (320ms) + giữ chốt ô 200ms trước khi nhả
cat << 'EOF' > app/src/main/java/com/thp/blitzauto/BlitzAutoService.kt
package com.thp.blitzauto

import android.accessibilityservice.AccessibilityService
import android.accessibilityservice.GestureDescription
import android.graphics.Path
import android.view.accessibility.AccessibilityEvent
import kotlin.math.hypot

class BlitzAutoService : AccessibilityService() {

    companion object {
        @Volatile
        var instance: BlitzAutoService? = null
        @Volatile
        var lastResult: String = "NONE"
    }

    override fun onServiceConnected() {
        super.onServiceConnected()
        instance = this
    }

    override fun onAccessibilityEvent(event: AccessibilityEvent?) {}

    override fun onInterrupt() {}

    override fun onDestroy() {
        super.onDestroy()
        if (instance === this) instance = null
    }

    fun performTap(x: Float, y: Float, onFinished: (() -> Unit)? = null): Boolean {
        val tx = x.coerceAtLeast(4f)
        val ty = y.coerceAtLeast(4f)
        val path = Path().apply { moveTo(tx, ty) }
        val stroke = GestureDescription.StrokeDescription(path, 0L, 65L)
        return dispatchGesture(
            GestureDescription.Builder().addStroke(stroke).build(),
            object : GestureResultCallback() {
                override fun onCompleted(g: GestureDescription?) { onFinished?.invoke() }
                override fun onCancelled(g: GestureDescription?) { onFinished?.invoke() }
            },
            null
        )
    }

    fun performDrag(
        startX: Float,
        startY: Float,
        endX: Float,
        endY: Float,
        durationMs: Long = 410L,
        holdMs: Long = 260L,
        onHoldStarted: (() -> Unit)? = null,
        onFinished: (() -> Unit)? = null
    ): Boolean {
        val sx = startX.coerceAtLeast(4f)
        val sy = startY.coerceAtLeast(4f)
        val ex = endX.coerceAtLeast(4f)
        val ey = endY.coerceAtLeast(4f)

        val movePath = Path().apply { moveTo(sx, sy); lineTo(ex, ey) }
        val dragStroke = GestureDescription.StrokeDescription(movePath, 0L, durationMs.coerceAtLeast(280L), true)
        return dispatchGesture(
            GestureDescription.Builder().addStroke(dragStroke).build(),
            object : GestureResultCallback() {
                override fun onCompleted(g: GestureDescription?) {
                    onHoldStarted?.invoke()
                    val holdPath = Path().apply { moveTo(ex, ey) }
                    val holdStroke = dragStroke.continueStroke(holdPath, 0L, holdMs.coerceAtLeast(180L), false)
                    val ok2 = dispatchGesture(
                        GestureDescription.Builder().addStroke(holdStroke).build(),
                        object : GestureResultCallback() {
                            override fun onCompleted(g2: GestureDescription?) {
                                lastResult = "OK"
                                onFinished?.invoke()
                            }
                            override fun onCancelled(g2: GestureDescription?) {
                                lastResult = "CANCEL_HOLD"
                                onFinished?.invoke()
                            }
                        },
                        null
                    )
                    if (!ok2) { lastResult = "FAIL_HOLD"; onFinished?.invoke() }
                }
                override fun onCancelled(g: GestureDescription?) {
                    lastResult = "CANCEL_DRAG"
                    onFinished?.invoke()
                }
            },
            null
        )
    }

    fun performGuidedDrag(
        startX: Float,
        startY: Float,
        estEndX: Float,
        estEndY: Float,
        dragMs: Long = 320L,
        settleMs: Long = 320L,
        onSettleStarted: () -> Unit,
        getCorrection: () -> Pair<Float, Float>?,
        onFinished: (() -> Unit)? = null
    ): Boolean {
        val sx = startX.coerceAtLeast(4f)
        val sy = startY.coerceAtLeast(4f)
        val ex1 = estEndX.coerceAtLeast(4f)
        val ey1 = estEndY.coerceAtLeast(4f)

        val p1 = Path().apply { moveTo(sx, sy); lineTo(ex1, ey1) }
        val s1 = GestureDescription.StrokeDescription(p1, 0L, dragMs.coerceAtLeast(250L), true)
        return dispatchGesture(
            GestureDescription.Builder().addStroke(s1).build(),
            object : GestureResultCallback() {
                override fun onCompleted(g1: GestureDescription?) {
                    onSettleStarted()
                    val p2 = Path().apply { moveTo(ex1, ey1) }
                    val s2 = s1.continueStroke(p2, 0L, settleMs.coerceAtLeast(280L), true)
                    val ok2 = dispatchGesture(
                        GestureDescription.Builder().addStroke(s2).build(),
                        object : GestureResultCallback() {
                            override fun onCompleted(g2: GestureDescription?) {
                                val corr = getCorrection()
                                val moveDist = if (corr != null) {
                                    hypot((corr.first - ex1).toDouble(), (corr.second - ey1).toDouble())
                                } else 0.0

                                if (corr != null && moveDist > 7.0) {
                                    val ex2 = corr.first.coerceAtLeast(4f)
                                    val ey2 = corr.second.coerceAtLeast(4f)
                                    val corrDur = (140L + (moveDist * 0.45).toLong()).coerceIn(150L, 280L)
                                    val p3 = Path().apply { moveTo(ex1, ey1); lineTo(ex2, ey2) }
                                    val s3 = s2.continueStroke(p3, 0L, corrDur, true)
                                    val ok3 = dispatchGesture(
                                        GestureDescription.Builder().addStroke(s3).build(),
                                        object : GestureResultCallback() {
                                            override fun onCompleted(g3: GestureDescription?) {
                                                val p4 = Path().apply { moveTo(ex2, ey2) }
                                                val s4 = s3.continueStroke(p4, 0L, 200L, false)
                                                val ok4 = dispatchGesture(
                                                    GestureDescription.Builder().addStroke(s4).build(),
                                                    object : GestureResultCallback() {
                                                        override fun onCompleted(g4: GestureDescription?) {
                                                            lastResult = "OK_AIM"
                                                            onFinished?.invoke()
                                                        }
                                                        override fun onCancelled(g4: GestureDescription?) {
                                                            lastResult = "CANCEL_DROP"
                                                            onFinished?.invoke()
                                                        }
                                                    },
                                                    null
                                                )
                                                if (!ok4) { lastResult = "FAIL_DROP"; onFinished?.invoke() }
                                            }
                                            override fun onCancelled(g3: GestureDescription?) {
                                                lastResult = "CANCEL_CORR"
                                                onFinished?.invoke()
                                            }
                                        },
                                        null
                                    )
                                    if (!ok3) { lastResult = "FAIL_CORR"; onFinished?.invoke() }
                                } else {
                                    val p3 = Path().apply { moveTo(ex1, ey1) }
                                    val s3 = s2.continueStroke(p3, 0L, 120L, false)
                                    val ok3 = dispatchGesture(
                                        GestureDescription.Builder().addStroke(s3).build(),
                                        object : GestureResultCallback() {
                                            override fun onCompleted(g3: GestureDescription?) {
                                                lastResult = if (corr != null) "OK_LOCK" else "OK_EST"
                                                onFinished?.invoke()
                                            }
                                            override fun onCancelled(g3: GestureDescription?) {
                                                lastResult = "CANCEL_HOLD"
                                                onFinished?.invoke()
                                            }
                                        },
                                        null
                                    )
                                    if (!ok3) { lastResult = "FAIL_HOLD"; onFinished?.invoke() }
                                }
                            }
                            override fun onCancelled(g2: GestureDescription?) {
                                lastResult = "CANCEL_SETTLE"
                                onFinished?.invoke()
                            }
                        },
                        null
                    )
                    if (!ok2) { lastResult = "FAIL_SETTLE"; onFinished?.invoke() }
                }
                override fun onCancelled(g1: GestureDescription?) {
                    lastResult = "CANCEL_DRAG"
                    onFinished?.invoke()
                }
            },
            null
        )
    }

    fun performSingleProbe(
        sx: Float,
        sy: Float,
        tx: Float,
        ty: Float,
        retX: Float,
        retY: Float,
        onHoldAtTarget: () -> Unit,
        onFinished: (String) -> Unit
    ): Boolean {
        val p1 = Path().apply { moveTo(sx, sy); lineTo(tx, ty) }
        val s1 = GestureDescription.StrokeDescription(p1, 0L, 260L, true)
        return dispatchGesture(
            GestureDescription.Builder().addStroke(s1).build(),
            object : GestureResultCallback() {
                override fun onCompleted(g1: GestureDescription?) {
                    onHoldAtTarget()
                    val p2 = Path().apply { moveTo(tx, ty) }
                    val s2 = s1.continueStroke(p2, 0L, 320L, true)
                    val ok2 = dispatchGesture(
                        GestureDescription.Builder().addStroke(s2).build(),
                        object : GestureResultCallback() {
                            override fun onCompleted(g2: GestureDescription?) {
                                val p3 = Path().apply { moveTo(tx, ty); lineTo(retX, retY) }
                                val s3 = s2.continueStroke(p3, 0L, 260L, false)
                                val ok3 = dispatchGesture(
                                    GestureDescription.Builder().addStroke(s3).build(),
                                    object : GestureResultCallback() {
                                        override fun onCompleted(g3: GestureDescription?) = onFinished("OK")
                                        override fun onCancelled(g3: GestureDescription?) = onFinished("CANCEL_RET")
                                    },
                                    null
                                )
                                if (!ok3) onFinished("FAIL_RET")
                            }
                            override fun onCancelled(g2: GestureDescription?) = onFinished("CANCEL_HOLD")
                        },
                        null
                    )
                    if (!ok2) onFinished("FAIL_HOLD")
                }
                override fun onCancelled(g1: GestureDescription?) = onFinished("CANCEL_START")
            },
            null
        )
    }
}
EOF

# 4. BlitzSolver.kt — Nâng cấp locateFloatingBlock sang So khớp Khuôn hình 2D bằng Integral Image (miễn nhiễm dải sáng nổ hàng & bóng mờ)
python3 - << 'PYEOF'
with open("app/src/main/java/com/thp/blitzauto/BlitzSolver.kt", "r", encoding="utf-8") as f:
    src = f.read()

start_marker = "    // Định vị gạch đang bay"
end_marker = "    fun countChangedSamples("

s_idx = src.find(start_marker)
e_idx = src.find(end_marker)
assert s_idx != -1 and e_idx != -1, "Không tìm thấy hàm locateFloatingBlock trong BlitzSolver.kt"

new_func = '''    // Định vị gạch đang bay bằng So khớp Khuôn hình 2D (Integral Image) -> miễn nhiễm dải sáng nổ hàng & bóng mờ!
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

'''

with open("app/src/main/java/com/thp/blitzauto/BlitzSolver.kt", "w", encoding="utf-8") as f:
    f.write(src[:s_idx] + new_func + src[e_idx:])
print("✅ Đã nâng cấp BlitzSolver.kt sang 2D Shape-Template Matching!")
PYEOF

# 5. OverlayService.kt — Khóa thông số lực kéo (không cho AUTO ghi đè bậy), chờ 155ms hết Unity Lerp rồi mới đo
python3 - << 'PYEOF'
with open("app/src/main/java/com/thp/blitzauto/OverlayService.kt", "r", encoding="utf-8") as f:
    src = f.read()

# Đổi nhãn v1.1 -> v1.2
src = src.replace("v1.1", "v1.2")

# Tăng thời gian chờ Unity Lerp dừng hẳn từ 85ms / 75ms / 65ms lên 155ms / 150ms / 120ms và dùng settleMs = 320L
src = src.replace("captureFreshPostStopFrame(85L)", "captureFreshPostStopFrame(155L)")
src = src.replace("captureFreshPostStopFrame(75L)", "captureFreshPostStopFrame(150L)")
src = src.replace("captureFreshPostStopFrame(65L)", "captureFreshPostStopFrame(125L)")
src = src.replace("settleMs = 260L", "settleMs = 320L")
src = src.replace("holdMs = 230L", "holdMs = 260L")

# Truyền tọa độ gợi ý (targetCenterX, targetCenterY) cho locateFloatingBlock trong executeSingleMove
src = src.replace(
    "BlitzSolver.locateFloatingBlock(refBefore, hoverSnap, mv.piece, boardNow)",
    "BlitzSolver.locateFloatingBlock(refBefore, hoverSnap, mv.piece, boardNow, mv.targetCenterX, mv.targetCenterY)"
)

# KHÓA KHÔNG CHO learnPhysicsFromHover GHI ĐÈ Gx & Y TRONG LÚC CHẠY AUTO (chỉ tính sai số chỉnh trực tiếp Δ!)
old_learn = '''    // Tự học Gx & LiftY từ vị trí thực tế viên gạch đang lơ lửng (chạy cho CẢ bám đích 4 nhịp lẫn kéo 2 nhịp!)
    private fun learnPhysicsFromHover(
        mv: Move,
        loc: FloatingLocateResult,
        startTouchX: Float,
        startTouchY: Float,
        estEndX: Float,
        estEndY: Float,
        boardNow: android.graphics.RectF
    ): Pair<Float, Float> {
        val cellW = boardNow.width() / 8f
        val cellH = boardNow.height() / 8f
        val errX = mv.targetCenterX - loc.centerX
        val errY = mv.targetCenterY - loc.centerY

        var effGx = cfg.dragGainX
        val fingerDx = estEndX - startTouchX
        val visualDx = loc.centerX - mv.piece.startX
        if (abs(fingerDx) > cellW * 1.15f && fingerDx * visualDx > 0f) {
            val measuredGx = visualDx / fingerDx
            if (measuredGx in 0.72f..1.72f) {
                effGx = measuredGx
                cfg.dragGainX = cfg.dragGainX * 0.45f + measuredGx * 0.55f
            }
        }

        val gy = cfg.dragGainY
        val measuredLiftCells = (mv.piece.startY + gy * (estEndY - startTouchY) - loc.centerY) / cellH
        if (measuredLiftCells in 0.35f..4.80f && abs(errY) > 12f) {
            cfg.dragOffsetCells = cfg.dragOffsetCells * 0.50f + measuredLiftCells * 0.50f
        }
        updateHeaderText()
        return Pair(errX / effGx, errY / gy)
    }'''

new_learn = '''    // Chỉ tính vector chỉnh trực tiếp về tâm đích — KHÔNG ghi đè Gx/Y trong lúc AUTO tránh trôi thông số!
    private fun learnPhysicsFromHover(
        mv: Move,
        loc: FloatingLocateResult,
        startTouchX: Float,
        startTouchY: Float,
        estEndX: Float,
        estEndY: Float,
        boardNow: android.graphics.RectF
    ): Pair<Float, Float> {
        val errX = mv.targetCenterX - loc.centerX
        val errY = mv.targetCenterY - loc.centerY
        val gx = cfg.dragGainX.coerceIn(0.70f, 1.75f)
        val gy = cfg.dragGainY.coerceIn(0.70f, 1.75f)
        return Pair(errX / gx, errY / gy)
    }'''

assert old_learn in src, "Không tìm thấy hàm learnPhysicsFromHover trong OverlayService.kt"
src = src.replace(old_learn, new_learn)

with open("app/src/main/java/com/thp/blitzauto/OverlayService.kt", "w", encoding="utf-8") as f:
    f.write(src)
print("✅ Đã cập nhật OverlayService.kt v1.2 (khóa lực kéo + đợi hết Lerp 155ms)!")
PYEOF

# 6. MainActivity.kt — Cập nhật nhãn v1.2
sed -i 's/v1\.1/v1.2/g; s/Y=1\.75ô/Y=1.80ô/g' app/src/main/java/com/thp/blitzauto/MainActivity.kt

git add .
git commit -m "Release BlitzAuto v1.2: 2D shape-template servo (immune to clear glow), 155ms lerp settle, freeze Gx/Y during auto"
git push origin main
echo "✅ Đã đẩy BlitzAuto v1.2 lên GitHub!"

