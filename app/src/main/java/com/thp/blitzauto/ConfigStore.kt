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
