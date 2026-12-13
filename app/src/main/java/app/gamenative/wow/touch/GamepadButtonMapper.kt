package app.gamenative.wow.touch

import android.content.Context
import android.view.KeyEvent
import android.view.MotionEvent
import com.winlator.xserver.Pointer
import com.winlator.xserver.XKeycode
import com.winlator.xserver.XServer

enum class GamepadButton(val label: String) {
    A("A"),
    B("B"),
    X("X"),
    Y("Y"),
    LB("LB"),
    RB("RB"),
    LT("LT"),
    RT("RT"),
    DPAD_UP("↑"),
    DPAD_DOWN("↓"),
    DPAD_LEFT("←"),
    DPAD_RIGHT("→"),
    L3("L3"),
    R3("R3"),
    VIEW("좌≡"),
    MENU("우≡"),
}

enum class GamepadAction(
    val displayName: String,
    val shortLabel: String,
    val keycode: XKeycode? = null,
    val shift: Boolean = false,
) {
    PASSTHROUGH("기본 패드 동작", "기본"),
    PAD_1("패드 전용 1번 (P1)", "P1", XKeycode.KEY_F1, shift = true),
    PAD_2("패드 전용 2번 (P2)", "P2", XKeycode.KEY_F2, shift = true),
    PAD_3("패드 전용 3번 (P3)", "P3", XKeycode.KEY_F3, shift = true),
    PAD_4("패드 전용 4번 (P4)", "P4", XKeycode.KEY_F4, shift = true),
    PAD_5("패드 전용 5번 (P5)", "P5", XKeycode.KEY_F5, shift = true),
    PAD_6("패드 전용 6번 (P6)", "P6", XKeycode.KEY_F6, shift = true),
    PAD_7("패드 전용 7번 (P7)", "P7", XKeycode.KEY_F7, shift = true),
    PAD_8("패드 전용 8번 (P8)", "P8", XKeycode.KEY_F8, shift = true),
    PAD_9("패드 전용 9번 (P9)", "P9", XKeycode.KEY_F9, shift = true),
    PAD_10("패드 전용 10번 (P10)", "P10", XKeycode.KEY_F10, shift = true),
    PAD_11("패드 전용 11번 (P11)", "P11", XKeycode.KEY_F11, shift = true),
    PAD_12("패드 전용 12번 (P12)", "P12", XKeycode.KEY_F12, shift = true),
    SKILL_1("부채꼴 1번 (원버튼)", "1번", XKeycode.KEY_F7),
    SKILL_2("부채꼴 2번", "2번", XKeycode.KEY_F8),
    SKILL_3("부채꼴 3번", "3번", XKeycode.KEY_F9),
    SKILL_4("부채꼴 4번", "4번", XKeycode.KEY_F10),
    SKILL_5("부채꼴 5번", "5번", XKeycode.KEY_F11),
    SKILL_6("부채꼴 6번", "6번", XKeycode.KEY_F12),
    SKILL_7("부채꼴 7번", "7번", XKeycode.KEY_HOME),
    SKILL_8("부채꼴 8번", "8번", XKeycode.KEY_END),
    SKILL_9("부채꼴 9번", "9번", XKeycode.KEY_PRIOR),
    SKILL_10("부채꼴 10번", "10번", XKeycode.KEY_NEXT),
    SKILL_11("부채꼴 11번", "11번", XKeycode.KEY_DEL),
    SKILL_12("부채꼴 12번", "12번", XKeycode.KEY_KP_MULTIPLY),
    JUMP("점프 (Space)", "점프", XKeycode.KEY_SPACE),
    TAB_TARGET("대상 전환 (Tab)", "타겟", XKeycode.KEY_TAB),
    INTERACT("상호작용 (F)", "상호", XKeycode.KEY_F),
    MAP("지도 (M)", "지도", XKeycode.KEY_M),
    BAGS("가방 (B)", "가방", XKeycode.KEY_B),
    ESC("메뉴 / 취소 (ESC)", "ESC", XKeycode.KEY_ESC),
    AUTORUN("자동 달리기", "달리기", XKeycode.KEY_NUM_LOCK),
    LEFT_CLICK("마우스 좌클릭", "좌클릭"),
    RIGHT_CLICK("마우스 우클릭", "우클릭"),
    DISABLED("사용 안 함 (차단)", "차단"),
}

data class GamepadMappingConfig(
    val enabled: Boolean = false,
    val bindings: Map<GamepadButton, GamepadAction> = emptyMap(),
) {
    fun actionFor(button: GamepadButton): GamepadAction = bindings[button] ?: GamepadAction.PASSTHROUGH
}

object GamepadMappingStore {
    private const val PREFS = "wow_gamepad_custom_mapping"
    private const val KEY_ENABLED = "enabled"

    @Volatile
    var current: GamepadMappingConfig = GamepadMappingConfig()
        private set

    fun load(context: Context): GamepadMappingConfig {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val enabled = prefs.getBoolean(KEY_ENABLED, false)
        val map = mutableMapOf<GamepadButton, GamepadAction>()
        for (btn in GamepadButton.entries) {
            val raw = prefs.getString("btn_${btn.name}", null) ?: continue
            val action = runCatching { GamepadAction.valueOf(raw) }.getOrNull() ?: continue
            if (action != GamepadAction.PASSTHROUGH) {
                map[btn] = action
            }
        }
        val cfg = GamepadMappingConfig(enabled = enabled, bindings = map)
        current = cfg
        return cfg
    }

    fun save(context: Context, config: GamepadMappingConfig) {
        current = config
        val editor = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
            .putBoolean(KEY_ENABLED, config.enabled)
        for (btn in GamepadButton.entries) {
            val action = config.actionFor(btn)
            if (action == GamepadAction.PASSTHROUGH) {
                editor.remove("btn_${btn.name}")
            } else {
                editor.putString("btn_${btn.name}", action.name)
            }
        }
        editor.apply()
    }
}

/**
 * Intercepts mapped physical gamepad buttons and injects the assigned XKeycode / mouse click,
 * while leaving left/right analog sticks completely untouched for native 360° gamepad movement.
 */
object GamepadButtonMapper {
    private const val TRIGGER_PRESS_THRESHOLD = 0.5f
    private const val TRIGGER_RELEASE_THRESHOLD = 0.35f
    private const val HAT_THRESHOLD = 0.5f

    private val pressedButtons = mutableSetOf<GamepadButton>()

    fun keyCodeToButton(keyCode: Int): GamepadButton? = when (keyCode) {
        KeyEvent.KEYCODE_BUTTON_A -> GamepadButton.A
        KeyEvent.KEYCODE_BUTTON_B -> GamepadButton.B
        KeyEvent.KEYCODE_BUTTON_X -> GamepadButton.X
        KeyEvent.KEYCODE_BUTTON_Y -> GamepadButton.Y
        KeyEvent.KEYCODE_BUTTON_L1 -> GamepadButton.LB
        KeyEvent.KEYCODE_BUTTON_R1 -> GamepadButton.RB
        KeyEvent.KEYCODE_BUTTON_L2 -> GamepadButton.LT
        KeyEvent.KEYCODE_BUTTON_R2 -> GamepadButton.RT
        KeyEvent.KEYCODE_DPAD_UP -> GamepadButton.DPAD_UP
        KeyEvent.KEYCODE_DPAD_DOWN -> GamepadButton.DPAD_DOWN
        KeyEvent.KEYCODE_DPAD_LEFT -> GamepadButton.DPAD_LEFT
        KeyEvent.KEYCODE_DPAD_RIGHT -> GamepadButton.DPAD_RIGHT
        KeyEvent.KEYCODE_BUTTON_THUMBL -> GamepadButton.L3
        KeyEvent.KEYCODE_BUTTON_THUMBR -> GamepadButton.R3
        KeyEvent.KEYCODE_BUTTON_SELECT -> GamepadButton.VIEW
        KeyEvent.KEYCODE_BUTTON_START -> GamepadButton.MENU
        else -> null
    }

    fun handleKeyEvent(event: KeyEvent, xServer: XServer?): Boolean {
        val cfg = GamepadMappingStore.current
        if (!cfg.enabled) return false
        val button = keyCodeToButton(event.keyCode) ?: return false
        val action = cfg.actionFor(button)
        if (action == GamepadAction.PASSTHROUGH) return false
        if (action == GamepadAction.DISABLED) return true

        when (event.action) {
            KeyEvent.ACTION_DOWN -> {
                if (event.repeatCount == 0 && pressedButtons.add(button)) {
                    injectAction(action, pressed = true, xServer = xServer)
                }
            }
            KeyEvent.ACTION_UP -> {
                if (pressedButtons.remove(button)) {
                    injectAction(action, pressed = false, xServer = xServer)
                }
            }
        }
        return true
    }

    /**
     * Handles analog triggers (LT/RT) and D-Pad hat axes (AXIS_HAT_X/Y) for mapped buttons.
     * Never consumes the MotionEvent itself so left/right analog sticks continue smoothly.
     */
    fun handleMotionEvent(event: MotionEvent, xServer: XServer?) {
        val cfg = GamepadMappingStore.current
        if (!cfg.enabled) return

        val ltVal = maxOf(
            event.getAxisValue(MotionEvent.AXIS_LTRIGGER),
            event.getAxisValue(MotionEvent.AXIS_BRAKE),
        )
        updateAxisButton(GamepadButton.LT, ltVal, TRIGGER_PRESS_THRESHOLD, TRIGGER_RELEASE_THRESHOLD, cfg, xServer)

        val rtVal = maxOf(
            event.getAxisValue(MotionEvent.AXIS_RTRIGGER),
            event.getAxisValue(MotionEvent.AXIS_GAS),
        )
        updateAxisButton(GamepadButton.RT, rtVal, TRIGGER_PRESS_THRESHOLD, TRIGGER_RELEASE_THRESHOLD, cfg, xServer)

        val hatX = event.getAxisValue(MotionEvent.AXIS_HAT_X)
        val hatY = event.getAxisValue(MotionEvent.AXIS_HAT_Y)
        updateAxisButton(GamepadButton.DPAD_LEFT, -hatX, HAT_THRESHOLD, HAT_THRESHOLD, cfg, xServer)
        updateAxisButton(GamepadButton.DPAD_RIGHT, hatX, HAT_THRESHOLD, HAT_THRESHOLD, cfg, xServer)
        updateAxisButton(GamepadButton.DPAD_UP, -hatY, HAT_THRESHOLD, HAT_THRESHOLD, cfg, xServer)
        updateAxisButton(GamepadButton.DPAD_DOWN, hatY, HAT_THRESHOLD, HAT_THRESHOLD, cfg, xServer)
    }

    private fun updateAxisButton(
        button: GamepadButton,
        value: Float,
        pressThreshold: Float,
        releaseThreshold: Float,
        cfg: GamepadMappingConfig,
        xServer: XServer?,
    ) {
        val action = cfg.actionFor(button)
        if (action == GamepadAction.PASSTHROUGH || action == GamepadAction.DISABLED) return
        val isPressed = pressedButtons.contains(button)
        if (!isPressed && value >= pressThreshold) {
            pressedButtons.add(button)
            injectAction(action, pressed = true, xServer = xServer)
        } else if (isPressed && value < releaseThreshold) {
            pressedButtons.remove(button)
            injectAction(action, pressed = false, xServer = xServer)
        }
    }

    fun releaseAll(xServer: XServer?) {
        val cfg = GamepadMappingStore.current
        val snapshot = pressedButtons.toList()
        pressedButtons.clear()
        for (btn in snapshot) {
            val action = cfg.actionFor(btn)
            if (action != GamepadAction.PASSTHROUGH && action != GamepadAction.DISABLED) {
                injectAction(action, pressed = false, xServer = xServer)
            }
        }
    }

    private fun injectAction(action: GamepadAction, pressed: Boolean, xServer: XServer?) {
        val xs = xServer ?: return
        val kc = action.keycode
        if (kc != null) {
            if (action.shift) {
                if (pressed) {
                    xs.injectKeyPress(XKeycode.KEY_SHIFT_L)
                    xs.injectKeyPress(kc)
                } else {
                    xs.injectKeyRelease(kc)
                    xs.injectKeyRelease(XKeycode.KEY_SHIFT_L)
                }
            } else {
                if (pressed) xs.injectKeyPress(kc) else xs.injectKeyRelease(kc)
            }
            return
        }
        when (action) {
            GamepadAction.LEFT_CLICK -> {
                if (pressed) xs.injectPointerButtonPress(Pointer.Button.BUTTON_LEFT)
                else xs.injectPointerButtonRelease(Pointer.Button.BUTTON_LEFT)
            }
            GamepadAction.RIGHT_CLICK -> {
                if (pressed) xs.injectPointerButtonPress(Pointer.Button.BUTTON_RIGHT)
                else xs.injectPointerButtonRelease(Pointer.Button.BUTTON_RIGHT)
            }
            else -> Unit
        }
    }
}
