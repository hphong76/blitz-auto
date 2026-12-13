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

        root.addView(titleText("⚡ BLITZ AUTO v1.2 • BLOCK BLITZ"))

        tvOverlayStatus = labelText("1. Quyền nổi Overlay: ...")
        root.addView(tvOverlayStatus)
        root.addView(styledBtn("Mở Cài Đặt Quyền Overlay", Color.rgb(42, 72, 120)) {
            startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
        })

        tvAccStatus = labelText("2. Dịch vụ Hỗ trợ (BlitzAuto v1.2): ...")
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
            max = 105
            progress = ((cfg.dragGainX - 0.70f) * 100f).toInt().coerceIn(0, 100)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 0.70f + p / 100f; cfg.dragGainX = v
                    tvGainX.text = "Lực kéo ngang (GainX): ${"%.2f".format(v)}"
                }
                override fun onStartTrackingTouch(s: SeekBar?) {}
                override fun onStopTrackingTouch(s: SeekBar?) {}
            })
        }
        root.addView(tvGainX); root.addView(sbGainX)

        val tvGainY = labelText("Lực kéo dọc (GainY): ${"%.2f".format(cfg.dragGainY)}")
        val sbGainY = SeekBar(this).apply {
            max = 105
            progress = ((cfg.dragGainY - 0.70f) * 100f).toInt().coerceIn(0, 100)
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(s: SeekBar?, p: Int, f: Boolean) {
                    val v = 0.70f + p / 100f; cfg.dragGainY = v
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
            max = 1050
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
            sbGainX.progress = ((cfg.dragGainX - 0.70f) * 100f).toInt().coerceIn(0, 100)
            sbGainY.progress = ((cfg.dragGainY - 0.70f) * 100f).toInt().coerceIn(0, 100)
            Toast.makeText(this, "Đã reset Y=1.80ô, Gx=1.30, Gy=1.25!", Toast.LENGTH_SHORT).show()
        })

        root.addView(styledBtn("🚀 BẬT TOOL OVERLAY BLITZ v1.2", Color.rgb(24, 155, 92)) {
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
        tvAccStatus.text = "2. Dịch vụ Hỗ trợ (BlitzAuto v1.2): " + if (hasAcc) "✅ ĐÃ BẬT" else "❌ CHƯA BẬT"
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
