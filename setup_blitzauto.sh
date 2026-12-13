#!/data/data/com.termux/files/usr/bin/bash
set -e
cd ~/blitzauto

mkdir -p .github/workflows
mkdir -p app/src/main/java/com/thp/blitzauto
mkdir -p app/src/main/res/values
mkdir -p app/src/main/res/xml

# 1. GitHub Actions workflow xuất file BlitzAuto-v1.0.apk
cat << 'EOF' > .github/workflows/build.yml
name: Build BlitzAuto v1.0 APK

on:
  push:
    branches: [ "main", "master" ]
  workflow_dispatch:

jobs:
  build:
    runs-on: ubuntu-latest
    steps:
      - name: Checkout code
        uses: actions/checkout@v4

      - name: Set up JDK 17
        uses: actions/setup-java@v5
        with:
          java-version: '17'
          distribution: 'temurin'

      - name: Setup Gradle
        uses: gradle/actions/setup-gradle@v4
        with:
          gradle-version: '8.7'

      - name: Build Debug APK
        run: gradle assembleDebug --no-daemon

      - name: Rename APK with version
        run: cp app/build/outputs/apk/debug/app-debug.apk app/build/outputs/apk/debug/BlitzAuto-v1.0.apk

      - name: Upload APK
        uses: actions/upload-artifact@v4
        with:
          name: BlitzAuto-v1.0-APK
          path: app/build/outputs/apk/debug/BlitzAuto-v1.0.apk
EOF

# 2. Cấu hình Gradle
cat << 'EOF' > gradle.properties
org.gradle.jvmargs=-Xmx2048m -Dfile.encoding=UTF-8
android.useAndroidX=true
EOF

cat << 'EOF' > settings.gradle.kts
pluginManagement {
    repositories {
        google()
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        mavenCentral()
    }
}
rootProject.name = "BlitzAuto"
include(":app")
EOF

cat << 'EOF' > build.gradle.kts
plugins {
    id("com.android.application") version "8.5.2" apply false
    id("org.jetbrains.kotlin.android") version "1.9.24" apply false
}
EOF

cat << 'EOF' > app/build.gradle.kts
plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.thp.blitzauto"
    compileSdk = 34

    defaultConfig {
        applicationId = "com.thp.blitzauto"
        minSdk = 26
        targetSdk = 34
        versionCode = 1
        versionName = "1.0"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
}

dependencies {
}
EOF

# 3. Manifest, Strings & Accessibility Config
cat << 'EOF' > app/src/main/AndroidManifest.xml
<?xml version="1.0" encoding="utf-8"?>
<manifest xmlns:android="http://schemas.android.com/apk/res/android">

    <uses-permission android:name="android.permission.SYSTEM_ALERT_WINDOW" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE" />
    <uses-permission android:name="android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION" />
    <uses-permission android:name="android.permission.POST_NOTIFICATIONS" />

    <application
        android:allowBackup="true"
        android:label="@string/app_name"
        android:theme="@android:style/Theme.DeviceDefault.NoActionBar">

        <activity
            android:name=".MainActivity"
            android:exported="true">
            <intent-filter>
                <action android:name="android.intent.action.MAIN" />
                <category android:name="android.intent.category.LAUNCHER" />
            </intent-filter>
        </activity>

        <service
            android:name=".OverlayService"
            android:exported="false"
            android:foregroundServiceType="mediaProjection" />

        <service
            android:name=".BlitzAutoService"
            android:exported="true"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/accessibility_service_config" />
        </service>
    </application>
</manifest>
EOF

cat << 'EOF' > app/src/main/res/values/strings.xml
<?xml version="1.0" encoding="utf-8"?>
<resources>
    <string name="app_name">BlitzAuto v1.0</string>
    <string name="acc_desc">Dịch vụ tự động kéo thả bám đích cho Block Blitz (BlitzAuto v1.0).</string>
</resources>
EOF

cat << 'EOF' > app/src/main/res/xml/accessibility_service_config.xml
<?xml version="1.0" encoding="utf-8"?>
<accessibility-service xmlns:android="http://schemas.android.com/apk/res/android"
    android:accessibilityFeedbackType="feedbackGeneric"
    android:accessibilityFlags="flagDefault"
    android:canPerformGestures="true"
    android:description="@string/acc_desc"
    android:notificationTimeout="100" />
EOF

# 4. ConfigStore.kt — Thông số chuẩn riêng cho Block Blitz (trayScale=0.39, khóa khung tay mặc định)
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
        get() = prefs.getFloat("drag_offset_cells", 1.85f).coerceIn(0.30f, 5.20f)
        set(v) { prefs.edit().putFloat("drag_offset_cells", v.coerceIn(0.30f, 5.20f)).apply() }

    fun getOffsetYPx(rect: RectF = boardRect): Float {
        val cellH = (rect.height() / 8f).coerceAtLeast(50f)
        return dragOffsetCells * cellH
    }

    var dragOffsetX: Float
        get() = prefs.getFloat("drag_offset_x", 0f)
        set(v) { prefs.edit().putFloat("drag_offset_x", v.coerceIn(-120f, 120f)).apply() }

    var dragGainX: Float
        get() = prefs.getFloat("drag_gain_x", 1.00f).coerceIn(0.65f, 1.65f)
        set(v) { prefs.edit().putFloat("drag_gain_x", v.coerceIn(0.65f, 1.65f)).apply() }

    var dragGainY: Float
        get() = prefs.getFloat("drag_gain_y", 1.00f).coerceIn(0.65f, 1.65f)
        set(v) { prefs.edit().putFloat("drag_gain_y", v.coerceIn(0.65f, 1.65f)).apply() }

    // Block Blitz có gạch khay nhỏ hơn (~0.39 ô bàn cờ) để chứa vừa khối dị 3x4 / 1x5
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
        dragOffsetCells = 1.85f
        dragOffsetX = 0f
        dragGainX = 1.00f
        dragGainY = 1.00f
    }
}
EOF

# 5. BlitzAutoService.kt — Kéo bám đích vòng kín + đo lực kéo 2 điểm + chạm nút qua màn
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
        durationMs: Long = 430L,
        holdMs: Long = 210L,
        onFinished: (() -> Unit)? = null
    ): Boolean {
        val sx = startX.coerceAtLeast(4f)
        val sy = startY.coerceAtLeast(4f)
        val ex = endX.coerceAtLeast(4f)
        val ey = endY.coerceAtLeast(4f)

        val movePath = Path().apply { moveTo(sx, sy); lineTo(ex, ey) }
        val dragStroke = GestureDescription.StrokeDescription(movePath, 0L, durationMs.coerceAtLeast(300L), true)
        return dispatchGesture(
            GestureDescription.Builder().addStroke(dragStroke).build(),
            object : GestureResultCallback() {
                override fun onCompleted(g: GestureDescription?) {
                    val holdPath = Path().apply { moveTo(ex, ey) }
                    val holdStroke = dragStroke.continueStroke(holdPath, 0L, holdMs.coerceAtLeast(140L), false)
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
        dragMs: Long = 340L,
        settleMs: Long = 240L,
        onSettleStarted: () -> Unit,
        getCorrection: () -> Pair<Float, Float>?,
        onFinished: (() -> Unit)? = null
    ): Boolean {
        val sx = startX.coerceAtLeast(4f)
        val sy = startY.coerceAtLeast(4f)
        val ex1 = estEndX.coerceAtLeast(4f)
        val ey1 = estEndY.coerceAtLeast(4f)

        val p1 = Path().apply { moveTo(sx, sy); lineTo(ex1, ey1) }
        val s1 = GestureDescription.StrokeDescription(p1, 0L, dragMs.coerceAtLeast(260L), true)
        return dispatchGesture(
            GestureDescription.Builder().addStroke(s1).build(),
            object : GestureResultCallback() {
                override fun onCompleted(g1: GestureDescription?) {
                    onSettleStarted()
                    val p2 = Path().apply { moveTo(ex1, ey1) }
                    val s2 = s1.continueStroke(p2, 0L, settleMs.coerceAtLeast(190L), true)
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
                                    val corrDur = (130L + (moveDist * 0.45).toLong()).coerceIn(140L, 300L)
                                    val p3 = Path().apply { moveTo(ex1, ey1); lineTo(ex2, ey2) }
                                    val s3 = s2.continueStroke(p3, 0L, corrDur, true)
                                    val ok3 = dispatchGesture(
                                        GestureDescription.Builder().addStroke(s3).build(),
                                        object : GestureResultCallback() {
                                            override fun onCompleted(g3: GestureDescription?) {
                                                val p4 = Path().apply { moveTo(ex2, ey2) }
                                                val s4 = s3.continueStroke(p4, 0L, 175L, false)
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
                                    val s3 = s2.continueStroke(p3, 0L, 115L, false)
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

    fun performPhysicsProbe(
        sx: Float,
        sy: Float,
        ax: Float,
        ay: Float,
        bx: Float,
        by: Float,
        cx: Float,
        cy: Float,
        onHoldA: () -> Unit,
        onHoldB: () -> Unit,
        onFinished: (String) -> Unit
    ): Boolean {
        val p1 = Path().apply { moveTo(sx, sy); lineTo(ax, ay) }
        val s1 = GestureDescription.StrokeDescription(p1, 0L, 280L, true)
        return dispatchGesture(
            GestureDescription.Builder().addStroke(s1).build(),
            object : GestureResultCallback() {
                override fun onCompleted(g1: GestureDescription?) {
                    onHoldA()
                    val p2 = Path().apply { moveTo(ax, ay) }
                    val s2 = s1.continueStroke(p2, 0L, 250L, true)
                    val ok2 = dispatchGesture(
                        GestureDescription.Builder().addStroke(s2).build(),
                        object : GestureResultCallback() {
                            override fun onCompleted(g2: GestureDescription?) {
                                val p3 = Path().apply { moveTo(ax, ay); lineTo(bx, by) }
                                val s3 = s2.continueStroke(p3, 0L, 240L, true)
                                val ok3 = dispatchGesture(
                                    GestureDescription.Builder().addStroke(s3).build(),
                                    object : GestureResultCallback() {
                                        override fun onCompleted(g3: GestureDescription?) {
                                            onHoldB()
                                            val p4 = Path().apply { moveTo(bx, by) }
                                            val s4 = s3.continueStroke(p4, 0L, 250L, true)
                                            val ok4 = dispatchGesture(
                                                GestureDescription.Builder().addStroke(s4).build(),
                                                object : GestureResultCallback() {
                                                    override fun onCompleted(g4: GestureDescription?) {
                                                        val p5 = Path().apply { moveTo(bx, by); lineTo(cx, cy) }
                                                        val s5 = s4.continueStroke(p5, 0L, 260L, false)
                                                        val ok5 = dispatchGesture(
                                                            GestureDescription.Builder().addStroke(s5).build(),
                                                            object : GestureResultCallback() {
                                                                override fun onCompleted(g5: GestureDescription?) = onFinished("PROBE_OK")
                                                                override fun onCancelled(g5: GestureDescription?) = onFinished("CANCEL_RET")
                                                            },
                                                            null
                                                        )
                                                        if (!ok5) onFinished("FAIL_RET")
                                                    }
                                                    override fun onCancelled(g4: GestureDescription?) = onFinished("CANCEL_B")
                                                },
                                                null
                                            )
                                            if (!ok4) onFinished("FAIL_B")
                                        }
                                        override fun onCancelled(g3: GestureDescription?) = onFinished("CANCEL_AB")
                                    },
                                    null
                                )
                                if (!ok3) onFinished("FAIL_AB")
                            }
                            override fun onCancelled(g2: GestureDescription?) = onFinished("CANCEL_A")
                        },
                        null
                    )
                    if (!ok2) onFinished("FAIL_A")
                }
                override fun onCancelled(g1: GestureDescription?) = onFinished("CANCEL_START")
            },
            null
        )
    }
}
EOF

# 6. BlitzSolver.kt — Bắt 2 hộp xanh đậm (Bàn 8x8 + Hộp khay) + nhận diện khối siêu chuẩn tới 5x5 (kể cả 3x4 nhiều màu) + AI ưu tiên ăn ngọc mục tiêu
cat << 'EOF' > app/src/main/java/com/thp/blitzauto/BlitzSolver.kt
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

    // Định vị gạch đang bay siêu tốc (< 6ms bằng IntArray), hỗ trợ cả khối nhiều màu gắn ngọc
    fun locateFloatingBlock(
        beforeBmp: Bitmap,
        hoverBmp: Bitmap,
        piece: Piece,
        boardRect: RectF
    ): FloatingLocateResult? {
        if (beforeBmp.isRecycled || hoverBmp.isRecycled) return null
        if (beforeBmp.width != hoverBmp.width || beforeBmp.height != hoverBmp.height) return null
        val w = hoverBmp.width
        val h = hoverBmp.height
        val cellW = boardRect.width() / 8f
        val cellH = boardRect.height() / 8f
        val expW = piece.cols * cellW
        val expH = piece.rows * cellH

        val roiL = (boardRect.left - cellW * 1.8f).toInt().coerceIn(4, w - 30)
        val roiR = (boardRect.right + cellW * 1.8f).toInt().coerceIn(roiL + 24, w - 4)
        val roiT = (boardRect.top - cellH * 2.0f).toInt().coerceIn(4, h - 30)
        val roiB = (boardRect.bottom + cellH * 3.0f).toInt().coerceIn(roiT + 24, h - 4)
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

        val step = 4
        val mw = (roiW - 1) / step + 1
        val mh = (roiH - 1) / step + 1
        if (mw < 8 || mh < 8) return null

        val mask = BooleanArray(mw * mh)
        val sampledPx = IntArray(mw * mh)
        val minLum = (piece.avgLum * 0.65f).coerceAtLeast(78f)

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
                if (diff < 34.0) continue

                val hLum = pixelLum(pH)
                val hCh = pixelChroma(pH)
                val matchMain = rgbDist(hr, hg, hb, piece.avgR, piece.avgG, piece.avgB) < 105.0
                // Chấp nhận cả ô gắn ngọc sáng màu khác (trắng/vàng/cyan) nhưng lọc sạch bóng mờ tối!
                if (hLum >= minLum && (matchMain || hCh >= 45 || hLum >= 175.0)) {
                    mask[mOff + gx] = true
                    sampledPx[mOff + gx] = pH
                }
            }
        }

        val visited = BooleanArray(mw * mh)
        val queue = IntArray(mw * mh)
        var bestScore = -1.0
        var bestLen = 0
        var bestMinX = 0; var bestMaxX = 0
        var bestMinY = 0; var bestMaxY = 0

        for (i in mask.indices) {
            if (!mask[i] || visited[i]) continue
            var qh = 0; var qt = 0
            var cMinX = Int.MAX_VALUE; var cMaxX = -1
            var cMinY = Int.MAX_VALUE; var cMaxY = -1
            var sLum = 0.0; var sCh = 0L
            visited[i] = true
            queue[qt++] = i

            while (qh < qt) {
                val cur = queue[qh++]
                val gx = cur % mw
                val gy = cur / mw
                if (gx < cMinX) cMinX = gx
                if (gx > cMaxX) cMaxX = gx
                if (gy < cMinY) cMinY = gy
                if (gy > cMaxY) cMaxY = gy

                val p = sampledPx[cur]
                sLum += pixelLum(p)
                sCh += pixelChroma(p)

                for (dy in -2..2) {
                    val ny = gy + dy
                    if (ny !in 0 until mh) continue
                    val nRow = ny * mw
                    for (dx in -2..2) {
                        val nx = gx + dx
                        if (nx !in 0 until mw) continue
                        val ni = nRow + nx
                        if (mask[ni] && !visited[ni]) {
                            visited[ni] = true
                            queue[qt++] = ni
                        }
                    }
                }
            }

            if (qt >= 14) {
                val avgL = sLum / qt
                val avgC = sCh.toDouble() / qt
                val sc = qt.toDouble() * (1.0 + avgC / 30.0) * (avgL / 100.0)
                if (sc > bestScore) {
                    bestScore = sc
                    bestLen = qt
                    bestMinX = cMinX; bestMaxX = cMaxX
                    bestMinY = cMinY; bestMaxY = cMaxY
                }
            }
        }

        val minNeeded = ((piece.cells.size * (cellW / step) * (cellH / step)) * 0.18f).toInt().coerceAtLeast(18)
        if (bestLen < minNeeded) return null

        val fMinX = roiL + bestMinX * step
        val fMaxX = roiL + bestMaxX * step
        val fMinY = roiT + bestMinY * step
        val fMaxY = roiT + bestMaxY * step
        val boxW = (fMaxX - fMinX + step).toFloat()
        val boxH = (fMaxY - fMinY + step).toFloat()

        val wRatio = boxW / expW
        val hRatio = boxH / expH
        if (wRatio !in 0.45f..1.55f || hRatio !in 0.45f..1.55f) return null

        return FloatingLocateResult(
            centerX = (fMinX + fMaxX) / 2f,
            centerY = (fMinY + fMaxY) / 2f,
            boxW = boxW,
            boxH = boxH
        )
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
EOF

# 7. CalibrationView.kt — Kéo chỉnh tay 2 chấm góc cho cả Bàn cờ 8x8 và Hộp khay
cat << 'EOF' > app/src/main/java/com/thp/blitzauto/CalibrationView.kt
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
EOF

# 8. BlitzHudView.kt — Lớp phủ HUD hiển thị rõ từng ô con của khối dị (3x4, 1x5...), ô ngọc mục tiêu và mũi tên thả
cat << 'EOF' > app/src/main/java/com/thp/blitzauto/BlitzHudView.kt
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
EOF

# 9. OverlayService.kt — Đồng bộ frame mới khi đo gạch bay + Khóa khung tay + Nút 🧲 ĐO KÉO + Tùy chọn tự qua màn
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
EOF

# 10. MainActivity.kt — Cấu hình đầy đủ cho Block Blitz
cat << 'EOF' > app/src/main/java/com/thp/blitzauto/MainActivity.kt
package com.thp.blitzauto

import android.Manifest
import android.app.Activity
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Color
import android.graphics.drawable.GradientDrawable
import android.media.projection.MediaProjectionManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.provider.Settings
import android.widget.Button
import android.widget.CheckBox
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView
import android.widget.Toast

class MainActivity : Activity() {

    private lateinit var cfg: ConfigStore
    private lateinit var tvOverlayStatus: TextView
    private lateinit var tvAccStatus: TextView

    companion object {
        private const val REQ_CAPTURE = 9201
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        cfg = ConfigStore(this)

        if (Build.VERSION.SDK_INT >= 33 &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 100)
        }

        val scroll = ScrollView(this).apply { setBackgroundColor(Color.rgb(14, 18, 28)) }
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(42, 56, 42, 64)
        }

        fun titleText(s: String) = TextView(this).apply {
            text = s; textSize = 20f; setTextColor(Color.rgb(100, 235, 255)); setPadding(0, 0, 0, 12)
        }
        fun labelText(s: String) = TextView(this).apply {
            text = s; textSize = 13.5f; setTextColor(Color.rgb(215, 225, 240)); setPadding(0, 16, 0, 4)
        }
        fun styledBtn(textStr: String, colorInt: Int, onClick: () -> Unit) = Button(this).apply {
            text = textStr; setTextColor(Color.WHITE); textSize = 14f
            background = GradientDrawable().apply { setColor(colorInt); cornerRadius = 18f }
            layoutParams = LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT
            ).apply { setMargins(0, 10, 0, 10) }
            setOnClickListener { onClick() }
        }

        root.addView(titleText("⚡ BLITZ AUTO v1.0 • BLOCK BLITZ"))

        tvOverlayStatus = labelText("1. Quyền nổi Overlay: ...")
        root.addView(tvOverlayStatus)
        root.addView(styledBtn("Mở Cài Đặt Quyền Overlay", Color.rgb(42, 72, 120)) {
            startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
        })

        tvAccStatus = labelText("2. Dịch vụ Hỗ trợ (BlitzAuto v1.0): ...")
        root.addView(tvAccStatus)
        root.addView(styledBtn("Mở Cài Đặt Dịch Vụ Hỗ Trợ", Color.rgb(42, 72, 120)) {
            startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
        })

        val cbClosedLoop = CheckBox(this).apply {
            text = "🧲 Bám đích trực tiếp trước khi thả (chống đặt lệch)"
            isChecked = cfg.closedLoopAim
            setTextColor(Color.rgb(95, 240, 255)); textSize = 14f; setPadding(0, 14, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.closedLoopAim = c }
        }
        root.addView(cbClosedLoop)

        val cbAutoNext = CheckBox(this).apply {
            text = "⏭ Tự bấm nút Journey / Next khi xong màn (treo xuyên màn)"
            isChecked = cfg.autoNextLevel
            setTextColor(Color.rgb(125, 245, 175)); textSize = 14f; setPadding(0, 6, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.autoNextLevel = c }
        }
        root.addView(cbAutoNext)

        val cbAutoSync = CheckBox(this).apply {
            text = "🔄 Tự bám khung ngầm (TẮT để giữ cứng khung tay)"
            isChecked = cfg.autoSyncFrame
            setTextColor(Color.rgb(255, 195, 110)); textSize = 14f; setPadding(0, 6, 0, 6)
            setOnCheckedChangeListener { _, c -> cfg.autoSyncFrame = c }
        }
        root.addView(cbAutoSync)

        val cbCombo = CheckBox(this).apply {
            text = "🔥 Ưu tiên ăn hàng/cột chứa ngọc mục tiêu & giữ Combo"
            isChecked = cfg.comboPriority
            setTextColor(Color.rgb(255, 225, 110)); textSize = 14f; setPadding(0, 6, 0, 12)
            setOnCheckedChangeListener { _, c -> cfg.comboPriority = c }
        }
        root.addView(cbCombo)

        val tvOffsetY = labelText("Độ nâng dọc (Lift Y): ${"%.2f".format(cfg.dragOffsetCells)} ô (~${cfg.getOffsetYPx().toInt()} px)")
        val sbOffsetY = SeekBar(this).apply {
            max = 98
            progress = ((cfg.dragOffsetCells - 0.30f) * 20f).toInt().coerceIn(0, 98)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 0.30f + p * 0.05f; cfg.dragOffsetCells = v
                    tvOffsetY.text = "Độ nâng dọc (Lift Y): ${"%.2f".format(v)} ô (~${cfg.getOffsetYPx().toInt()} px)"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvOffsetY); root.addView(sbOffsetY)

        val tvGainX = labelText("Lực kéo ngang (GainX): ${"%.2f".format(cfg.dragGainX)}")
        val sbGainX = SeekBar(this).apply {
            max = 100
            progress = ((cfg.dragGainX - 0.65f) * 100f).toInt().coerceIn(0, 100)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 0.65f + p / 100f; cfg.dragGainX = v
                    tvGainX.text = "Lực kéo ngang (GainX): ${"%.2f".format(v)}"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvGainX); root.addView(sbGainX)

        val tvGainY = labelText("Lực kéo dọc (GainY): ${"%.2f".format(cfg.dragGainY)}")
        val sbGainY = SeekBar(this).apply {
            max = 100
            progress = ((cfg.dragGainY - 0.65f) * 100f).toInt().coerceIn(0, 100)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 0.65f + p / 100f; cfg.dragGainY = v
                    tvGainY.text = "Lực kéo dọc (GainY): ${"%.2f".format(v)}"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvGainY); root.addView(sbGainY)

        val tvScale = labelText("Tỉ lệ gạch khay Block Blitz: ${"%.2f".format(cfg.trayScale)} (chuẩn ~0.39)")
        val sbScale = SeekBar(this).apply {
            max = 34 // 0.28 -> 0.62
            progress = ((cfg.trayScale - 0.28f) * 100f).toInt().coerceIn(0, 34)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 0.28f + p / 100f; cfg.trayScale = v
                    tvScale.text = "Tỉ lệ gạch khay Block Blitz: ${"%.2f".format(v)} (chuẩn ~0.39)"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvScale); root.addView(sbScale)

        val tvDelay = labelText("Độ trễ sau thả gạch: ${cfg.moveDelayMs} ms")
        val sbDelay = SeekBar(this).apply {
            max = 1000
            progress = (cfg.moveDelayMs - 200L).toInt().coerceIn(0, 1000)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 200L + p; cfg.moveDelayMs = v
                    tvDelay.text = "Độ trễ sau thả gạch: $v ms"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvDelay); root.addView(sbDelay)

        root.addView(styledBtn("🔄 Reset thông số lực kéo", Color.rgb(92, 74, 128)) {
            cfg.resetDragPhysics()
            sbOffsetY.progress = ((cfg.dragOffsetCells - 0.30f) * 20f).toInt().coerceIn(0, 98)
            sbGainX.progress = ((cfg.dragGainX - 0.65f) * 100f).toInt().coerceIn(0, 100)
            sbGainY.progress = ((cfg.dragGainY - 0.65f) * 100f).toInt().coerceIn(0, 100)
            Toast.makeText(this, "Đã reset Y=1.85ô, Gx=1.00, Gy=1.00!", Toast.LENGTH_SHORT).show()
        })

        root.addView(styledBtn("🚀 BẬT TOOL OVERLAY BLITZ v1.0", Color.rgb(24, 155, 92)) {
            if (!Settings.canDrawOverlays(this)) {
                Toast.makeText(this, "Bật Quyền Overlay (mục 1) trước!", Toast.LENGTH_SHORT).show()
                return@styledBtn
            }
            if (BlitzAutoService.instance == null) {
                Toast.makeText(this, "Bật Dịch vụ Hỗ trợ (mục 2) trước!", Toast.LENGTH_SHORT).show()
                return@styledBtn
            }
            val mpm = getSystemService(Context.MEDIA_PROJECTION_SERVICE) as MediaProjectionManager
            @Suppress("DEPRECATION")
            startActivityForResult(mpm.createScreenCaptureIntent(), REQ_CAPTURE)
        })

        scroll.addView(root)
        setContentView(scroll)
    }

    override fun onResume() {
        super.onResume()
        val hasOverlay = Settings.canDrawOverlays(this)
        val hasAcc = BlitzAutoService.instance != null
        tvOverlayStatus.text = "1. Quyền nổi Overlay: " + if (hasOverlay) "✅ ĐÃ BẬT" else "❌ CHƯA BẬT"
        tvAccStatus.text = "2. Dịch vụ Hỗ trợ (BlitzAuto v1.0): " + if (hasAcc) "✅ ĐÃ BẬT" else "❌ CHƯA BẬT"
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode == REQ_CAPTURE && resultCode == RESULT_OK && data != null) {
            val svc = Intent(this, OverlayService::class.java).apply {
                putExtra("resultCode", resultCode)
                putExtra("data", data)
            }
            startForegroundService(svc)
            moveTaskToBack(true)
        } else {
            Toast.makeText(this, "Bạn cần cho phép Ghi màn hình để tool đọc bàn cờ.", Toast.LENGTH_SHORT).show()
        }
    }
}
EOF

echo "✅ Đã tạo xong toàn bộ mã nguồn BlitzAuto v1.0!"

