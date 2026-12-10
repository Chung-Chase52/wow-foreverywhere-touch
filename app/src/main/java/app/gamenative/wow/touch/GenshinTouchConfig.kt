package app.gamenative.wow.touch

import android.content.Context
import androidx.annotation.StringRes
import app.gamenative.R
import com.winlator.xserver.XKeycode

enum class JoystickInputMode {
    ANALOG_GAMEPAD,
    WASD_8WAY,
}

data class RadialSkillSlot(
    val id: String,
    val label: String,
    @StringRes val labelRes: Int? = null,
    val keycode: XKeycode,
    val isMain: Boolean = false,
    val isAux: Boolean = false,
    val angleDeg: Float = 0f,
    val radiusScale: Float = 1f,
)

data class SkillOffsetDp(
    val endDp: Float,
    val bottomDp: Float,
)

data class GenshinTouchConfig(
    val enabled: Boolean = true,
    val joystickMode: JoystickInputMode = JoystickInputMode.ANALOG_GAMEPAD,
    val floatingJoystick: Boolean = true,
    val joyMarginStartDp: Float = 28f,
    val joyMarginBottomDp: Float = 28f,
    val joySizeDp: Float = 148f,
    val joyDeadzone: Float = 0.16f,
    val joyAlpha: Float = 0.45f,
    val cameraSensitivity: Float = 1.2f,
    val anchorEndDp: Float = 34f,
    val anchorBottomDp: Float = 24f,
    val mainButtonDiameterDp: Float = 82f,
    val subButtonDiameterDp: Float = 62f,
    val arcRadiusDp: Float = 148f,
    val auxBarEndDp: Float = 180f,
    val auxBarBottomDp: Float = 120f,
    val touchFeedbackAlpha: Float = 0.18f,
    val extraSlotCount: Int = 0,
    val customPositions: Map<String, SkillOffsetDp> = emptyMap(),
) {
    /**
     * 각 스킬 버튼(F1~F6)의 기본 우하단(BottomEnd) 기준 중심 오프셋(dp)을 반환한다.
     * 사용자가 드래그로 개별 이동한 경우 customPositions가 우선 적용된다.
     */
    fun resolveSlotOffsetDp(slot: RadialSkillSlot): SkillOffsetDp {
        customPositions[slot.id]?.let { return it }
        val mainHalf = mainButtonDiameterDp / 2f
        val mainEnd = anchorEndDp + mainHalf
        val mainBottom = anchorBottomDp + mainHalf
        if (slot.isMain) {
            return SkillOffsetDp(endDp = mainEnd, bottomDp = mainBottom)
        }
        val rad = Math.toRadians(slot.angleDeg.toDouble())
        val r = arcRadiusDp * slot.radiusScale
        return SkillOffsetDp(
            endDp = mainEnd + r * kotlin.math.cos(rad).toFloat(),
            bottomDp = mainBottom + r * kotlin.math.sin(rad).toFloat(),
        )
    }
    /**
     * WoW Lua 애드온(GenshinTouchBar)의 모바일 전용 독립 스킬 슬롯(F7~F12 바인딩)과
     * 1:1 매칭되는 순수 스킬 부채꼴 슬롯 목록.
     * PC의 1~6 / F1~F5 단축키 및 NumLock 상태와 충돌하지 않는다.
     */
    fun buildSkillSlots(): List<RadialSkillSlot> {
        val subKeys = listOf(
            "2" to XKeycode.KEY_F8,
            "3" to XKeycode.KEY_F9,
            "4" to XKeycode.KEY_F10,
            "5" to XKeycode.KEY_F11,
            "6" to XKeycode.KEY_F12,
        )
        val slots = mutableListOf<RadialSkillSlot>()
        slots += RadialSkillSlot(
            id = "main_f1",
            label = "1",
            keycode = XKeycode.KEY_F7,
            isMain = true,
        )
        val minDeg = 6f
        val maxDeg = 94f
        val step = (maxDeg - minDeg) / (subKeys.size - 1)
        subKeys.forEachIndexed { idx, (label, keycode) ->
            slots += RadialSkillSlot(
                id = "sub_${idx + 2}",
                label = label,
                keycode = keycode,
                angleDeg = minDeg + step * idx,
                radiusScale = 1f,
            )
        }
        val extraKeys = listOf(
            "7" to XKeycode.KEY_HOME,
            "8" to XKeycode.KEY_END,
            "9" to XKeycode.KEY_PRIOR,
            "10" to XKeycode.KEY_NEXT,
            "11" to XKeycode.KEY_DEL,
            "12" to XKeycode.KEY_KP_MULTIPLY,
        )
        val extraAngles = listOf(8f, 26f, 44f, 62f, 80f, 98f)
        val activeExtra = extraSlotCount.coerceIn(0, extraKeys.size)
        for (i in 0 until activeExtra) {
            val (label, keycode) = extraKeys[i]
            slots += RadialSkillSlot(
                id = "extra_${i + 7}",
                label = label,
                keycode = keycode,
                angleDeg = extraAngles[i],
                radiusScale = 1.52f,
            )
        }
        return slots
    }

    /**
     * 부채꼴과 분리된 2줄(3x2) 보조 버튼 바 (1줄: 상호/점프/TAB, 2줄: 자동달리기/지도/ESC).
     */
    fun buildAuxSlots(): List<RadialSkillSlot> = listOf(
        RadialSkillSlot(
            id = "aux_interact",
            label = "F",
            labelRes = R.string.genshin_touch_btn_interact,
            keycode = XKeycode.KEY_F,
            isAux = true,
        ),
        RadialSkillSlot(
            id = "aux_jump",
            label = "SPC",
            labelRes = R.string.genshin_touch_btn_jump,
            keycode = XKeycode.KEY_SPACE,
            isAux = true,
        ),
        RadialSkillSlot(
            id = "aux_tab",
            label = "TAB",
            labelRes = R.string.genshin_touch_btn_tab,
            keycode = XKeycode.KEY_TAB,
            isAux = true,
        ),
        RadialSkillSlot(
            id = "aux_autorun",
            label = "RUN",
            labelRes = R.string.genshin_touch_btn_autorun,
            keycode = XKeycode.KEY_NUM_LOCK,
            isAux = true,
        ),
        RadialSkillSlot(
            id = "aux_map",
            label = "M",
            labelRes = R.string.genshin_touch_btn_map,
            keycode = XKeycode.KEY_M,
            isAux = true,
        ),
        RadialSkillSlot(
            id = "aux_esc",
            label = "ESC",
            labelRes = R.string.genshin_touch_btn_esc,
            keycode = XKeycode.KEY_ESC,
            isAux = true,
        ),
    )
}

object GenshinTouchConfigStore {
    private const val PREF_NAME = "wow_genshin_touch_overlay"
    private const val CONFIG_VERSION = 4
    private val ALL_SLOT_IDS = listOf(
        "main_f1", "sub_2", "sub_3", "sub_4", "sub_5", "sub_6",
        "extra_7", "extra_8", "extra_9", "extra_10", "extra_11", "extra_12",
    )

    fun load(context: Context): GenshinTouchConfig {
        val prefs = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE)
        val d = GenshinTouchConfig()
        val storedVersion = prefs.getInt("configVersion", 1)
        val customPos = mutableMapOf<String, SkillOffsetDp>()
        for (slotId in ALL_SLOT_IDS) {
            val endKey = "pos_${slotId}_end"
            val botKey = "pos_${slotId}_bot"
            if (prefs.contains(endKey) && prefs.contains(botKey)) {
                customPos[slotId] = SkillOffsetDp(
                    endDp = prefs.getFloat(endKey, 0f),
                    bottomDp = prefs.getFloat(botKey, 0f),
                )
            }
        }
        if (storedVersion < CONFIG_VERSION) {
            // 기존 사용자 버튼 배치는 유지하면서 원신식 기본 모드(ANALOG_GAMEPAD)로 마이그레이션
            val migrated = d.copy(
                auxBarEndDp = prefs.getFloat("auxBarEndDp", d.auxBarEndDp),
                auxBarBottomDp = prefs.getFloat("auxBarBottomDp", d.auxBarBottomDp),
                customPositions = customPos,
            )
            save(context, migrated)
            return migrated
        }
        val modeName = prefs.getString("joystickMode", d.joystickMode.name)
        val mode = runCatching { JoystickInputMode.valueOf(modeName ?: d.joystickMode.name) }
            .getOrDefault(d.joystickMode)
        return GenshinTouchConfig(
            enabled = prefs.getBoolean("enabled", d.enabled),
            joystickMode = mode,
            floatingJoystick = prefs.getBoolean("floatingJoystick", d.floatingJoystick),
            joyMarginStartDp = prefs.getFloat("joyMarginStartDp", d.joyMarginStartDp),
            joyMarginBottomDp = prefs.getFloat("joyMarginBottomDp", d.joyMarginBottomDp),
            joySizeDp = prefs.getFloat("joySizeDp", d.joySizeDp),
            joyDeadzone = prefs.getFloat("joyDeadzone", d.joyDeadzone),
            joyAlpha = prefs.getFloat("joyAlpha", d.joyAlpha),
            cameraSensitivity = prefs.getFloat("cameraSensitivity", d.cameraSensitivity),
            anchorEndDp = prefs.getFloat("anchorEndDp", d.anchorEndDp),
            anchorBottomDp = prefs.getFloat("anchorBottomDp", d.anchorBottomDp),
            mainButtonDiameterDp = prefs.getFloat("mainButtonDiameterDp", d.mainButtonDiameterDp),
            subButtonDiameterDp = prefs.getFloat("subButtonDiameterDp", d.subButtonDiameterDp),
            arcRadiusDp = prefs.getFloat("arcRadiusDp", d.arcRadiusDp),
            auxBarEndDp = prefs.getFloat("auxBarEndDp", d.auxBarEndDp),
            auxBarBottomDp = prefs.getFloat("auxBarBottomDp", d.auxBarBottomDp),
            touchFeedbackAlpha = prefs.getFloat("touchFeedbackAlpha", d.touchFeedbackAlpha),
            extraSlotCount = prefs.getInt("extraSlotCount", d.extraSlotCount).coerceIn(0, 6),
            customPositions = customPos,
        )
    }

    fun save(context: Context, config: GenshinTouchConfig) {
        val editor = context.getSharedPreferences(PREF_NAME, Context.MODE_PRIVATE).edit()
            .putInt("configVersion", CONFIG_VERSION)
            .putBoolean("enabled", config.enabled)
            .putString("joystickMode", config.joystickMode.name)
            .putBoolean("floatingJoystick", config.floatingJoystick)
            .putFloat("joyMarginStartDp", config.joyMarginStartDp)
            .putFloat("joyMarginBottomDp", config.joyMarginBottomDp)
            .putFloat("joySizeDp", config.joySizeDp)
            .putFloat("joyDeadzone", config.joyDeadzone)
            .putFloat("joyAlpha", config.joyAlpha)
            .putFloat("cameraSensitivity", config.cameraSensitivity)
            .putFloat("anchorEndDp", config.anchorEndDp)
            .putFloat("anchorBottomDp", config.anchorBottomDp)
            .putFloat("mainButtonDiameterDp", config.mainButtonDiameterDp)
            .putFloat("subButtonDiameterDp", config.subButtonDiameterDp)
            .putFloat("arcRadiusDp", config.arcRadiusDp)
            .putFloat("auxBarEndDp", config.auxBarEndDp)
            .putFloat("auxBarBottomDp", config.auxBarBottomDp)
            .putFloat("touchFeedbackAlpha", config.touchFeedbackAlpha)
            .putInt("extraSlotCount", config.extraSlotCount.coerceIn(0, 6))
        for (slotId in ALL_SLOT_IDS) {
            val pos = config.customPositions[slotId]
            if (pos != null) {
                editor.putFloat("pos_${slotId}_end", pos.endDp)
                editor.putFloat("pos_${slotId}_bot", pos.bottomDp)
            } else {
                editor.remove("pos_${slotId}_end")
                editor.remove("pos_${slotId}_bot")
            }
        }
        editor.apply()
    }
}
