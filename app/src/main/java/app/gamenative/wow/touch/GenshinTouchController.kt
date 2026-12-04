package app.gamenative.wow.touch

import android.os.Handler
import android.os.Looper
import com.winlator.inputcontrols.GamepadState
import com.winlator.math.XForm
import com.winlator.renderer.ViewTransformation
import com.winlator.xserver.Pointer
import com.winlator.xserver.XKeycode
import com.winlator.xserver.XServer
import kotlin.math.atan2
import kotlin.math.hypot
import kotlin.math.roundToInt

/**
 * XServer / WinHandler에 직접 키보드(W/S/Q/E, F1~F6, SPACE, TAB),
 * 360° 아날로그 좌측 스틱 상태, 우클릭 상대 카메라 회전 및 탭 좌클릭을 주입하는 컨트롤러.
 *
 * 별도 ADB/Shizuku 없이 앱 프로세스 내부에서 0ms 지연으로 동작한다.
 */
class GenshinTouchController(
    private val xServerProvider: () -> XServer?,
) {
    private val mainHandler = Handler(Looper.getMainLooper())
    private val pressedWasd = mutableSetOf<XKeycode>()
    private val pressedSkills = mutableSetOf<XKeycode>()
    private val repeatRunnables = mutableMapOf<XKeycode, Runnable>()
    private val gamepadState = GamepadState()
    private var analogActive = false

    private var cameraDragging = false
    val isCameraDragging: Boolean get() = cameraDragging
    private var cameraRightButtonDown = false
    private var cameraPressRunnable: Runnable? = null
    private var leftDragging = false
    private var cameraAccumX = 0f
    private var cameraAccumY = 0f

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

    // CTRL + key, for the addon's rotate binding (CTRL-NUMPADDIVIDE).
    fun tapCtrlKey(keycode: XKeycode) {
        val xServer = xServerProvider() ?: return
        xServer.injectKeyPress(XKeycode.KEY_CTRL_L)
        xServer.injectKeyPress(keycode)
        mainHandler.postDelayed({
            xServerProvider()?.let {
                it.injectKeyRelease(keycode)
                it.injectKeyRelease(XKeycode.KEY_CTRL_L)
            }
        }, 60L)
    }

    fun tapKey(keycode: XKeycode) {
        val xServer = xServerProvider() ?: return
        xServer.injectKeyPress(keycode)
        mainHandler.postDelayed({
            xServerProvider()?.injectKeyRelease(keycode)
        }, 40L)
    }

    fun setSkillPressed(keycode: XKeycode, pressed: Boolean, autoRepeat: Boolean = false) {
        val xServer = xServerProvider() ?: return
        if (pressed) {
            if (pressedSkills.add(keycode)) {
                xServer.injectKeyPress(keycode)
                if (autoRepeat) {
                    val runnable = object : Runnable {
                        override fun run() {
                            if (!pressedSkills.contains(keycode)) return
                            val xs = xServerProvider() ?: return
                            xs.injectKeyRelease(keycode)
                            xs.injectKeyPress(keycode)
                            mainHandler.postDelayed(this, 140L)
                        }
                    }
                    repeatRunnables.remove(keycode)?.let { mainHandler.removeCallbacks(it) }
                    repeatRunnables[keycode] = runnable
                    mainHandler.postDelayed(runnable, 220L)
                }
            }
        } else {
            repeatRunnables.remove(keycode)?.let { mainHandler.removeCallbacks(it) }
            if (pressedSkills.remove(keycode)) {
                xServer.injectKeyRelease(keycode)
            }
        }
    }

    /**
     * 빈 화면 드래그 시작 시 마우스 우클릭(BUTTON_RIGHT)을 눌러
     * 캐릭터 정면과 카메라가 함께 돌아가는 원신/액션 RPG식 카메라 회전을 시작한다.
     */
    fun beginCameraDrag(px: Float, py: Float, viewW: Float, viewH: Float) {
        val xServer = xServerProvider() ?: return
        if (cameraDragging) return
        // 캐릭터 머리 위 3D 빈 공간(50%, 42%)으로 먼저 커서를 옮긴 뒤 1프레임(20ms) 후 우클릭을 눌러
        // Wine/WoW가 직전 UI 호버 잔상 없이 100% 3D 카메라 회전 모드에 진입하도록 보장한다.
        val anchor = worldAnchor(xServer)
        if (anchor != null) {
            xServer.injectPointerMove(anchor.first, anchor.second)
        } else {
            val pt = toXServerPoint(xServer, px, py, viewW, viewH)
            if (pt != null) {
                xServer.injectPointerMove(pt.first, pt.second)
            }
        }
        cameraDragging = true
        cameraRightButtonDown = false
        cameraAccumX = 0f
        cameraAccumY = 0f
        cameraPressRunnable?.let { mainHandler.removeCallbacks(it) }
        val r = Runnable {
            if (!cameraDragging) return@Runnable
            val xs = xServerProvider() ?: return@Runnable
            xs.injectPointerButtonPress(Pointer.Button.BUTTON_RIGHT)
            cameraRightButtonDown = true
        }
        cameraPressRunnable = r
        mainHandler.postDelayed(r, 20L)
    }

    fun moveCameraDelta(dxPx: Float, dyPx: Float, sensitivity: Float) {
        if (!cameraDragging || !cameraRightButtonDown) return
        val xServer = xServerProvider() ?: return
        cameraAccumX += dxPx * sensitivity
        cameraAccumY += dyPx * sensitivity
        val sendX = cameraAccumX.toInt()
        val sendY = cameraAccumY.toInt()
        if (sendX != 0 || sendY != 0) {
            cameraAccumX -= sendX
            cameraAccumY -= sendY
            xServer.injectPointerMoveDelta(sendX, sendY)
        }
    }

    fun endCameraDrag() {
        cameraPressRunnable?.let { mainHandler.removeCallbacks(it) }
        cameraPressRunnable = null
        if (!cameraDragging) return
        cameraDragging = false
        val wasDown = cameraRightButtonDown
        cameraRightButtonDown = false
        cameraAccumX = 0f
        cameraAccumY = 0f
        if (wasDown) {
            xServerProvider()?.injectPointerButtonRelease(Pointer.Button.BUTTON_RIGHT)
        }
    }

    /**
     * 지도 이동·창 옮기기·아이템 드래그 등을 위한 좌클릭 누른 채 드래그 시작.
     */
    fun beginLeftDrag(px: Float, py: Float, viewW: Float, viewH: Float) {
        val xServer = xServerProvider() ?: return
        if (leftDragging) return
        if (cameraDragging) endCameraDrag()
        val pt = toXServerPoint(xServer, px, py, viewW, viewH) ?: return
        xServer.injectPointerMove(pt.first, pt.second)
        xServer.injectPointerButtonPress(Pointer.Button.BUTTON_LEFT)
        leftDragging = true
    }

    fun moveLeftDrag(px: Float, py: Float, viewW: Float, viewH: Float) {
        if (!leftDragging) return
        val xServer = xServerProvider() ?: return
        val pt = toXServerPoint(xServer, px, py, viewW, viewH) ?: return
        xServer.injectPointerMove(pt.first, pt.second)
    }

    fun endLeftDrag() {
        if (!leftDragging) return
        leftDragging = false
        xServerProvider()?.injectPointerButtonRelease(Pointer.Button.BUTTON_LEFT)
    }

    /**
     * 드래그가 아닌 짧은 탭일 때 정확한 XServer 좌표로 좌클릭(타겟팅/NPC/UI)을 전달한다.
     */
    fun injectLeftTap(px: Float, py: Float, viewW: Float, viewH: Float) {
        val xServer = xServerProvider() ?: return
        val pt = toXServerPoint(xServer, px, py, viewW, viewH) ?: return
        xServer.injectPointerMove(pt.first, pt.second)
        xServer.injectPointerButtonPress(Pointer.Button.BUTTON_LEFT)
        mainHandler.postDelayed({
            xServerProvider()?.injectPointerButtonRelease(Pointer.Button.BUTTON_LEFT)
        }, 35L)
    }

    /**
     * 길게 누르기(Long Press) 시 정확한 XServer 좌표로 우클릭(아이템 사용/상점 판매/메뉴)을 전달한다.
     */
    fun injectRightTap(px: Float, py: Float, viewW: Float, viewH: Float) {
        val xServer = xServerProvider() ?: return
        val pt = toXServerPoint(xServer, px, py, viewW, viewH) ?: return
        xServer.injectPointerMove(pt.first, pt.second)
        xServer.injectPointerButtonPress(Pointer.Button.BUTTON_RIGHT)
        mainHandler.postDelayed({
            xServerProvider()?.injectPointerButtonRelease(Pointer.Button.BUTTON_RIGHT)
        }, 35L)
    }

    fun injectZoomScroll(zoomIn: Boolean) {
        val xServer = xServerProvider() ?: return
        // The wheel zooms the camera only over the world, not over a frame such as the minimap.
        worldAnchor(xServer)?.let { xServer.injectPointerMove(it.first, it.second) }
        val btn = if (zoomIn) Pointer.Button.BUTTON_SCROLL_UP else Pointer.Button.BUTTON_SCROLL_DOWN
        xServer.injectPointerButtonPress(btn)
        xServer.injectPointerButtonRelease(btn)
    }

    fun releaseAll() {
        endCameraDrag()
        endLeftDrag()
        releaseWasd()
        resetAnalogStick()
        for (r in repeatRunnables.values) {
            mainHandler.removeCallbacks(r)
        }
        repeatRunnables.clear()
        val xServer = xServerProvider()
        if (xServer != null) {
            for (k in pressedSkills.toList()) {
                xServer.injectKeyRelease(k)
            }
        }
        pressedSkills.clear()
    }

    /** Above the character's head (50%, 42%) in the game window, or in the whole screen when it isn't known. */
    private fun worldAnchor(xServer: XServer): Pair<Int, Int>? {
        val crop = xServer.viewCrop
        if (crop != null) return (crop[0] + crop[2] / 2) to (crop[1] + (crop[3] * 0.42f).toInt())
        val screenInfo = xServer.screenInfo ?: return null
        if (screenInfo.width <= 0 || screenInfo.height <= 0) return null
        return (screenInfo.width / 2) to (screenInfo.height * 0.42f).toInt()
    }

    private fun toXServerPoint(
        xServer: XServer,
        px: Float,
        py: Float,
        viewW: Float,
        viewH: Float,
    ): Pair<Int, Int>? {
        val screenInfo = xServer.screenInfo ?: return null
        if (viewW <= 0f || viewH <= 0f) return null
        val vt = ViewTransformation()
        vt.update(viewW.toInt(), viewH.toInt(), screenInfo.width.toInt(), screenInfo.height.toInt(), xServer.viewCrop)
        val invAspect = 1.0f / vt.aspect
        val xform = XForm.getInstance()
        val isFullscreen = xServer.renderer?.isFullscreen == true
        if (!isFullscreen) {
            XForm.makeTranslation(xform, -vt.viewOffsetX.toFloat(), -vt.viewOffsetY.toFloat())
            XForm.scale(xform, invAspect, invAspect)
            XForm.translate(xform, vt.cropX.toFloat(), vt.cropY.toFloat())
        } else {
            XForm.makeScale(xform, invAspect, invAspect)
        }
        val pt = XForm.transformPoint(xform, px, py)
        val sx = pt[0].roundToInt().coerceIn(0, screenInfo.width.toInt() - 1)
        val sy = pt[1].roundToInt().coerceIn(0, screenInfo.height.toInt() - 1)
        return sx to sy
    }

    private fun updateWasd(nx: Float, ny: Float, deadzone: Float) {
        val mag = hypot(nx.toDouble(), ny.toDouble()).toFloat()
        val next = mutableSetOf<XKeycode>()
        if (mag >= deadzone) {
            // 시점 기준 8방향 이동: 위=W, 아래=S, 왼쪽=Q(좌측 게걸음), 오른쪽=E(우측 게걸음)
            // atan2(ny, nx): 우=0°, 하=90°, 좌=180°, 상=-90°
            val deg = Math.toDegrees(atan2(ny.toDouble(), nx.toDouble()))
            when {
                deg >= -22.5 && deg < 22.5 -> next += XKeycode.KEY_E
                deg >= 22.5 && deg < 67.5 -> {
                    next += XKeycode.KEY_S
                    next += XKeycode.KEY_E
                }
                deg >= 67.5 && deg < 112.5 -> next += XKeycode.KEY_S
                deg >= 112.5 && deg < 157.5 -> {
                    next += XKeycode.KEY_S
                    next += XKeycode.KEY_Q
                }
                deg >= 157.5 || deg < -157.5 -> next += XKeycode.KEY_Q
                deg >= -157.5 && deg < -112.5 -> {
                    next += XKeycode.KEY_W
                    next += XKeycode.KEY_Q
                }
                deg >= -112.5 && deg < -67.5 -> next += XKeycode.KEY_W
                else -> {
                    next += XKeycode.KEY_W
                    next += XKeycode.KEY_E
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
        gamepadState.updateThumbstick(false, outX, outY)
        val moving = outX != 0f || outY != 0f
        if (moving || analogActive) {
            analogActive = moving
            xServer.winHandler?.sendVirtualGamepadState(gamepadState)
        }
    }

    private fun resetAnalogStick() {
        if (!analogActive) return
        analogActive = false
        gamepadState.updateThumbstick(false, 0f, 0f)
        xServerProvider()?.winHandler?.sendVirtualGamepadState(gamepadState)
    }

    /**
     * 백그라운드 복귀(ON_RESUME) 시 가상 게임패드 연결 플래그와 중립 상태를 재전송해
     * 좌측 아날로그 조이스틱이 먹통이 되는 현상을 방지한다.
     */
    fun reassertVirtualGamepad() {
        analogActive = false
        gamepadState.updateThumbstick(false, 0f, 0f)
        xServerProvider()?.winHandler?.sendVirtualGamepadState(gamepadState)
    }
}
