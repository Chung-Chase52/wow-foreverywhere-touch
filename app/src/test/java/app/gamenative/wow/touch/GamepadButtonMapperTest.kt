package app.gamenative.wow.touch

import android.view.KeyEvent
import com.winlator.xserver.XKeycode
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test

class GamepadButtonMapperTest {
    @Test
    fun keyCodeToButtonMapsAllStandardControllerButtons() {
        assertEquals(GamepadButton.A, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_A))
        assertEquals(GamepadButton.B, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_B))
        assertEquals(GamepadButton.X, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_X))
        assertEquals(GamepadButton.Y, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_Y))
        assertEquals(GamepadButton.LB, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_L1))
        assertEquals(GamepadButton.RB, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_R1))
        assertEquals(GamepadButton.LT, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_L2))
        assertEquals(GamepadButton.RT, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_R2))
        assertEquals(GamepadButton.L3, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_THUMBL))
        assertEquals(GamepadButton.R3, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_THUMBR))
        assertEquals(GamepadButton.VIEW, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_SELECT))
        assertEquals(GamepadButton.MENU, GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_BUTTON_START))
        assertNull(GamepadButtonMapper.keyCodeToButton(KeyEvent.KEYCODE_VOLUME_UP))
    }

    @Test
    fun radialSkillActionsMatchGenshinTouchBarKeycodes() {
        assertEquals(XKeycode.KEY_F7, GamepadAction.SKILL_1.keycode)
        assertEquals(XKeycode.KEY_F12, GamepadAction.SKILL_6.keycode)
        assertEquals(XKeycode.KEY_HOME, GamepadAction.SKILL_7.keycode)
        assertEquals(XKeycode.KEY_KP_MULTIPLY, GamepadAction.SKILL_12.keycode)
    }

    @Test
    fun defaultMappingConfigPassesThroughEveryButton() {
        val cfg = GamepadMappingConfig()
        for (btn in GamepadButton.entries) {
            assertEquals(GamepadAction.PASSTHROUGH, cfg.actionFor(btn))
        }
    }
}
