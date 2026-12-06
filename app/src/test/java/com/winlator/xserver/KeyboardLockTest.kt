package com.winlator.xserver

import io.mockk.mockk
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class KeyboardLockTest {
    private val numLock = XKeycode.KEY_NUM_LOCK.id
    private val numLockFlag = Keyboard.getModifierFlag(numLock).toLong()

    private fun Keyboard.tap(keycode: Byte) {
        setKeyPress(keycode, 0)
        setKeyRelease(keycode)
    }

    @Test
    fun numLockStaysOnAfterItsReleaseUntilPressedAgain() {
        val keyboard = Keyboard(mockk(relaxed = true))

        keyboard.tap(numLock)
        assertTrue(keyboard.modifiersMask.isSet(numLockFlag))

        keyboard.tap(XKeycode.KEY_SPACE.id)
        assertTrue(keyboard.modifiersMask.isSet(numLockFlag))

        keyboard.tap(numLock)
        assertFalse(keyboard.modifiersMask.isSet(numLockFlag))
    }

    @Test
    fun aRepeatedNumLockPressDoesNotToggleAgain() {
        val keyboard = Keyboard(mockk(relaxed = true))

        keyboard.setKeyPress(numLock, 0)
        keyboard.setKeyPress(numLock, 0)
        keyboard.setKeyRelease(numLock)

        assertTrue(keyboard.modifiersMask.isSet(numLockFlag))
    }

    @Test
    fun shiftIsStillOnlyOnWhileHeld() {
        val keyboard = Keyboard(mockk(relaxed = true))
        val shift = XKeycode.KEY_SHIFT_L.id
        val shiftFlag = Keyboard.getModifierFlag(shift).toLong()

        keyboard.setKeyPress(shift, 0)
        assertTrue(keyboard.modifiersMask.isSet(shiftFlag))
        keyboard.setKeyRelease(shift)
        assertFalse(keyboard.modifiersMask.isSet(shiftFlag))
    }
}
