#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/blitzauto

# 1. Nâng phiên bản lên BlitzAuto v1.1
sed -i 's/v1\.0/v1.1/g' .github/workflows/build.yml
sed -i 's/versionCode = [0-9]*/versionCode = 2/; s/versionName = "[^"]*"/versionName = "1.1"/' app/build.gradle.kts
sed -i 's/v1\.0/v1.1/g' app/src/main/res/values/strings.xml

# 2. ConfigStore.kt — Áp dụng mặc định chuẩn Block Blitz (Gx=1.30, Gy=1.25, Y=1.75ô) bằng key mới v11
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

    // Key v11 để tự reset khỏi thông số cũ Gx=1.00 gây văng mép phải ở v1.0
    var dragOffsetCells: Float
        get() = prefs.getFloat("drag_offset_cells_v11", 1.75f).coerceIn(0.30f, 5.20f)
        set(v) { prefs.edit().putFloat("drag_offset_cells_v11", v.coerceIn(0.30f, 5.20f)).apply() }

    fun getOffsetYPx(rect: RectF = boardRect): Float {
        val cellH = (rect.height() / 8f).coerceAtLeast(50f)
        return dragOffsetCells * cellH
    }

    var dragOffsetX: Float
        get() = prefs.getFloat("drag_offset_x_v11", 0f)
        set(v) { prefs.edit().putFloat("drag_offset_x_v11", v.coerceIn(-120f, 120f)).apply() }

    var dragGainX: Float
        get() = prefs.getFloat("drag_gain_x_v11", 1.30f).coerceIn(0.70f, 1.75f)
        set(v) { prefs.edit().putFloat("drag_gain_x_v11", v.coerceIn(0.70f, 1.75f)).apply() }

    var dragGainY: Float
        get() = prefs.getFloat("drag_gain_y_v11", 1.25f).coerceIn(0.70f, 1.75f)
        set(v) { prefs.edit().putFloat("drag_gain_y_v11", v.coerceIn(0.70f, 1.75f)).apply() }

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
        dragOffsetCells = 1.75f
        dragOffsetX = 0f
        dragGainX = 1.30f
        dragGainY = 1.25f
    }
}
EOF

# 3. BlitzAutoService.kt — Thêm onHoldStarted cho performDrag 2 nhịp + tách Probe thành cú ngắn 3 nhịp (không bị Samsung hủy)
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
EOF

# 4. OverlayService.kt — Bỏ await trên Main Thread + Tự học Gx/Y trong cả kéo 2 nhịp + Probe 2 lần độc lập
cat << 'EOF' > app/src/main/java/com/thp/blitzauto/OverlayService.kt
package com.thp.blitzauto

import android.app.Activity
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.drawable.GradientDrawable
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
import android.util.DisplayMetrics
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import android.widget.Toast
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit
import java.util.concurrent.atomic.AtomicReference
import kotlin.math.abs

class OverlayService : Service() {

    private lateinit var wm: WindowManager
    private lateinit var cfg: ConfigStore
    private val mainHandler = Handler(Looper.getMainLooper())

    private var mediaProjection: MediaProjection? = null
    private var virtualDisplay: VirtualDisplay? = null
    private var imageReader: ImageReader? = null
    private var captureThread: HandlerThread? = null
    private var captureHandler: Handler? = null

    private var screenW = 1080
    private var screenH = 2400
    private var screenDpi = 420

    private val frameLock = Any()
    private var latestBitmap: Bitmap? = null
    private var lastFrameTick = 0L
    @Volatile private var frameSeq = 0L
    @Volatile private var urgentCapture = false

    private val settledLock = Any()
    private var settledHudBitmap: Bitmap? = null

    private var barView: View? = null
    private var barParams: WindowManager.LayoutParams? = null
    private var hudView: BlitzHudView? = null
    private var calibOverlay: View? = null
    private var headerText: TextView? = null
    private var statusText: TextView? = null
    private var btnAuto: Button? = null
    private var btnAutoSoi: Button? = null
    private var btnHud: Button? = null

    @Volatile private var autoRunning = false
    @Volatile private var autoSoiRunning = false
    @Volatile private var busyWorker = false

    private val failedMoves = mutableSetOf<Triple<Int, Int, Int>>()
    private var retryTargetKey: Triple<Int, Int, Int>? = null
    private var retryCorrectionDelta: Pair<Float, Float>? = null
    private var consecutiveFails = 0
    private var guidedCancelCount = 0
    private var noBoardTicks = 0

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        wm = getSystemService(Context.WINDOW_SERVICE) as WindowManager
        cfg = ConfigStore(this)

        startForegroundNotif()
        initScreenMetrics()

        val resultCode = intent?.getIntExtra("resultCode", Activity.RESULT_CANCELED) ?: Activity.RESULT_CANCELED
        @Suppress("DEPRECATION")
        val data = intent?.getParcelableExtra<Intent>("data")

        if (resultCode == Activity.RESULT_OK && data != null) {
            setupMediaProjection(resultCode, data)
            showHudOverlay()
            showControlBar()
            updateHeaderText()
        } else {
            Toast.makeText(this, "Chưa cấp quyền ghi màn hình!", Toast.LENGTH_SHORT).show()
            stopSelf()
        }
        return START_NOT_STICKY
    }

    private fun startForegroundNotif() {
        val chId = "blitzauto_ch"
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        nm.createNotificationChannel(
            NotificationChannel(chId, "BlitzAuto v1.1 Service", NotificationManager.IMPORTANCE_LOW)
        )
        val notif = Notification.Builder(this, chId)
            .setContentTitle("BlitzAuto v1.1 • Block Blitz Pro")
            .setContentText("Lực kéo Gx/Gy tự học + Bám đích không hủy")
            .setSmallIcon(android.R.drawable.ic_media_play)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            startForeground(303, notif, ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PROJECTION)
        } else {
            startForeground(303, notif)
        }
    }

    private fun initScreenMetrics() {
        screenDpi = resources.displayMetrics.densityDpi
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val b = wm.currentWindowMetrics.bounds
            screenW = b.width()
            screenH = b.height()
        } else {
            val dm = DisplayMetrics()
            @Suppress("DEPRECATION")
            wm.defaultDisplay.getRealMetrics(dm)
            screenW = dm.widthPixels
            screenH = dm.heightPixels
        }
    }

    private fun releaseMediaProjection() {
        try { virtualDisplay?.release() } catch (_: Exception) {}
        virtualDisplay = null
        try { imageReader?.close() } catch (_: Exception) {}
        imageReader = null
        try { mediaProjection?.stop() } catch (_: Exception) {}
        mediaProjection = null
        try { captureThread?.quitSafely() } catch (_: Exception) {}
        captureThread = null
        captureHandler = null
        synchronized(frameLock) {
            latestBitmap?.recycle()
            latestBitmap = null
        }
    }

    private fun setupMediaProjection(resultCode: Int, data: Intent) {
        releaseMediaProjection()
        val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
        val mp = mpm.getMediaProjection(resultCode, data)
        mediaProjection = mp

        captureThread = HandlerThread("BlitzCaptureThread").apply { start() }
        captureHandler = Handler(captureThread!!.looper)

        mp.registerCallback(object : MediaProjection.Callback() {
            override fun onStop() {
                if (mediaProjection === mp) {
                    autoRunning = false
                    autoSoiRunning = false
                    mainHandler.post { stopSelf() }
                }
            }
        }, captureHandler)

        imageReader = ImageReader.newInstance(screenW, screenH, PixelFormat.RGBA_8888, 2)
        imageReader?.setOnImageAvailableListener({ reader ->
            val img = try { reader.acquireLatestImage() } catch (_: Exception) { null } ?: return@setOnImageAvailableListener
            val now = System.currentTimeMillis()
            if (!urgentCapture && now - lastFrameTick < 22L) {
                img.close()
                return@setOnImageAvailableListener
            }
            lastFrameTick = now
            try {
                val plane = img.planes[0]
                val buf = plane.buffer
                val pixelStride = plane.pixelStride
                val rowStride = plane.rowStride
                val rowPadding = rowStride - pixelStride * screenW
                val rawBmp = Bitmap.createBitmap(
                    screenW + rowPadding / pixelStride,
                    screenH,
                    Bitmap.Config.ARGB_8888
                )
                rawBmp.copyPixelsFromBuffer(buf)
                val clean = Bitmap.createBitmap(rawBmp, 0, 0, screenW, screenH)
                if (clean !== rawBmp) rawBmp.recycle()

                synchronized(frameLock) {
                    latestBitmap?.recycle()
                    latestBitmap = clean
                    frameSeq++
                }
            } catch (_: Exception) {
            } finally {
                img.close()
            }
        }, captureHandler)

        virtualDisplay = mp.createVirtualDisplay(
            "BlitzAutoCapture",
            screenW, screenH, screenDpi,
            DisplayManager.VIRTUAL_DISPLAY_FLAG_AUTO_MIRROR,
            imageReader?.surface, null, captureHandler
        )
    }

    private fun getSnapshotCopy(): Bitmap? {
        synchronized(frameLock) {
            val b = latestBitmap ?: return null
            if (b.isRecycled) return null
            return b.copy(Bitmap.Config.ARGB_8888, false)
        }
    }

    private fun captureFreshPostStopFrame(initialWaitMs: Long = 80L): Bitmap? {
        urgentCapture = true
        try {
            Thread.sleep(initialWaitMs)
            val seq0 = frameSeq
            var waited = 0
            while (frameSeq == seq0 && waited < 95) {
                Thread.sleep(15L)
                waited += 15
            }
            return getSnapshotCopy()
        } finally {
            urgentCapture = false
        }
    }

    private fun setSettledHudSnapshot(bmp: Bitmap?) {
        synchronized(settledLock) {
            settledHudBitmap?.recycle()
            settledHudBitmap = bmp
        }
    }

    private fun updateHeaderText() {
        val yStr = "%.2f".format(cfg.dragOffsetCells)
        val gxStr = "%.2f".format(cfg.dragGainX)
        val gyStr = "%.2f".format(cfg.dragGainY)
        val lockIcon = if (cfg.autoSyncFrame) "🔄" else "🔒"
        mainHandler.post {
            headerText?.text = "⚡ BLITZ v1.1 $lockIcon Y:${yStr}ô Gx:$gxStr Gy:$gyStr"
        }
    }

    private fun getSafeMinScanY(barHidden: Boolean): Int {
        if (barHidden) return 0
        val p = barParams ?: return 0
        val h = barView?.height ?: 190
        return if (p.y < screenH * 0.35f) (p.y + h + 8) else 0
    }

    private fun syncBoardLayoutIfNeeded(snap: Bitmap, barHidden: Boolean): Boolean {
        if (!cfg.autoSyncFrame) return false
        val det = BlitzSolver.autoDetectFrames(snap, getSafeMinScanY(barHidden)) ?: return false
        if (!BlitzSolver.isLikelyGameBoard(snap, det.boardRect)) return false
        val cur = cfg.boardRect
        val delta = maxOf(
            abs(det.boardRect.left - cur.left),
            abs(det.boardRect.top - cur.top),
            abs(det.boardRect.right - cur.right),
            abs(det.boardRect.bottom - cur.bottom)
        )
        if (delta > 12f) {
            cfg.boardRect = det.boardRect
            cfg.trayRect = det.trayRect
            BlitzSolver.calibrateEmptyColor(snap, cfg.boardRect, cfg)
            failedMoves.clear()
            retryTargetKey = null
            retryCorrectionDelta = null
            updateHeaderText()
            return true
        }
        return false
    }

    private fun barOverlapsGame(): Boolean {
        val p = barParams ?: return false
        val h = barView?.height ?: 200
        val barTop = p.y.toFloat()
        val barBot = barTop + h
        val ovB = barBot > cfg.boardRect.top - 12f && barTop < cfg.boardRect.bottom + 12f
        val ovT = barBot > cfg.trayRect.top - 12f && barTop < cfg.trayRect.bottom + 12f
        return ovB || ovT
    }

    private fun captureCleanSnapshot(forceHideBar: Boolean = false): Bitmap? {
        val hideBar = forceHideBar || barOverlapsGame()
        urgentCapture = true
        try {
            val seqBefore = frameSeq
            val latch = CountDownLatch(1)
            mainHandler.post {
                hudView?.visibility = View.GONE
                if (hideBar) barView?.visibility = View.GONE
                latch.countDown()
            }
            latch.await(120L, TimeUnit.MILLISECONDS)

            var waited = 0
            while (frameSeq == seqBefore && waited < 200) {
                Thread.sleep(20L)
                waited += 20
            }
            Thread.sleep(25L)
            return getSnapshotCopy()
        } finally {
            urgentCapture = false
        }
    }

    private fun captureStableCleanSnapshot(): Bitmap? {
        var prev = captureCleanSnapshot(forceHideBar = false) ?: return null
        for (i in 0 until 2) {
            Thread.sleep(125L)
            val curr = getSnapshotCopy() ?: return prev
            if (BlitzSolver.isFrameStable(prev, curr, cfg.boardRect, cfg.trayRect)) {
                prev.recycle()
                return curr
            }
            prev.recycle()
            prev = curr
        }
        return prev
    }

    private fun updateKeepScreenOn() {
        mainHandler.post {
            val v = barView ?: return@post
            val p = barParams ?: return@post
            val keep = autoRunning || autoSoiRunning
            val newFlags = if (keep) {
                p.flags or WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            } else {
                p.flags and WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON.inv()
            }
            if (newFlags != p.flags) {
                p.flags = newFlags
                try { wm.updateViewLayout(v, p) } catch (_: Exception) {}
            }
        }
    }

    private fun updateStatus(msg: String) {
        mainHandler.post { statusText?.text = msg }
    }

    private fun showHudOverlay() {
        if (hudView != null) return
        val hud = BlitzHudView(this).apply {
            visibility = if (cfg.hudEnabled) View.VISIBLE else View.GONE
        }
        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_TOUCHABLE or
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }
        hudView = hud
        wm.addView(hud, params)
    }

    private fun showControlBar() {
        if (barView != null) return

        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(12, 10, 12, 10)
            background = GradientDrawable().apply {
                setColor(Color.argb(242, 14, 20, 36))
                cornerRadius = 22f
                setStroke(3, Color.rgb(90, 245, 195))
            }
        }

        val header = TextView(this).apply {
            text = "⚡ BLITZ v1.1 🔒 Y:${"%.2f".format(cfg.dragOffsetCells)}ô Gx:${"%.2f".format(cfg.dragGainX)} Gy:${"%.2f".format(cfg.dragGainY)}"
            setTextColor(Color.rgb(100, 245, 200))
            textSize = 10.5f
        }
        headerText = header

        statusText = TextView(this).apply {
            text = "v1.1 đã chuẩn hóa Gx:1.30! Bấm 🧲 ĐO KÉO rồi 1 NƯỚC."
            setTextColor(Color.rgb(225, 240, 255))
            textSize = 10.5f
        }

        val row1 = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; setPadding(0, 7, 0, 0) }
        val row2 = LinearLayout(this).apply { orientation = LinearLayout.HORIZONTAL; setPadding(0, 5, 0, 0) }

        fun makeBtn(label: String, bgColor: Int, onClick: () -> Unit): Button {
            return Button(this).apply {
                text = label
                textSize = 9.5f
                setTextColor(Color.WHITE)
                setPadding(8, 5, 8, 5)
                minWidth = 0; minimumWidth = 0; minHeight = 0; minimumHeight = 0
                background = GradientDrawable().apply { setColor(bgColor); cornerRadius = 12f }
                layoutParams = LinearLayout.LayoutParams(
                    LinearLayout.LayoutParams.WRAP_CONTENT,
                    LinearLayout.LayoutParams.WRAP_CONTENT
                ).apply { setMargins(3, 0, 3, 0) }
                setOnClickListener { onClick() }
            }
        }

        btnAuto = makeBtn("▶ AUTO", Color.rgb(24, 150, 95)) {
            autoRunning = !autoRunning
            if (autoRunning) {
                autoSoiRunning = false
                btnAutoSoi?.text = "👁 A-SOI"
                btnAuto?.text = "⏹ DỪNG"
                setSettledHudSnapshot(null)
                failedMoves.clear(); retryTargetKey = null; retryCorrectionDelta = null
                consecutiveFails = 0; noBoardTicks = 0
                updateKeepScreenOn()
                updateStatus("⚡ BlitzAuto v1.1 đang chạy...")
                runAutoLoop()
            } else {
                btnAuto?.text = "▶ AUTO"
                updateKeepScreenOn()
                updateStatus("Đã dừng AUTO.")
            }
        }

        btnAutoSoi = makeBtn("👁 A-SOI", Color.rgb(138, 68, 205)) {
            autoSoiRunning = !autoSoiRunning
            if (autoSoiRunning) {
                autoRunning = false
                btnAuto?.text = "▶ AUTO"
                btnAutoSoi?.text = "⏹ A-SOI"
                cfg.hudEnabled = true; btnHud?.text = "HUD"
                setSettledHudSnapshot(null)
                updateKeepScreenOn()
                updateStatus("👁 A-SOI: đang đọc bàn cờ & khối khay...")
                startAutoSoiWatcher()
            } else {
                btnAutoSoi?.text = "👁 A-SOI"
                setSettledHudSnapshot(null)
                updateKeepScreenOn()
                updateStatus("Đã tắt A-SOI.")
            }
        }

        val btnStep = makeBtn("1 NƯỚC", Color.rgb(42, 110, 190)) {
            if (!busyWorker) {
                autoSoiRunning = false; btnAutoSoi?.text = "👁 A-SOI"
                setSettledHudSnapshot(null)
                executeSingleMove(isAuto = false)
            }
        }

        val btnProbe = makeBtn("🧲 ĐO KÉO", Color.rgb(15, 138, 168)) {
            if (!busyWorker) runPhysicsCalibrationProbe()
        }

        val btnScan = makeBtn("SOI", Color.rgb(75, 95, 165)) {
            if (!busyWorker) analyzeAndDrawHud("SOI")
        }

        val btnYUp = makeBtn("▲Y-", Color.rgb(72, 88, 115)) {
            cfg.dragOffsetCells = (cfg.dragOffsetCells - 0.10f).coerceIn(0.30f, 5.20f)
            updateHeaderText()
            updateStatus("Đẩy điểm thả LÊN: Y = ${"%.2f".format(cfg.dragOffsetCells)} ô")
        }

        val btnYDown = makeBtn("▼Y+", Color.rgb(72, 88, 115)) {
            cfg.dragOffsetCells = (cfg.dragOffsetCells + 0.10f).coerceIn(0.30f, 5.20f)
            updateHeaderText()
            updateStatus("Kéo điểm thả XUỐNG: Y = ${"%.2f".format(cfg.dragOffsetCells)} ô")
        }

        val btnAutoCalib = makeBtn("🎯 TỰ CĂN", Color.rgb(210, 115, 25)) {
            if (!busyWorker) runQuickAutoCalibrate()
        }

        val btnCalib = makeBtn("KHUNG", Color.rgb(165, 110, 30)) {
            autoRunning = false; autoSoiRunning = false
            btnAuto?.text = "▶ AUTO"; btnAutoSoi?.text = "👁 A-SOI"
            setSettledHudSnapshot(null); updateKeepScreenOn()
            openCalibration()
        }

        btnHud = makeBtn(if (cfg.hudEnabled) "HUD" else "ẨN", Color.rgb(25, 130, 155)) {
            val next = !cfg.hudEnabled
            cfg.hudEnabled = next
            btnHud?.text = if (next) "HUD" else "ẨN"
            hudView?.visibility = if (next) View.VISIBLE else View.GONE
            if (!next) {
                hudView?.clearAnalysis()
                if (autoSoiRunning) {
                    autoSoiRunning = false; btnAutoSoi?.text = "👁 A-SOI"
                    setSettledHudSnapshot(null); updateKeepScreenOn()
                }
            }
        }

        val btnClose = makeBtn("X", Color.rgb(185, 42, 48)) {
            autoRunning = false; autoSoiRunning = false
            stopSelf()
        }

        row1.addView(btnAuto); row1.addView(btnAutoSoi); row1.addView(btnStep); row1.addView(btnProbe); row1.addView(btnScan)
        row2.addView(btnYUp); row2.addView(btnYDown); row2.addView(btnAutoCalib); row2.addView(btnCalib); row2.addView(btnHud); row2.addView(btnClose)
        root.addView(header); root.addView(statusText); root.addView(row1); root.addView(row2)

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,
            PixelFormat.TRANSLUCENT
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = 16; y = 32
        }

        var dX = 0f; var dY = 0f; var sX = 0; var sY = 0
        header.setOnTouchListener { _, ev ->
            when (ev.action) {
                MotionEvent.ACTION_DOWN -> { sX = params.x; sY = params.y; dX = ev.rawX; dY = ev.rawY; true }
                MotionEvent.ACTION_MOVE -> {
                    params.x = sX + (ev.rawX - dX).toInt()
                    params.y = sY + (ev.rawY - dY).toInt()
                    wm.updateViewLayout(root, params); true
                }
                else -> false
            }
        }

        barView = root; barParams = params
        wm.addView(root, params)
    }

    // Đo lực kéo tách thành 2 cú ngắn 3-nhịp độc lập (không bị Samsung hủy như chuỗi 5 nhịp cũ)
    private fun runPhysicsCalibrationProbe() {
        val acc = BlitzAutoService.instance
        if (acc == null) {
            updateStatus("⚠ Chưa bật Dịch vụ Hỗ trợ (BlitzAuto v1.1)!")
            return
        }
        autoRunning = false; autoSoiRunning = false
        btnAuto?.text = "▶ AUTO"; btnAutoSoi?.text = "👁 A-SOI"
        setSettledHudSnapshot(null); updateKeepScreenOn()

        busyWorker = true
        updateStatus("🧲 Đang đo điểm 1/2 (giữ yên màn hình)...")

        Thread {
            var beforeSnap: Bitmap? = null
            try {
                beforeSnap = captureCleanSnapshot(forceHideBar = true)
                if (beforeSnap == null) {
                    updateStatus("⚠ Chưa chụp được màn hình game.")
                    return@Thread
                }
                val scan = BlitzSolver.scanScreen(beforeSnap, cfg)
                val piece = scan.pieces.maxByOrNull { it.cells.size }
                if (piece == null) {
                    updateStatus("⚠ Không thấy gạch trong hộp khay! Kiểm tra KHUNG.")
                    return@Thread
                }

                val boardNow = cfg.boardRect
                val cellH = boardNow.height() / 8f
                val sx = piece.pickX; val sy = piece.pickY

                val ax = (boardNow.centerX() - 95f).coerceIn(boardNow.left + 90f, boardNow.right - 90f)
                val ay = (boardNow.bottom + cellH * 0.40f).coerceIn(boardNow.centerY(), screenH - 130f)

                val bx = (boardNow.centerX() + 95f).coerceIn(boardNow.left + 90f, boardNow.right - 90f)
                val by = (ay - cellH * 1.95f).coerceAtLeast(boardNow.top + cellH * 1.0f)

                val retX = sx.coerceIn(24f, screenW - 24f)
                val retY = (sy + 60f).coerceAtMost(screenH - 30f)
                val refSnap = beforeSnap

                fun runOneProbe(tx: Float, ty: Float): Pair<FloatingLocateResult?, String> {
                    val locRef = AtomicReference<FloatingLocateResult?>(null)
                    val codeRef = AtomicReference("TIMEOUT")
                    val latch = CountDownLatch(1)
                    mainHandler.post {
                        val ok = acc.performSingleProbe(
                            sx, sy, tx, ty, retX, retY,
                            onHoldAtTarget = {
                                Thread {
                                    val snap = captureFreshPostStopFrame(85L)
                                    if (snap != null && !refSnap.isRecycled) {
                                        locRef.set(BlitzSolver.locateFloatingBlock(refSnap, snap, piece, boardNow))
                                    }
                                    snap?.recycle()
                                }.start()
                            },
                            onFinished = { code -> codeRef.set(code); latch.countDown() }
                        )
                        if (!ok) { codeRef.set("DISPATCH_FAIL"); latch.countDown() }
                    }
                    latch.await(2200L, TimeUnit.MILLISECONDS)
                    return Pair(locRef.get(), codeRef.get())
                }

                val (locA, codeA) = runOneProbe(ax, ay)
                Thread.sleep(320L)
                updateStatus("🧲 Đang đo điểm 2/2...")
                val (locB, codeB) = runOneProbe(bx, by)
                Thread.sleep(160L)

                if (locA != null && locB != null) {
                    val rawGx = (locB.centerX - locA.centerX) / (bx - ax)
                    val rawGy = (locB.centerY - locA.centerY) / (by - ay)
                    val gx = if (rawGx in 0.72f..1.72f) rawGx else cfg.dragGainX
                    val gy = if (rawGy in 0.72f..1.72f) rawGy else cfg.dragGainY

                    val liftA = piece.startY + gy * (ay - sy) - locA.centerY
                    val liftB = piece.startY + gy * (by - sy) - locB.centerY
                    val avgLiftCells = ((liftA + liftB) / 2f) / cellH

                    val offXA = (locA.centerX - piece.startX) - gx * (ax - sx)
                    val offXB = (locB.centerX - piece.startX) - gx * (bx - sx)
                    val avgOffX = ((offXA + offXB) / 2f).coerceIn(-60f, 60f)

                    cfg.dragGainX = gx; cfg.dragGainY = gy
                    if (avgLiftCells in 0.35f..4.80f) cfg.dragOffsetCells = avgLiftCells
                    cfg.dragOffsetX = -avgOffX
                    guidedCancelCount = 0
                    updateHeaderText()
                    updateStatus("✅ Đo chuẩn 2/2! Gx:${"%.2f".format(gx)} Gy:${"%.2f".format(gy)} Y:${"%.2f".format(cfg.dragOffsetCells)}ô")
                } else {
                    val oneLoc = locA ?: locB
                    val oneAx = if (locA != null) ax else bx
                    val oneAy = if (locA != null) ay else by
                    if (oneLoc != null) {
                        val fDx = oneAx - sx
                        if (abs(fDx) > 80f) {
                            val mGx = (oneLoc.centerX - piece.startX) / fDx
                            if (mGx in 0.75f..1.70f) cfg.dragGainX = mGx
                        }
                        val liftCells = (piece.startY + cfg.dragGainY * (oneAy - sy) - oneLoc.centerY) / cellH
                        if (liftCells in 0.35f..4.80f) cfg.dragOffsetCells = liftCells
                        updateHeaderText()
                        updateStatus("✅ Đo 1/2 ($codeA/$codeB) Gx:${"%.2f".format(cfg.dragGainX)} Y:${"%.2f".format(cfg.dragOffsetCells)}ô")
                    } else {
                        updateStatus("⚠ Đo trượt ($codeA/$codeB) — nhưng v1.1 vẫn tự học Gx/Y khi bấm 1 NƯỚC!")
                    }
                }
            } finally {
                urgentCapture = false
                try { beforeSnap?.recycle() } catch (_: Exception) {}
                mainHandler.post { barView?.visibility = View.VISIBLE }
                busyWorker = false
            }
        }.start()
    }

    private fun runQuickAutoCalibrate() {
        autoRunning = false; autoSoiRunning = false
        btnAuto?.text = "▶ AUTO"; btnAutoSoi?.text = "👁 A-SOI"
        setSettledHudSnapshot(null); updateKeepScreenOn()

        busyWorker = true
        updateStatus("🎯 Đang bắt hộp bàn 8x8 & hộp khay Block Blitz...")
        Thread {
            try {
                val snap = captureCleanSnapshot(forceHideBar = true)
                if (snap == null) {
                    updateStatus("⚠ Chưa chụp được màn hình game.")
                    return@Thread
                }
                val det = BlitzSolver.autoDetectFrames(snap, 0)
                if (det == null) {
                    snap.recycle()
                    updateStatus("⚠ Không thấy 2 hộp xanh đậm — bấm KHUNG kéo tay.")
                    return@Thread
                }

                cfg.boardRect = det.boardRect
                cfg.trayRect = det.trayRect
                BlitzSolver.calibrateEmptyColor(snap, cfg.boardRect, cfg)
                guidedCancelCount = 0
                updateHeaderText()

                val scan = BlitzSolver.scanScreen(snap, cfg)
                val moves = BlitzSolver.findBestMoves(scan, cfg.boardRect, emptySet(), cfg.comboPriority)
                snap.recycle()

                val pSummary = scan.pieces.joinToString(" ") { "#${it.slotIndex + 1}[${it.rows}x${it.cols}:${it.cells.size}ô]" }
                mainHandler.post {
                    cfg.hudEnabled = true; btnHud?.text = "HUD"
                    hudView?.updateAnalysis(cfg.boardRect, scan, moves, "TỰ CĂN")
                    hudView?.visibility = View.VISIBLE
                    updateStatus("✅ Khung chuẩn! Gạch:${scan.filledCount} | $pSummary")
                }
            } finally {
                mainHandler.post { barView?.visibility = View.VISIBLE }
                busyWorker = false
            }
        }.start()
    }

    private fun openCalibration() {
        if (calibOverlay != null) return
        hudView?.visibility = View.GONE
        hudView?.clearAnalysis()

        val container = FrameLayout(this)
        val calibView = CalibrationView(this, cfg.boardRect, cfg.trayRect)
        container.addView(calibView)

        val btnRow = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL; gravity = Gravity.CENTER; setPadding(0, 0, 0, 70)
        }

        val btnAutoSnap = Button(this).apply {
            text = "🎯 TỰ ĐO"
            setBackgroundColor(Color.rgb(215, 120, 25)); setTextColor(Color.WHITE)
            setOnClickListener {
                Thread {
                    urgentCapture = true
                    val seqBefore = frameSeq
                    val hideLatch = CountDownLatch(1)
                    mainHandler.post {
                        container.visibility = View.GONE; barView?.visibility = View.GONE; hideLatch.countDown()
                    }
                    hideLatch.await(120L, TimeUnit.MILLISECONDS)
                    var waited = 0
                    while (frameSeq == seqBefore && waited < 200) { Thread.sleep(20L); waited += 20 }
                    Thread.sleep(25L)
                    val snap = getSnapshotCopy()
                    urgentCapture = false
                    val det = if (snap != null) BlitzSolver.autoDetectFrames(snap, 0) else null
                    snap?.recycle()

                    mainHandler.post {
                        container.visibility = View.VISIBLE; barView?.visibility = View.VISIBLE
                        if (det != null) {
                            calibView.setRects(det.boardRect, det.trayRect)
                            Toast.makeText(this@OverlayService, "🎯 Đã tự đo 2 hộp! Chỉnh thêm nếu cần rồi bấm LƯU.", Toast.LENGTH_SHORT).show()
                        } else {
                            Toast.makeText(this@OverlayService, "Không tự đo được, kéo 2 chấm trắng để căn tay nhé.", Toast.LENGTH_SHORT).show()
                        }
                    }
                }.start()
            }
        }

        val btnSave = Button(this).apply {
            text = "🔒 LƯU & KHÓA KHUNG"
            setBackgroundColor(Color.rgb(24, 155, 95)); setTextColor(Color.WHITE)
            setOnClickListener {
                cfg.boardRect = calibView.boardRect
                cfg.trayRect = calibView.trayRect
                cfg.autoSyncFrame = false
                failedMoves.clear(); retryTargetKey = null; retryCorrectionDelta = null
                updateHeaderText()
                closeCalibration()
                Thread {
                    val snap = captureCleanSnapshot(forceHideBar = true)
                    if (snap != null) {
                        BlitzSolver.calibrateEmptyColor(snap, cfg.boardRect, cfg)
                        val scan = BlitzSolver.scanScreen(snap, cfg)
                        val moves = BlitzSolver.findBestMoves(scan, cfg.boardRect, emptySet(), cfg.comboPriority)
                        snap.recycle()
                        val pSummary = scan.pieces.joinToString(" ") { "#${it.slotIndex + 1}[${it.rows}x${it.cols}:${it.cells.size}ô]" }
                        mainHandler.post {
                            barView?.visibility = View.VISIBLE
                            if (cfg.hudEnabled) {
                                hudView?.updateAnalysis(cfg.boardRect, scan, moves, "🔒 KHUNG TAY")
                                hudView?.visibility = View.VISIBLE
                            }
                            updateStatus("🔒 Đã khóa khung! Gạch:${scan.filledCount} | $pSummary")
                        }
                    } else {
                        mainHandler.post { barView?.visibility = View.VISIBLE }
                        updateStatus("🔒 Đã khóa khung tay!")
                    }
                }.start()
            }
        }

        val btnCancel = Button(this).apply {
            text = "✖ HỦY"
            setBackgroundColor(Color.rgb(175, 45, 45)); setTextColor(Color.WHITE)
            setOnClickListener {
                closeCalibration()
                if (cfg.hudEnabled) hudView?.visibility = View.VISIBLE
            }
        }

        btnRow.addView(btnAutoSnap); btnRow.addView(btnSave); btnRow.addView(btnCancel)
        container.addView(btnRow, FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.WRAP_CONTENT, Gravity.BOTTOM))

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS,
            PixelFormat.TRANSLUCENT
        ).apply {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            }
        }

        calibOverlay = container
        wm.addView(container, params)
    }

    private fun closeCalibration() {
        calibOverlay?.let { try { wm.removeView(it) } catch (_: Exception) {}; calibOverlay = null }
    }

    private fun analyzeAndDrawHud(banner: String) {
        busyWorker = true
        Thread {
            try {
                val hideBar = barOverlapsGame()
                val snap = captureCleanSnapshot(forceHideBar = hideBar)
                if (snap == null) {
                    updateStatus("⚠ Chưa có khung hình game, chạm nhẹ vào màn hình.")
                    return@Thread
                }
                syncBoardLayoutIfNeeded(snap, hideBar)
                val scan = BlitzSolver.scanScreen(snap, cfg)
                val moves = BlitzSolver.findBestMoves(scan, cfg.boardRect, emptySet(), cfg.comboPriority)
                snap.recycle()

                val best = moves.firstOrNull()
                val cols = arrayOf("A", "B", "C", "D", "E", "F", "G", "H")
                val pSum = scan.pieces.joinToString(" ") { "#${it.slotIndex + 1}[${it.rows}x${it.cols}:${it.cells.size}ô]" }
                val mDesc = if (best != null) "Đặt #${best.piece.slotIndex + 1}→${cols[best.col]}${best.row + 1}" else "Chưa có nước"

                mainHandler.post {
                    barView?.visibility = View.VISIBLE
                    cfg.hudEnabled = true; btnHud?.text = "HUD"
                    hudView?.updateAnalysis(cfg.boardRect, scan, moves, banner)
                    hudView?.visibility = View.VISIBLE
                    updateStatus("$mDesc | $pSum")
                }
            } finally {
                busyWorker = false
            }
        }.start()
    }

    private fun startAutoSoiWatcher() {
        Thread {
            performAutoSoiCleanRefresh()
            while (autoSoiRunning && !autoRunning) {
                Thread.sleep(170L)
                if (!autoSoiRunning || autoRunning) break
                if (busyWorker) continue

                val live = getSnapshotCopy() ?: continue
                var changed = 0
                synchronized(settledLock) {
                    val ref = settledHudBitmap
                    changed = if (ref == null || ref.isRecycled) 999
                    else BlitzSolver.countChangedSamples(ref, live, cfg.boardRect, cfg.trayRect)
                }
                if (changed < 4) { live.recycle(); continue }

                var prev = live; var stableTicks = 0; var guard = 0
                while (autoSoiRunning && !autoRunning && stableTicks < 2 && guard < 12) {
                    Thread.sleep(130L); guard++
                    val cur = getSnapshotCopy() ?: break
                    val d = BlitzSolver.countChangedSamples(prev, cur, cfg.boardRect, cfg.trayRect)
                    prev.recycle(); prev = cur
                    if (d <= 2) stableTicks++ else stableTicks = 0
                }
                prev.recycle()
                if (autoSoiRunning && !autoRunning) performAutoSoiCleanRefresh()
            }
        }.start()
    }

    private fun performAutoSoiCleanRefresh() {
        if (!autoSoiRunning || autoRunning) return
        busyWorker = true
        try {
            val hideBar = barOverlapsGame()
            val snap = captureCleanSnapshot(forceHideBar = hideBar)
            if (snap != null) {
                syncBoardLayoutIfNeeded(snap, hideBar)
                if (!BlitzSolver.isLikelyGameBoard(snap, cfg.boardRect)) {
                    snap.recycle()
                    mainHandler.post { barView?.visibility = View.VISIBLE; hudView?.clearAnalysis() }
                    updateStatus("👁 Chờ quay lại màn hình bàn cờ...")
                    Thread.sleep(120L); setSettledHudSnapshot(getSnapshotCopy())
                    return
                }

                val scan = BlitzSolver.scanScreen(snap, cfg)
                val moves = BlitzSolver.findBestMoves(scan, cfg.boardRect, emptySet(), cfg.comboPriority)
                snap.recycle()

                val best = moves.firstOrNull()
                val cols = arrayOf("A", "B", "C", "D", "E", "F", "G", "H")
                val msg = if (best != null) {
                    val fire = if (best.clearsLine > 0) " 🔥ĂN ${best.clearsLine}" else ""
                    "👁 #${best.piece.slotIndex + 1}[${best.piece.rows}x${best.piece.cols}:${best.piece.cells.size}ô] → ${cols[best.col]}${best.row + 1}$fire"
                } else if (scan.pieces.isEmpty()) "👁 Đợi ra gạch mới..."
                else "👁 Hết nước (Gạch:${scan.filledCount})"

                val drawLatch = CountDownLatch(1)
                mainHandler.post {
                    barView?.visibility = View.VISIBLE
                    if (autoSoiRunning && cfg.hudEnabled) {
                        hudView?.updateAnalysis(cfg.boardRect, scan, moves, "AUTO SOI")
                        hudView?.visibility = View.VISIBLE
                    }
                    updateStatus(msg)
                    drawLatch.countDown()
                }
                drawLatch.await(120L, TimeUnit.MILLISECONDS)
                Thread.sleep(90L)
                setSettledHudSnapshot(getSnapshotCopy())
            }
        } finally {
            mainHandler.post { barView?.visibility = View.VISIBLE }
            busyWorker = false
        }
    }

    private fun runAutoLoop() {
        if (!autoRunning) return
        if (!busyWorker) executeSingleMove(isAuto = true)
    }

    private fun boardsEqual(a: Array<IntArray>, b: Array<IntArray>): Boolean {
        for (r in 0 until 8) for (c in 0 until 8) if (a[r][c] != b[r][c]) return false
        return true
    }

    // Tự học Gx & LiftY từ vị trí thực tế viên gạch đang lơ lửng (chạy cho CẢ bám đích 4 nhịp lẫn kéo 2 nhịp!)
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
    }

    private fun executeSingleMove(isAuto: Boolean) {
        val acc = BlitzAutoService.instance
        if (acc == null) {
            updateStatus("⚠ Chưa bật Dịch vụ Hỗ trợ (BlitzAuto v1.1)!")
            autoRunning = false
            mainHandler.post { btnAuto?.text = "▶ AUTO" }
            updateKeepScreenOn()
            return
        }

        busyWorker = true
        Thread {
            var nextDelay = cfg.moveDelayMs
            var beforeSnap: Bitmap? = null
            try {
                val hideBar = barOverlapsGame()
                beforeSnap = if (isAuto) captureStableCleanSnapshot() else captureCleanSnapshot(forceHideBar = hideBar)
                if (beforeSnap == null) {
                    updateStatus("⏳ Đang chờ khung hình game...")
                    nextDelay = 450L
                    return@Thread
                }

                syncBoardLayoutIfNeeded(beforeSnap, hideBar)
                if (!BlitzSolver.isLikelyGameBoard(beforeSnap, cfg.boardRect)) {
                    noBoardTicks++
                    if (isAuto && cfg.autoNextLevel && noBoardTicks >= 3) {
                        val btnPos = BlitzSolver.findCenteredActionButton(beforeSnap)
                        if (btnPos != null) {
                            noBoardTicks = 0
                            updateStatus("⏭ Bấm nút Qua màn / Journey...")
                            val tapLatch = CountDownLatch(1)
                            mainHandler.post {
                                if (!acc.performTap(btnPos.first, btnPos.second) { tapLatch.countDown() }) {
                                    tapLatch.countDown()
                                }
                            }
                            tapLatch.await(800L, TimeUnit.MILLISECONDS)
                            nextDelay = 2400L
                            return@Thread
                        }
                    }
                    updateStatus("⏸ Không thấy bàn cờ (qua màn / popup)...")
                    nextDelay = 1200L
                    return@Thread
                }
                noBoardTicks = 0

                val scan = BlitzSolver.scanScreen(beforeSnap, cfg)
                if (isAuto && scan.filledCount >= 58) {
                    updateStatus("⏸ Màn hình bị che/popup — tạm chờ...")
                    nextDelay = 1400L
                    return@Thread
                }

                if (scan.pieces.isEmpty()) {
                    failedMoves.clear(); retryTargetKey = null; retryCorrectionDelta = null
                    mainHandler.post {
                        if (cfg.hudEnabled) {
                            hudView?.updateAnalysis(cfg.boardRect, scan, emptyList(), if (isAuto) "AUTO" else "")
                            hudView?.visibility = View.VISIBLE
                        }
                    }
                    updateStatus("⏳ Đợi ra gạch mới...")
                    nextDelay = 480L
                    return@Thread
                }

                var moves = BlitzSolver.findBestMoves(scan, cfg.boardRect, failedMoves, cfg.comboPriority)
                if (moves.isEmpty() && failedMoves.isNotEmpty()) {
                    failedMoves.clear(); retryTargetKey = null; retryCorrectionDelta = null
                    moves = BlitzSolver.findBestMoves(scan, cfg.boardRect, emptySet(), cfg.comboPriority)
                }

                val mv = moves.firstOrNull()
                if (mv == null) {
                    mainHandler.post {
                        if (cfg.hudEnabled) {
                            hudView?.updateAnalysis(cfg.boardRect, scan, emptyList(), "HẾT NƯỚC")
                            hudView?.visibility = View.VISIBLE
                        }
                    }
                    updateStatus("❌ Hết nước đặt (Gạch:${scan.filledCount}/64)!")
                    nextDelay = 1400L
                    return@Thread
                }

                val cols = arrayOf("A", "B", "C", "D", "E", "F", "G", "H")
                val moveKey = Triple(mv.piece.slotIndex, mv.row, mv.col)
                val fireTag = if (mv.clearsLine > 0) " 🔥" else ""
                val moveLabel = "#${mv.piece.slotIndex + 1}[${mv.piece.rows}x${mv.piece.cols}:${mv.piece.cells.size}ô]→${cols[mv.col]}${mv.row + 1}$fireTag"

                if (cfg.hudEnabled) {
                    mainHandler.post {
                        hudView?.updateAnalysis(cfg.boardRect, scan, moves, if (isAuto) "AUTO" else "1 NƯỚC")
                        hudView?.visibility = View.VISIBLE
                    }
                    Thread.sleep(if (isAuto) 95L else 180L)
                    mainHandler.post { hudView?.visibility = View.GONE }
                    Thread.sleep(45L)
                }

                val boardNow = cfg.boardRect
                val cellH = boardNow.height() / 8f
                val gx = cfg.dragGainX.coerceIn(0.70f, 1.75f)
                val gy = cfg.dragGainY.coerceIn(0.70f, 1.75f)
                val liftPx = cfg.dragOffsetCells * cellH

                val startTouchX = mv.piece.pickX
                val startTouchY = mv.piece.pickY

                var estEndX = startTouchX + ((mv.targetCenterX + cfg.dragOffsetX) - mv.piece.startX) / gx
                var estEndY = startTouchY + (mv.targetCenterY - mv.piece.startY + liftPx) / gy

                val isRetry = isAuto && retryTargetKey == moveKey
                if (isRetry) {
                    val savedCorr = retryCorrectionDelta
                    if (savedCorr != null) {
                        estEndX += savedCorr.first
                        estEndY += savedCorr.second
                    } else {
                        val toCenterX = boardNow.centerX() - mv.targetCenterX
                        val toCenterY = boardNow.centerY() - mv.targetCenterY
                        if (abs(toCenterX) > 20f) estEndX += if (toCenterX > 0) 14f else -14f
                        if (abs(toCenterY) > 20f) estEndY += if (toCenterY > 0) 14f else -14f
                    }
                }

                estEndX = estEndX.coerceIn(18f, screenW - 18f)
                estEndY = estEndY.coerceIn(50f, screenH - 28f)

                val useGuided = cfg.closedLoopAim && guidedCancelCount < 2
                val gestureLatch = CountDownLatch(1)
                val measuredCorrRef = AtomicReference<Pair<Float, Float>?>(null)
                val errTagRef = AtomicReference("")
                val refBefore = beforeSnap

                if (useGuided) {
                    val correctedPoint = AtomicReference<Pair<Float, Float>?>(null)

                    mainHandler.post {
                        val ok = acc.performGuidedDrag(
                            startX = startTouchX,
                            startY = startTouchY,
                            estEndX = estEndX,
                            estEndY = estEndY,
                            dragMs = if (isRetry) 390L else 330L,
                            settleMs = 260L,
                            onSettleStarted = {
                                Thread {
                                    val hoverSnap = captureFreshPostStopFrame(75L)
                                    if (hoverSnap != null && !refBefore.isRecycled) {
                                        val loc = BlitzSolver.locateFloatingBlock(refBefore, hoverSnap, mv.piece, boardNow)
                                        hoverSnap.recycle()
                                        if (loc != null) {
                                            val delta = learnPhysicsFromHover(mv, loc, startTouchX, startTouchY, estEndX, estEndY, boardNow)
                                            measuredCorrRef.set(delta)
                                            errTagRef.set(" Δ(${(mv.targetCenterX - loc.centerX).toInt()},${(mv.targetCenterY - loc.centerY).toInt()})")
                                            val corrX = (estEndX + delta.first).coerceIn(16f, screenW - 16f)
                                            val corrY = (estEndY + delta.second).coerceIn(46f, screenH - 24f)
                                            correctedPoint.set(Pair(corrX, corrY))
                                        }
                                    } else {
                                        hoverSnap?.recycle()
                                    }
                                }.start()
                            },
                            // Đọc tức thì KHÔNG await() trên Main Thread -> hết lỗi Samsung hủy continueStroke!
                            getCorrection = { correctedPoint.get() }
                        ) {
                            gestureLatch.countDown()
                        }
                        if (!ok) gestureLatch.countDown()
                    }

                    gestureLatch.await(3600L, TimeUnit.MILLISECONDS)

                    if (BlitzAutoService.lastResult.startsWith("CANCEL")) {
                        guidedCancelCount++; updateHeaderText()
                    } else if (BlitzAutoService.lastResult.startsWith("OK")) {
                        guidedCancelCount = 0
                    }
                } else {
                    // Ngay cả kéo 2 nhịp [OK] vẫn chụp đo giữa nhịp giữ để TỰ HỌC Gx/Y & lưu sai số cho cú bù!
                    val learnLatch = CountDownLatch(1)
                    mainHandler.post {
                        val ok = acc.performDrag(
                            startX = startTouchX, startY = startTouchY,
                            endX = estEndX, endY = estEndY,
                            durationMs = if (isRetry) 480L else 410L,
                            holdMs = 230L,
                            onHoldStarted = {
                                Thread {
                                    try {
                                        val hoverSnap = captureFreshPostStopFrame(65L)
                                        if (hoverSnap != null && !refBefore.isRecycled) {
                                            val loc = BlitzSolver.locateFloatingBlock(refBefore, hoverSnap, mv.piece, boardNow)
                                            hoverSnap.recycle()
                                            if (loc != null) {
                                                val delta = learnPhysicsFromHover(mv, loc, startTouchX, startTouchY, estEndX, estEndY, boardNow)
                                                measuredCorrRef.set(delta)
                                                errTagRef.set(" Δ(${(mv.targetCenterX - loc.centerX).toInt()},${(mv.targetCenterY - loc.centerY).toInt()})")
                                            }
                                        } else {
                                            hoverSnap?.recycle()
                                        }
                                    } finally {
                                        learnLatch.countDown()
                                    }
                                }.start()
                            }
                        ) { gestureLatch.countDown() }
                        if (!ok) { learnLatch.countDown(); gestureLatch.countDown() }
                    }
                    gestureLatch.await(2800L, TimeUnit.MILLISECONDS)
                    learnLatch.await(220L, TimeUnit.MILLISECONDS)
                }

                val postDropWait = if (mv.clearsLine > 0) (cfg.moveDelayMs + 280L) else cfg.moveDelayMs
                Thread.sleep(postDropWait.coerceAtLeast(300L))

                val afterSnap = captureCleanSnapshot(forceHideBar = false)
                if (afterSnap != null) {
                    val afterScan = BlitzSolver.scanScreen(afterSnap, cfg)
                    val nextMoves = BlitzSolver.findBestMoves(afterScan, cfg.boardRect, emptySet(), cfg.comboPriority)
                    afterSnap.recycle()

                    val boardChanged = !boardsEqual(scan.board, afterScan.board)
                    val countChanged = afterScan.pieces.size != scan.pieces.size

                    if (boardChanged || countChanged) {
                        failedMoves.clear(); retryTargetKey = null; retryCorrectionDelta = null; consecutiveFails = 0
                        updateStatus("✅ [${BlitzAutoService.lastResult}]${errTagRef.get()} $moveLabel | Gạch:${afterScan.filledCount}")
                        if (!isAuto && cfg.hudEnabled) {
                            mainHandler.post {
                                hudView?.updateAnalysis(cfg.boardRect, afterScan, nextMoves, "TIẾP")
                                hudView?.visibility = View.VISIBLE
                            }
                        }
                        nextDelay = 120L
                    } else {
                        consecutiveFails++
                        if (isAuto) {
                            if (retryTargetKey != moveKey) {
                                retryTargetKey = moveKey
                                retryCorrectionDelta = measuredCorrRef.get()
                                updateStatus("↺ Bật khay${errTagRef.get()} $moveLabel -> kéo bù chuẩn...")
                                nextDelay = 170L
                            } else {
                                failedMoves.add(moveKey); retryTargetKey = null; retryCorrectionDelta = null
                                updateStatus("↪ Bỏ $moveLabel -> chọn ô khác...")
                                nextDelay = 170L
                            }
                            if (consecutiveFails >= 5) {
                                failedMoves.clear(); retryTargetKey = null; retryCorrectionDelta = null; consecutiveFails = 0
                                updateStatus("⚠ Bật nhiều — bấm DỪNG rồi bấm 🧲 ĐO KÉO!")
                                nextDelay = 1800L
                            }
                        } else {
                            updateStatus("⚠ Bật khay [${BlitzAutoService.lastResult}]${errTagRef.get()} (đã tự học Gx/Y, bấm 1 NƯỚC lại!)")
                            if (cfg.hudEnabled) {
                                mainHandler.post {
                                    hudView?.updateAnalysis(cfg.boardRect, afterScan, nextMoves, "BẬT KHAY")
                                    hudView?.visibility = View.VISIBLE
                                }
                            }
                        }
                    }
                } else {
                    updateStatus("Blitz [${BlitzAutoService.lastResult}] $moveLabel")
                }
            } finally {
                urgentCapture = false
                try { beforeSnap?.recycle() } catch (_: Exception) {}
                mainHandler.post { barView?.visibility = View.VISIBLE }
                busyWorker = false
            }

            if (isAuto && autoRunning) {
                mainHandler.postDelayed({ runAutoLoop() }, nextDelay)
            }
        }.start()
    }

    override fun onDestroy() {
        super.onDestroy()
        autoRunning = false; autoSoiRunning = false
        setSettledHudSnapshot(null)
        closeCalibration()
        hudView?.let { try { wm.removeView(it) } catch (_: Exception) {} }
        barView?.let { try { wm.removeView(it) } catch (_: Exception) {} }
        releaseMediaProjection()
    }
}
EOF

# 5. MainActivity.kt — Cập nhật nhãn phiên bản v1.1 & dải chỉnh Gx/Gy
sed -i 's/v1\.0/v1.1/g; s/0\.65f/0.70f/g; s/max = 100/max = 105/g; s/Y=1\.85ô, Gx=1\.00, Gy=1\.00/Y=1.75ô, Gx=1.30, Gy=1.25/g' app/src/main/java/com/thp/blitzauto/MainActivity.kt

git add .
git commit -m "Release BlitzAuto v1.1: fix 1.3x Block Blitz drag gain, non-blocking guided drag, 2-step split probe & self-learning"
git push origin main
echo "✅ Đã đẩy BlitzAuto v1.1 lên GitHub!"

