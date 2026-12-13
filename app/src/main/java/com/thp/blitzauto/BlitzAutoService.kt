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

    // Kéo 2 nhịp ổn định nhất trên Samsung + cho phép chụp đo vị trí gạch thật giữa nhịp giữ
    fun performDrag(
        startX: Float,
        startY: Float,
        endX: Float,
        endY: Float,
        durationMs: Long = 410L,
        holdMs: Long = 220L,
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
                    val holdStroke = dragStroke.continueStroke(holdPath, 0L, holdMs.coerceAtLeast(160L), false)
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

    // Kéo bám đích vòng kín KHÔNG BAO GIỜ chặn luồng chính trong onCompleted
    fun performGuidedDrag(
        startX: Float,
        startY: Float,
        estEndX: Float,
        estEndY: Float,
        dragMs: Long = 330L,
        settleMs: Long = 260L,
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
                    val s2 = s1.continueStroke(p2, 0L, settleMs.coerceAtLeast(220L), true)
                    val ok2 = dispatchGesture(
                        GestureDescription.Builder().addStroke(s2).build(),
                        object : GestureResultCallback() {
                            override fun onCompleted(g2: GestureDescription?) {
                                val corr = getCorrection()
                                val moveDist = if (corr != null) {
                                    hypot((corr.first - ex1).toDouble(), (corr.second - ey1).toDouble())
                                } else 0.0

                                if (corr != null && moveDist > 8.0) {
                                    val ex2 = corr.first.coerceAtLeast(4f)
                                    val ey2 = corr.second.coerceAtLeast(4f)
                                    val corrDur = (130L + (moveDist * 0.45).toLong()).coerceIn(140L, 280L)
                                    val p3 = Path().apply { moveTo(ex1, ey1); lineTo(ex2, ey2) }
                                    val s3 = s2.continueStroke(p3, 0L, corrDur, true)
                                    val ok3 = dispatchGesture(
                                        GestureDescription.Builder().addStroke(s3).build(),
                                        object : GestureResultCallback() {
                                            override fun onCompleted(g3: GestureDescription?) {
                                                val p4 = Path().apply { moveTo(ex2, ey2) }
                                                val s4 = s3.continueStroke(p4, 0L, 165L, false)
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
                                    val s3 = s2.continueStroke(p3, 0L, 110L, false)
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

    // Đo 1 điểm cực gọn (chỉ 3 nhịp: tới điểm đo -> giữ 240ms -> trả về khay nhả) tránh lỗi 5 nhịp bị Samsung hủy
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
                    val s2 = s1.continueStroke(p2, 0L, 250L, true)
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
