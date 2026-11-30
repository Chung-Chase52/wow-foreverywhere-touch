package app.gamenative.wow.touch

import com.winlator.inputcontrols.GamepadState
import com.winlator.xserver.XKeycode
import com.winlator.xserver.XServer
import kotlin.math.atan2
import kotlin.math.hypot

/**
 * XServer / WinHandler에 직접 키보드(WASD, F1~F6, SPACE, TAB) 및
 * 360° 아날로그 좌측 스틱 상태를 주입하는 경량 컨트롤러.
 *
 * 별도 ADB/Shizuku 없이 앱 프로세스 내부에서 0ms 지연으로 동작한다.
 */
class GenshinTouchController(
    private val xServerProvider: () -> XServer?,
) {
    private val pressedWasd = mutableSetOf<XKeycode>()
    private val pressedSkills = mutableSetOf<XKeycode>()
    private val gamepadState = GamepadState()
    private var analogActive = false

    fun updateJoystick(
        nx: Float,
        ny: Float,
        deadzone: Float,
        mode: JoystickInputMode,
    ) {
        when (mode) {
            JoystickInputMode.WASD_8WAY -> {
                if (analogActive) resetAnalogStick()
                updateWasd(nx, ny, deadzone)
            }
            JoystickInputMode.ANALOG_GAMEPAD -> {
                if (pressedWasd.isNotEmpty()) releaseWasd()
                updateAnalogStick(nx, ny, deadzone)
            }
        }
    }

    fun releaseJoystick() {
        releaseWasd()
        resetAnalogStick()
    }

    fun setSkillPressed(keycode: XKeycode, pressed: Boolean) {
        val xServer = xServerProvider() ?: return
        if (pressed) {
            if (pressedSkills.add(keycode)) {
                xServer.injectKeyPress(keycode)
            }
        } else {
            if (pressedSkills.remove(keycode)) {
                xServer.injectKeyRelease(keycode)
            }
        }
    }

    fun releaseAll() {
        releaseWasd()
        resetAnalogStick()
        val xServer = xServerProvider()
        if (xServer != null) {
            for (k in pressedSkills.toList()) {
                xServer.injectKeyRelease(k)
            }
        }
        pressedSkills.clear()
    }

    private fun updateWasd(nx: Float, ny: Float, deadzone: Float) {
        val mag = hypot(nx.toDouble(), ny.toDouble()).toFloat()
        val next = mutableSetOf<XKeycode>()
        if (mag >= deadzone) {
            // 표준 WASD 8방향: 위=W, 아래=S, 왼쪽=A, 오른쪽=D
            // atan2(ny, nx): 우=0°, 하=90°, 좌=180°, 상=-90°
            val deg = Math.toDegrees(atan2(ny.toDouble(), nx.toDouble()))
            when {
                deg >= -22.5 && deg < 22.5 -> next += XKeycode.KEY_D
                deg >= 22.5 && deg < 67.5 -> {
                    next += XKeycode.KEY_S
                    next += XKeycode.KEY_D
                }
                deg >= 67.5 && deg < 112.5 -> next += XKeycode.KEY_S
                deg >= 112.5 && deg < 157.5 -> {
                    next += XKeycode.KEY_S
                    next += XKeycode.KEY_A
                }
                deg >= 157.5 || deg < -157.5 -> next += XKeycode.KEY_A
                deg >= -157.5 && deg < -112.5 -> {
                    next += XKeycode.KEY_W
                    next += XKeycode.KEY_A
                }
                deg >= -112.5 && deg < -67.5 -> next += XKeycode.KEY_W
                else -> {
                    next += XKeycode.KEY_W
                    next += XKeycode.KEY_D
                }
            }
        }

        val xServer = xServerProvider() ?: return
        val toRelease = pressedWasd - next
        val toPress = next - pressedWasd
        for (k in toRelease) {
            xServer.injectKeyRelease(k)
            pressedWasd.remove(k)
        }
        for (k in toPress) {
            xServer.injectKeyPress(k)
            pressedWasd.add(k)
        }
    }

    private fun releaseWasd() {
        if (pressedWasd.isEmpty()) return
        val xServer = xServerProvider()
        if (xServer != null) {
            for (k in pressedWasd.toList()) {
                xServer.injectKeyRelease(k)
            }
        }
        pressedWasd.clear()
    }

    private fun updateAnalogStick(nx: Float, ny: Float, deadzone: Float) {
        val xServer = xServerProvider() ?: return
        val mag = hypot(nx.toDouble(), ny.toDouble()).toFloat()
        val outX: Float
        val outY: Float
        if (mag < deadzone) {
            outX = 0f
            outY = 0f
        } else {
            val scaled = ((mag - deadzone) / (1f - deadzone)).coerceIn(0f, 1f)
            outX = (nx / mag) * scaled
            outY = (ny / mag) * scaled
        }
        val changed = gamepadState.updateThumbstick(false, outX, outY)
        if (changed || (!analogActive && (outX != 0f || outY != 0f))) {
            analogActive = outX != 0f || outY != 0f
            xServer.winHandler?.sendVirtualGamepadState(gamepadState)
        }
    }

    private fun resetAnalogStick() {
        if (!analogActive) return
        analogActive = false
        gamepadState.updateThumbstick(false, 0f, 0f)
        xServerProvider()?.winHandler?.sendVirtualGamepadState(gamepadState)
    }
}
