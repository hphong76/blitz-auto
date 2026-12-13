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
            NotificationChannel(chId, "BlitzAuto v1.0 Service", NotificationManager.IMPORTANCE_LOW)
        )
        val notif = Notification.Builder(this, chId)
            .setContentTitle("BlitzAuto v1.0 • Block Blitz Pro")
            .setContentText("Nhận khối chuẩn + Đo lực kéo 2 điểm + Bám đích trực tiếp")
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

    // Đợi đúng 1 khung hình MỚI sau thời điểm gọi (chống chụp ảnh cũ lúc viên gạch đang bay)
    private fun captureFreshPostStopFrame(initialWaitMs: Long = 75L): Bitmap? {
        urgentCapture = true
        try {
            Thread.sleep(initialWaitMs)
            val seq0 = frameSeq
            var waited = 0
            while (frameSeq == seq0 && waited < 110) {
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
            headerText?.text = "⚡ BLITZ v1.0 $lockIcon Y:${yStr}ô Gx:$gxStr Gy:$gyStr"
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
                setStroke(3, Color.rgb(90, 225, 255))
            }
        }

        val header = TextView(this).apply {
            text = "⚡ BLITZ v1.0 🔒 Y:${"%.2f".format(cfg.dragOffsetCells)}ô Gx:${"%.2f".format(cfg.dragGainX)} Gy:${"%.2f".format(cfg.dragGainY)}"
            setTextColor(Color.rgb(100, 235, 255))
            textSize = 10.5f
        }
        headerText = header

        statusText = TextView(this).apply {
            text = "1) Bấm 🎯 TỰ CĂN (hoặc KHUNG)  2) 🧲 ĐO KÉO  3) AUTO"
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
                failedMoves.clear(); retryTargetKey = null; consecutiveFails = 0; noBoardTicks = 0
                updateKeepScreenOn()
                updateStatus("⚡ BlitzAuto đang chạy theo màn...")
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

    private fun runPhysicsCalibrationProbe() {
        val acc = BlitzAutoService.instance
        if (acc == null) {
            updateStatus("⚠ Chưa bật Dịch vụ Hỗ trợ (BlitzAuto v1.0)!")
            return
        }
        autoRunning = false; autoSoiRunning = false
        btnAuto?.text = "▶ AUTO"; btnAutoSoi?.text = "👁 A-SOI"
        setSettledHudSnapshot(null); updateKeepScreenOn()

        busyWorker = true
        updateStatus("🧲 Đang đo lực kéo Gx, Gy, LiftY (đừng chạm màn hình)...")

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
                    updateStatus("⚠ Không thấy gạch trong hộp khay! Bấm 🎯 TỰ CĂN trước.")
                    return@Thread
                }

                val boardNow = cfg.boardRect
                val cellH = boardNow.height() / 8f
                val sx = piece.pickX; val sy = piece.pickY

                val ax = (boardNow.centerX() + if (sx < boardNow.centerX()) -75f else 75f)
                    .coerceIn(boardNow.left + 85f, boardNow.right - 85f)
                val ay = (boardNow.bottom + cellH * 0.55f).coerceIn(boardNow.centerY(), screenH - 120f)

                val bx = (ax + if (ax > boardNow.centerX()) -165f else 165f)
                    .coerceIn(boardNow.left + 65f, boardNow.right - 65f)
                val by = (ay - cellH * 2.15f).coerceAtLeast(boardNow.top + cellH * 0.85f)

                val cx = sx.coerceIn(20f, screenW - 20f)
                val cy = (sy + 65f).coerceAtMost(screenH - 30f)

                val locARef = AtomicReference<FloatingLocateResult?>(null)
                val locBRef = AtomicReference<FloatingLocateResult?>(null)
                val probeRes = AtomicReference("TIMEOUT")
                val doneLatch = CountDownLatch(1)
                val refSnap = beforeSnap

                mainHandler.post {
                    val ok = acc.performPhysicsProbe(
                        sx, sy, ax, ay, bx, by, cx, cy,
                        onHoldA = {
                            Thread {
                                val snapA = captureFreshPostStopFrame(80L)
                                if (snapA != null && !refSnap.isRecycled) {
                                    locARef.set(BlitzSolver.locateFloatingBlock(refSnap, snapA, piece, boardNow))
                                }
                                snapA?.recycle()
                            }.start()
                        },
                        onHoldB = {
                            Thread {
                                val snapB = captureFreshPostStopFrame(80L)
                                if (snapB != null && !refSnap.isRecycled) {
                                    locBRef.set(BlitzSolver.locateFloatingBlock(refSnap, snapB, piece, boardNow))
                                }
                                snapB?.recycle()
                            }.start()
                        },
                        onFinished = { code -> probeRes.set(code); doneLatch.countDown() }
                    )
                    if (!ok) { probeRes.set("DISPATCH_FAIL"); doneLatch.countDown() }
                }

                doneLatch.await(3800L, TimeUnit.MILLISECONDS)
                Thread.sleep(130L)

                val locA = locARef.get()
                val locB = locBRef.get()
                if (locA != null && locB != null) {
                    val rawGx = (locB.centerX - locA.centerX) / (bx - ax)
                    val rawGy = (locB.centerY - locA.centerY) / (by - ay)
                    val gx = if (rawGx in 0.70f..1.65f) rawGx else 1.00f
                    val gy = if (rawGy in 0.70f..1.65f) rawGy else 1.00f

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
                    updateStatus("✅ Đo chuẩn! Gx:${"%.2f".format(gx)} Gy:${"%.2f".format(gy)} Y:${"%.2f".format(cfg.dragOffsetCells)}ô")
                } else if (locA != null) {
                    val liftCells = (piece.startY + cfg.dragGainY * (ay - sy) - locA.centerY) / cellH
                    if (liftCells in 0.35f..4.80f) cfg.dragOffsetCells = liftCells
                    updateHeaderText()
                    updateStatus("✅ Đo 1 điểm: Y:${"%.2f".format(cfg.dragOffsetCells)}ô (${probeRes.get()})")
                } else {
                    updateStatus("⚠ Chưa bắt được gạch bay (${probeRes.get()}) — kiểm tra lại KHUNG!")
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
                failedMoves.clear(); retryTargetKey = null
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

    private fun executeSingleMove(isAuto: Boolean) {
        val acc = BlitzAutoService.instance
        if (acc == null) {
            updateStatus("⚠ Chưa bật Dịch vụ Hỗ trợ (BlitzAuto v1.0)!")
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
                    failedMoves.clear(); retryTargetKey = null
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
                    failedMoves.clear(); retryTargetKey = null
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
                val gx = cfg.dragGainX.coerceIn(0.65f, 1.65f)
                val gy = cfg.dragGainY.coerceIn(0.65f, 1.65f)
                val liftPx = cfg.dragOffsetCells * cellH

                val startTouchX = mv.piece.pickX
                val startTouchY = mv.piece.pickY

                var estEndX = startTouchX + ((mv.targetCenterX + cfg.dragOffsetX) - mv.piece.startX) / gx
                var estEndY = startTouchY + (mv.targetCenterY - mv.piece.startY + liftPx) / gy

                val isRetryNudge = isAuto && retryTargetKey == moveKey
                if (isRetryNudge) {
                    val toCenterX = boardNow.centerX() - mv.targetCenterX
                    val toCenterY = boardNow.centerY() - mv.targetCenterY
                    if (abs(toCenterX) > 20f) estEndX += if (toCenterX > 0) 14f else -14f
                    if (abs(toCenterY) > 20f) estEndY += if (toCenterY > 0) 14f else -14f
                }

                estEndX = estEndX.coerceIn(18f, screenW - 18f)
                estEndY = estEndY.coerceIn(50f, screenH - 28f)

                val useGuided = cfg.closedLoopAim && guidedCancelCount < 2
                val gestureLatch = CountDownLatch(1)

                if (useGuided) {
                    val refBefore = beforeSnap
                    val correctedPoint = AtomicReference<Pair<Float, Float>?>(null)
                    val aimDoneLatch = CountDownLatch(1)

                    mainHandler.post {
                        val ok = acc.performGuidedDrag(
                            startX = startTouchX,
                            startY = startTouchY,
                            estEndX = estEndX,
                            estEndY = estEndY,
                            dragMs = if (isRetryNudge) 410L else 340L,
                            settleMs = 240L,
                            onSettleStarted = {
                                Thread {
                                    try {
                                        val hoverSnap = captureFreshPostStopFrame(75L)
                                        if (hoverSnap != null && !refBefore.isRecycled) {
                                            val loc = BlitzSolver.locateFloatingBlock(refBefore, hoverSnap, mv.piece, boardNow)
                                            hoverSnap.recycle()
                                            if (loc != null) {
                                                val errX = mv.targetCenterX - loc.centerX
                                                val errY = mv.targetCenterY - loc.centerY

                                                val measuredLiftCells = (mv.piece.startY + gy * (estEndY - startTouchY) - loc.centerY) / cellH
                                                if (measuredLiftCells in 0.35f..4.80f && abs(errY) > 14f) {
                                                    cfg.dragOffsetCells = cfg.dragOffsetCells * 0.55f + measuredLiftCells * 0.45f
                                                    updateHeaderText()
                                                }

                                                val corrX = (estEndX + errX / gx).coerceIn(16f, screenW - 16f)
                                                val corrY = (estEndY + errY / gy).coerceIn(46f, screenH - 24f)
                                                correctedPoint.set(Pair(corrX, corrY))
                                            }
                                        } else {
                                            hoverSnap?.recycle()
                                        }
                                    } finally {
                                        aimDoneLatch.countDown()
                                    }
                                }.start()
                            },
                            getCorrection = {
                                aimDoneLatch.await(45L, TimeUnit.MILLISECONDS)
                                correctedPoint.get()
                            }
                        ) {
                            gestureLatch.countDown()
                        }
                        if (!ok) gestureLatch.countDown()
                    }

                    gestureLatch.await(3600L, TimeUnit.MILLISECONDS)
                    aimDoneLatch.await(200L, TimeUnit.MILLISECONDS)

                    if (BlitzAutoService.lastResult.startsWith("CANCEL")) {
                        guidedCancelCount++; updateHeaderText()
                    } else if (BlitzAutoService.lastResult.startsWith("OK")) {
                        guidedCancelCount = 0
                    }
                } else {
                    mainHandler.post {
                        val ok = acc.performDrag(
                            startX = startTouchX, startY = startTouchY,
                            endX = estEndX, endY = estEndY,
                            durationMs = if (isRetryNudge) 530L else 430L,
                            holdMs = if (isRetryNudge) 250L else 210L
                        ) { gestureLatch.countDown() }
                        if (!ok) gestureLatch.countDown()
                    }
                    gestureLatch.await(2800L, TimeUnit.MILLISECONDS)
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
                        failedMoves.clear(); retryTargetKey = null; consecutiveFails = 0
                        updateStatus("✅ [${BlitzAutoService.lastResult}] $moveLabel | Gạch:${afterScan.filledCount}")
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
                                updateStatus("↺ Bật khay $moveLabel -> kéo bù...")
                                nextDelay = 170L
                            } else {
                                failedMoves.add(moveKey); retryTargetKey = null
                                updateStatus("↪ Bỏ $moveLabel -> chọn ô khác...")
                                nextDelay = 170L
                            }
                            if (consecutiveFails >= 5) {
                                failedMoves.clear(); retryTargetKey = null; consecutiveFails = 0
                                updateStatus("⚠ Bật nhiều — bấm DỪNG rồi bấm 🧲 ĐO KÉO!")
                                nextDelay = 1800L
                            }
                        } else {
                            updateStatus("⚠ Bật khay [${BlitzAutoService.lastResult}] — bấm 🧲 ĐO KÉO!")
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
