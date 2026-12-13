package app.gamenative.wow.touch

import android.app.Activity
import android.content.Context
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.hardware.input.InputManager
import android.view.InputDevice
import android.view.View
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.filled.ScreenRotation
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.onSizeChanged
import androidx.compose.ui.platform.LocalConfiguration
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import androidx.lifecycle.compose.LocalLifecycleOwner
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import app.gamenative.PluviaApp
import app.gamenative.R
import com.winlator.xserver.XServer
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin

private enum class TwoFingerMode {
    NONE,
    DECIDING,
    PINCH,
    PAN,
}

private fun hasExternalMouse(context: Context): Boolean {
    val im = context.getSystemService(Context.INPUT_SERVICE) as? InputManager ?: return false
    for (id in im.inputDeviceIds) {
        val dev = im.getInputDevice(id) ?: continue
        if (dev.isVirtual) continue
        // Under pointer capture the same mouse reports MOUSE_RELATIVE instead of MOUSE
        val isMouse = (dev.sources and InputDevice.SOURCE_MOUSE) == InputDevice.SOURCE_MOUSE ||
            (dev.sources and InputDevice.SOURCE_MOUSE_RELATIVE) == InputDevice.SOURCE_MOUSE_RELATIVE
        // 삼성 내장 sec_touchpad는 외부 장치가 아닌데도 KEYBOARD | MOUSE | TOUCHPAD 를 보고해 PC 모드로 오인된다
        val isTouchpad = (dev.sources and InputDevice.SOURCE_TOUCHPAD) == InputDevice.SOURCE_TOUCHPAD
        if (isMouse && !isTouchpad) return true
    }
    return false
}

private fun hasPhysicalGamepad(context: Context): Boolean {
    val im = context.getSystemService(Context.INPUT_SERVICE) as? InputManager ?: return false
    for (id in im.inputDeviceIds) {
        val dev = im.getInputDevice(id) ?: continue
        if (dev.isVirtual) continue
        val isGamepad = (dev.sources and InputDevice.SOURCE_GAMEPAD) == InputDevice.SOURCE_GAMEPAD
        val isJoystick = (dev.sources and InputDevice.SOURCE_JOYSTICK) == InputDevice.SOURCE_JOYSTICK
        if (isGamepad || isJoystick) return true
    }
    return false
}

object GenshinTouchOverlayState {
    @Volatile
    var isActive: Boolean = false
}

/**
 * XServerScreen 위에 올라가는 원신식 모바일 RPG 터치 오버레이.
 *
 * - 빈 영역에는 터치 리스너가 전혀 없으므로 카메라 회전·타겟 탭이 그대로 아래 XServer/TouchpadView로 통과한다.
 * - 좌측 하단: 반투명 가상 조이스틱 (360° 아날로그 / 8방향 WASD 전환 지원)
 * - 우측 하단: 인게임 Lua 부채꼴 액션바(GenshinTouchBar)와 좌표를 맞추는 완전 투명 멀티터치 버튼
 * - 상단 핸들: ON/OFF, 위치 캘리브레이션, 조이스틱 모드 전환
 */
@Composable
fun GenshinTouchOverlay(
    xServerProvider: () -> XServer?,
    onShowKeyboard: () -> Unit = {},
    onHideKeyboard: () -> Unit = {},
    registerEnterCallback: ((() -> Unit)?) -> Unit = {},
) {
    val context = LocalContext.current
    val density = LocalDensity.current
    val isPortrait = LocalConfiguration.current.orientation == Configuration.ORIENTATION_PORTRAIT
    // 게임 실행 시 항상 터치 UI가 기본으로 켜진 상태로 시작한다.
    var config by remember { mutableStateOf(GenshinTouchConfigStore.load(context).copy(enabled = true)) }
    var gamepadConfig by remember { mutableStateOf(GamepadMappingStore.load(context)) }
    var showGamepadMapper by remember { mutableStateOf(false) }
    var menuExpanded by remember { mutableStateOf(false) }
    var editMode by remember { mutableStateOf(false) }
    var dragMode by remember { mutableStateOf(false) }
    var externalMouseConnected by remember { mutableStateOf(hasExternalMouse(context)) }
    var pcModeOverride by remember { mutableStateOf<Boolean?>(null) }
    val isPcMode = pcModeOverride ?: externalMouseConnected
    var physicalGamepadConnected by remember { mutableStateOf(hasPhysicalGamepad(context)) }
    var gamepadModeOverride by remember { mutableStateOf<Boolean?>(null) }
    val isGamepadMode = !isPcMode && (gamepadModeOverride ?: physicalGamepadConnected)
    val hideTouchOverlay = isPcMode || isGamepadMode
    var rootWidthPx by remember { mutableFloatStateOf(0f) }
    var rootHeightPx by remember { mutableFloatStateOf(0f) }
    var lastSyncedTimestamp by remember { mutableStateOf(0L) }
    var pendingReloadSyncToken by remember { mutableStateOf(0) }
    var resumeToken by remember { mutableStateOf(0) }
    val lifecycleOwner = LocalLifecycleOwner.current

    val controller = remember { GenshinTouchController(xServerProvider) }

    // 외부 마우스(PC 모드) 및 물리 게임패드(패드 모드) 연결/해제를 실시간 감지해 터치 오버레이를 자동 전환한다.
    DisposableEffect(context) {
        val inputManager = context.getSystemService(Context.INPUT_SERVICE) as? InputManager
        val listener = object : InputManager.InputDeviceListener {
            private fun refresh() {
                val mouse = hasExternalMouse(context)
                if (mouse != externalMouseConnected) {
                    externalMouseConnected = mouse
                    pcModeOverride = null
                }
                val pad = hasPhysicalGamepad(context)
                if (pad != physicalGamepadConnected) {
                    physicalGamepadConnected = pad
                    gamepadModeOverride = null
                    if (!pad) {
                        showGamepadMapper = false
                    }
                    // 패드 분리 시 Winlator 기본 가상 패드 오버레이가 다시 뜨지 않도록 즉시 숨김
                    if (config.enabled) {
                        PluviaApp.inputControlsView?.setShowTouchscreenControls(false)
                        PluviaApp.inputControlsView?.visibility = View.GONE
                    }
                }
            }
            override fun onInputDeviceAdded(deviceId: Int) = refresh()
            override fun onInputDeviceRemoved(deviceId: Int) = refresh()
            override fun onInputDeviceChanged(deviceId: Int) = refresh()
        }
        inputManager?.registerInputDeviceListener(listener, null)
        onDispose {
            inputManager?.unregisterInputDeviceListener(listener)
        }
    }

    // PC 모드 또는 패드 모드 전환 시 WoW 애드온에 부채꼴 숨김/복구 신호를 보낸다 (F7~F12 바인딩은 유지됨).
    LaunchedEffect(hideTouchOverlay, config.enabled) {
        if (!config.enabled) return@LaunchedEffect
        if (hideTouchOverlay) {
            controller.releaseAll()
            editMode = false
            dragMode = false
            controller.tapKey(com.winlator.xserver.XKeycode.KEY_KP_ADD)
            // 게임 로딩 중에 PC/패드 모드가 이미 켜져 있던 경우를 대비해 진입 후에도 자동 재동기화
            kotlinx.coroutines.delay(6000L)
            controller.tapKey(com.winlator.xserver.XKeycode.KEY_KP_ADD)
            kotlinx.coroutines.delay(10000L)
            controller.tapKey(com.winlator.xserver.XKeycode.KEY_KP_ADD)
            kotlinx.coroutines.delay(12000L)
            controller.tapKey(com.winlator.xserver.XKeycode.KEY_KP_ADD)
        } else {
            controller.tapKey(com.winlator.xserver.XKeycode.KEY_KP_SUBTRACT)
        }
    }

    // 패드 연결/분리 직후 Winlator 핫플러그가 가상 패드를 다시 띄워도 즉시 숨김 유지
    LaunchedEffect(physicalGamepadConnected, config.enabled) {
        if (!config.enabled) return@LaunchedEffect
        for (waitMs in listOf(0L, 250L, 800L)) {
            if (waitMs > 0L) kotlinx.coroutines.delay(waitMs)
            PluviaApp.inputControlsView?.let { ic ->
                ic.setShowTouchscreenControls(false)
                if (ic.visibility != View.GONE) ic.visibility = View.GONE
            }
        }
    }

    // 백그라운드 전환/복귀 시 눌린 입력을 정리하고 조이스틱·터치 오버레이 상태를 재초기화한다.
    DisposableEffect(lifecycleOwner, config.enabled) {
        val observer = LifecycleEventObserver { _, event ->
            when (event) {
                Lifecycle.Event.ON_PAUSE -> {
                    controller.releaseAll()
                }
                Lifecycle.Event.ON_RESUME -> {
                    controller.releaseAll()
                    if (config.enabled) {
                        controller.reassertVirtualGamepad()
                        PluviaApp.inputControlsView?.let { ic ->
                            if (ic.visibility != View.GONE) ic.visibility = View.GONE
                        }
                        PluviaApp.touchpadView?.let { tp ->
                            tp.setTouchscreenMouseDisabled(false)
                            tp.setTouchscreenMode(true)
                            tp.setMoveCursorToTouchpoint(true)
                        }
                        resumeToken++
                    }
                }
                else -> Unit
            }
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose {
            lifecycleOwner.lifecycle.removeObserver(observer)
        }
    }

    fun syncNow(force: Boolean = false): Boolean {
        if (rootWidthPx <= 0f || rootHeightPx <= 0f) return false
        val info = GenshinTouchSync.findLatestSavedVariables() ?: return false
        if (!force && info.lastModified <= lastSyncedTimestamp) return false
        val synced = GenshinTouchSync.applySyncToConfig(
            file = info.file,
            current = config,
            xServer = xServerProvider(),
            viewW = rootWidthPx,
            viewH = rootHeightPx,
            density = density.density,
        )
        if (synced != null) {
            lastSyncedTimestamp = info.lastModified
            config = synced
            GenshinTouchConfigStore.save(context, synced)
            return true
        }
        return false
    }

    // Turning the screen makes the controller list refresh, which drops the virtual gamepad, so a turn
    // runs the same recovery as coming back from the background.
    var recoveredPortrait by remember { mutableStateOf(isPortrait) }
    LaunchedEffect(isPortrait) {
        if (isPortrait == recoveredPortrait) return@LaunchedEffect
        recoveredPortrait = isPortrait
        controller.releaseAll()
        resumeToken++
    }

    // 백그라운드 복귀 직후 Wine/XEnvironment가 완전히 재개된 시점(0ms, 500ms, 1500ms)에도
    // 가상 게임패드 연결 상태와 InputControlsView 숨김을 재동기화한다.
    LaunchedEffect(resumeToken, config.enabled) {
        if (!config.enabled || resumeToken == 0) return@LaunchedEffect
        for (waitMs in listOf(0L, 500L, 1000L)) {
            if (waitMs > 0L) delay(waitMs)
            controller.reassertVirtualGamepad()
            PluviaApp.inputControlsView?.let { ic ->
                if (ic.visibility != View.GONE) ic.visibility = View.GONE
            }
            PluviaApp.touchpadView?.let { tp ->
                tp.setTouchscreenMouseDisabled(false)
                tp.setTouchscreenMode(true)
                tp.setMoveCursorToTouchpoint(true)
            }
        }
    }

    // Turning the phone turns the game only while the phone's auto-rotate is on; otherwise the screen
    // stays put and the rotate button turns it.
    fun autoRotateOn(): Boolean =
        android.provider.Settings.System.getInt(
            context.contentResolver,
            android.provider.Settings.System.ACCELEROMETER_ROTATION,
            0,
        ) == 1

    fun holdScreen(portrait: Boolean) {
        (context as? Activity)?.requestedOrientation = if (portrait) {
            ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
        } else {
            ActivityInfo.SCREEN_ORIENTATION_USER_LANDSCAPE
        }
    }

    fun viewIsPortrait(): Boolean =
        context.resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT

    // 런처에서 '세로 풀스크린으로 시작'을 켜고 들어왔으면 진입 시 자동으로 세로 방향 적용
    LaunchedEffect(Unit) {
        val portrait = app.gamenative.ui.screen.wow.WoWLauncherState.launchPortrait
        if (autoRotateOn() && !portrait) {
            (context as? Activity)?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR
        } else {
            holdScreen(portrait)
        }
    }

    // The rotate button turns the screen to the other orientation and holds it there.
    fun turnScreen() {
        holdScreen(!isPortrait)
    }

    // With auto-rotate on, a turn held by the rotate button goes back to following the phone once the
    // phone itself is held that way. Switching auto-rotate on or off in the middle of a game follows too.
    DisposableEffect(Unit) {
        val listener = object : android.view.OrientationEventListener(context) {
            override fun onOrientationChanged(degrees: Int) {
                if (degrees == ORIENTATION_UNKNOWN) return
                val activity = context as? Activity ?: return
                val heldPortrait = degrees <= 30 || degrees >= 330 || degrees in 150..210
                val heldLandscape = degrees in 60..120 || degrees in 240..300
                val matches = when (activity.requestedOrientation) {
                    ActivityInfo.SCREEN_ORIENTATION_PORTRAIT -> heldPortrait
                    ActivityInfo.SCREEN_ORIENTATION_USER_LANDSCAPE,
                    ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE -> heldLandscape
                    else -> false
                }
                if (matches && autoRotateOn()) activity.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR
            }
        }
        if (listener.canDetectOrientation()) listener.enable()
        val autoRotateObserver = object : android.database.ContentObserver(android.os.Handler(android.os.Looper.getMainLooper())) {
            override fun onChange(selfChange: Boolean) {
                if (autoRotateOn()) {
                    (context as? Activity)?.requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_SENSOR
                } else {
                    holdScreen(viewIsPortrait())
                }
            }
        }
        context.contentResolver.registerContentObserver(
            android.provider.Settings.System.getUriFor(android.provider.Settings.System.ACCELEROMETER_ROTATION),
            false,
            autoRotateObserver,
        )
        onDispose {
            listener.disable()
            context.contentResolver.unregisterContentObserver(autoRotateObserver)
        }
    }

    // When the view and the game window face different ways, ask the addon to turn the window.
    // Once they agree, the touch circles follow the skill buttons of that orientation.
    LaunchedEffect(Unit) {
        var lastSent = 0L
        var syncedCrop: List<Int>? = null
        var lockedTicks = 0
        var lastUnlock = 0L
        while (true) {
            delay(1000L)
            if (app.gamenative.wow.PipState.active) continue
            val xServer = xServerProvider() ?: continue
            // The game locks the cursor only while the camera is held. Locked with no button down means it lost
            // the right button's release (a drag over a window turn) and taps no longer click: ask it to let go.
            val cursorLocked = xServer.grabManager.confinementBounds != null &&
                !xServer.pointer.isButtonPressed(com.winlator.xserver.Pointer.Button.BUTTON_RIGHT) &&
                !xServer.pointer.isButtonPressed(com.winlator.xserver.Pointer.Button.BUTTON_LEFT) &&
                !controller.isCameraDragging
            lockedTicks = if (cursorLocked) lockedTicks + 1 else 0
            if (lockedTicks >= 2 && android.os.SystemClock.elapsedRealtime() - lastUnlock > 3000L) {
                lastUnlock = android.os.SystemClock.elapsedRealtime()
                controller.tapCtrlKey(com.winlator.xserver.XKeycode.KEY_KP_MULTIPLY)
            }
            val crop = xServer.viewCrop ?: continue
            val gamePortrait = crop[3] > crop[2]
            val now = android.os.SystemClock.elapsedRealtime()
            if (gamePortrait != viewIsPortrait()) {
                // Turning the window while the camera is held leaves the game stuck in mouselook.
                if (now - lastSent > 4000L && !controller.isCameraDragging) {
                    lastSent = now
                    controller.tapCtrlKey(com.winlator.xserver.XKeycode.KEY_KP_DIVIDE)
                }
            } else if (crop.toList() != syncedCrop && config.enabled) {
                syncedCrop = crop.toList()
                syncNow(force = true)
            }
        }
    }

    // 게임 시작 시 1회만 SavedVariables에서 자동 맞춤 수행 (평소 주기적 디스크 폴링 제거로 배터리·발열 절감)
    LaunchedEffect(config.enabled, rootWidthPx, rootHeightPx) {
        if (!config.enabled || rootWidthPx <= 0f || rootHeightPx <= 0f) return@LaunchedEffect
        syncNow(force = false)
    }

    // 인게임 '스킬 설정 ⚙'을 연 뒤 '/reload'로 SavedVariables가 갱신되면 자동으로 Android 터치 원을 1회 재동기화
    LaunchedEffect(pendingReloadSyncToken) {
        if (pendingReloadSyncToken == 0) return@LaunchedEffect
        repeat(20) {
            delay(2500L)
            if (syncNow(force = false)) return@LaunchedEffect
        }
    }

    // 활성화 시 기존 Winlator 가상 패드(InputControlsView)를 숨기고,
    // 빈 화면 직접 터치(좌클릭/드래그)가 먹도록 TouchpadView를 터치스크린 모드로 유지한다.
    LaunchedEffect(config.enabled) {
        GenshinTouchOverlayState.isActive = config.enabled
        if (config.enabled) {
            // AndroidView 및 컨테이너 초기화 타이밍 이후에도 상태가 덮어쓰이지 않도록 초기 몇 초간 동기화
            repeat(30) {
                PluviaApp.inputControlsView?.let { ic ->
                    if (ic.visibility != View.GONE) ic.visibility = View.GONE
                }
                PluviaApp.touchpadView?.let { tp ->
                    tp.setTouchscreenMouseDisabled(false)
                    tp.setTouchscreenMode(true)
                    tp.setMoveCursorToTouchpoint(true)
                }
                kotlinx.coroutines.delay(200)
            }
        } else {
            controller.releaseAll()
            editMode = false
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            GenshinTouchOverlayState.isActive = false
            controller.releaseAll()
            GamepadButtonMapper.releaseAll(xServerProvider())
        }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            // Nothing over the game in picture-in-picture.
            .graphicsLayer { alpha = if (app.gamenative.wow.PipState.active) 0f else 1f }
            .onSizeChanged { size ->
                rootWidthPx = size.width.toFloat()
                rootHeightPx = size.height.toFloat()
            },
    ) {
        if (config.enabled && !hideTouchOverlay) {
            // 0. 빈 영역 카메라 회전(우클릭 상대 드래그) + 짧은 탭(좌클릭) + 핀치 줌 / 좌클릭 드래그 레이어
            if (!editMode) {
                CameraTouchLayer(
                    sensitivity = config.cameraSensitivity,
                    forceLeftDrag = dragMode,
                    controller = controller,
                    modifier = Modifier.fillMaxSize(),
                )
            }

            val isPortraitScreen = androidx.compose.ui.platform.LocalConfiguration.current.orientation ==
                android.content.res.Configuration.ORIENTATION_PORTRAIT

            // 1. 좌측 하단 가상 조이스틱 (플로팅 영역형 또는 고정형, 편집 모드에서는 드래그로 위치 이동)
            if (config.floatingJoystick && !editMode && !dragMode) {
                FloatingVirtualJoystickZone(
                    config = config,
                    isPortraitScreen = isPortraitScreen,
                    rootWidthPx = rootWidthPx,
                    rootHeightPx = rootHeightPx,
                    resumeToken = resumeToken,
                    controller = controller,
                    onMove = { nx, ny ->
                        controller.updateJoystick(nx, ny, config.joyDeadzone, JoystickInputMode.ANALOG_GAMEPAD)
                    },
                    onRelease = { controller.releaseJoystick() },
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .fillMaxWidth(if (isPortraitScreen) 0.46f else 0.38f)
                        .fillMaxHeight(if (isPortraitScreen) 0.45f else 0.58f),
                )
            } else if (!dragMode) {
                VirtualJoystickPad(
                    config = config,
                    editMode = editMode,
                    resumeToken = resumeToken,
                    onMove = { nx, ny ->
                        controller.updateJoystick(nx, ny, config.joyDeadzone, JoystickInputMode.ANALOG_GAMEPAD)
                    },
                    onRelease = { controller.releaseJoystick() },
                    onDragPosition = { newStartDp, newBottomDp ->
                        config = config.copy(
                            joyMarginStartDp = newStartDp.coerceIn(4f, 320f),
                            joyMarginBottomDp = newBottomDp.coerceIn(4f, 220f),
                        )
                    },
                    onDragPositionEnd = {
                        GenshinTouchConfigStore.save(context, config)
                    },
                    modifier = Modifier
                        .align(Alignment.BottomStart)
                        .padding(
                            start = if (isPortraitScreen) 18.dp else config.joyMarginStartDp.dp,
                            bottom = if (isPortraitScreen) maxOf(config.joyMarginBottomDp, 158f).dp else config.joyMarginBottomDp.dp,
                        ),
                )
            }

            // 2. 우측 하단 스킬 버튼들 (1~12, 꾹 누르면 연속 시전 + 편집 모드에서 자유 드래그 배치)
            //    드래그 모드(dragMode)에서는 인게임 WoW 버튼을 손가락으로 직접 끌어 옮길 수 있도록 터치를 통과시킨다.
            if (!dragMode) {
                RadialSkillCluster(
                    config = config,
                    editMode = editMode,
                    onSkillChange = { slot, pressed ->
                        controller.setSkillPressed(slot.keycode, pressed, autoRepeat = true)
                    },
                    onSlotDragged = { slotId, newEndDp, newBottomDp ->
                        val updated = config.customPositions.toMutableMap()
                        updated[slotId] = SkillOffsetDp(
                            endDp = newEndDp.coerceIn(12f, 900f),
                            bottomDp = newBottomDp.coerceIn(12f, 500f),
                        )
                        config = config.copy(customPositions = updated)
                    },
                    onSlotDragEnd = {
                        GenshinTouchConfigStore.save(context, config)
                    },
                    modifier = Modifier.align(Alignment.BottomEnd),
                )
            }

            // 2-b. 보조 버튼 바
            // 세로 모드: 떠다니는 원형 바 대신 WoW 하단 도크 최상단(y=120~148)에 딱 맞춰 게임 UI 버튼 스타일로 도킹
            // (점프/자동/상호는 WoW 보호 하드웨어 이벤트이므로 Android 하드웨어 키 전송으로 100% 동작 보장)
            if (isPortraitScreen) {
                val auxSlotsByKey = remember(config) { config.buildAuxSlots().associateBy { it.keycode } }
                // 우측부터: 채팅, 점프, 상호, 자동, TAB, ESC (좌→우: ESC, TAB, 자동, 상호, 점프, 채팅)
                val portraitAuxOrder = listOf(
                    com.winlator.xserver.XKeycode.KEY_ESC,
                    com.winlator.xserver.XKeycode.KEY_TAB,
                    com.winlator.xserver.XKeycode.KEY_NUM_LOCK,
                    com.winlator.xserver.XKeycode.KEY_F,
                    com.winlator.xserver.XKeycode.KEY_SPACE,
                ).mapNotNull { auxSlotsByKey[it] }
                val chatLabel = stringResource(R.string.genshin_touch_chat)
                val imeVisible = WindowInsets.ime.getBottom(density) > 0
                var wasImeVisible by remember { mutableStateOf(false) }
                var chatClosedExplicitly by remember { mutableStateOf(false) }

                DisposableEffect(Unit) {
                    registerEnterCallback { chatClosedExplicitly = true }
                    onDispose { registerEnterCallback(null) }
                }

                // 키보드를 내릴 때(뒤로가기/삼성 키보드 내리기 버튼) WoW 채팅 입력창도 함께 닫음 (엔터로 전송한 경우 제외)
                LaunchedEffect(imeVisible) {
                    if (wasImeVisible && !imeVisible) {
                        if (!chatClosedExplicitly) {
                            controller.tapKey(com.winlator.xserver.XKeycode.KEY_ESC)
                        }
                        chatClosedExplicitly = false
                    }
                    wasImeVisible = imeVisible
                }

                Row(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .padding(start = 8.dp, end = 8.dp, bottom = 98.dp),
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    portraitAuxOrder.forEach { slot ->
                        var isPressed by remember { mutableStateOf(false) }
                        Box(
                            modifier = Modifier
                                .weight(1f)
                                .height(26.dp)
                                .clip(RoundedCornerShape(4.dp))
                                .background(
                                    if (isPressed) Color(0xFF991B1B) else Color(0xE65C1313),
                                )
                                .border(
                                    width = 1.dp,
                                    color = if (isPressed) Color(0xFFFDE047) else Color(0xCCA88A44),
                                    shape = RoundedCornerShape(4.dp),
                                )
                                .pointerInput(slot.keycode) {
                                    awaitEachGesture {
                                        awaitFirstDown(requireUnconsumed = false)
                                        isPressed = true
                                        controller.setSkillPressed(slot.keycode, true)
                                        try {
                                            while (true) {
                                                val event = awaitPointerEvent()
                                                if (event.changes.none { it.pressed }) break
                                            }
                                        } finally {
                                            isPressed = false
                                            controller.setSkillPressed(slot.keycode, false)
                                        }
                                    }
                                },
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = slot.labelRes?.let { stringResource(it) } ?: slot.label,
                                color = Color(0xFFFCE7A2),
                                fontSize = 11.sp,
                                fontWeight = FontWeight.Bold,
                                maxLines = 1,
                            )
                        }
                    }
                    // 채팅 버튼: 닫혀 있으면 WoW 채팅 항상 열기(NUMPADDIVIDE) + 키보드 올림, 열려 있으면 ESC + 키보드 내림
                    Box(
                        modifier = Modifier
                            .weight(1f)
                            .height(26.dp)
                            .clip(RoundedCornerShape(4.dp))
                            .background(if (imeVisible) Color(0xE60284C7) else Color(0xE61E3A5F))
                            .border(
                                width = 1.dp,
                                color = Color(0xCC38BDF8),
                                shape = RoundedCornerShape(4.dp),
                            )
                            .clickable {
                                if (imeVisible) {
                                    chatClosedExplicitly = true
                                    controller.tapKey(com.winlator.xserver.XKeycode.KEY_ESC)
                                    onHideKeyboard()
                                } else {
                                    chatClosedExplicitly = false
                                    controller.tapKey(com.winlator.xserver.XKeycode.KEY_KP_DIVIDE)
                                    onShowKeyboard()
                                }
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = chatLabel,
                            color = Color(0xFFE0F2FE),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                        )
                    }
                }
            } else {
                DraggableAuxActionBar(
                    config = config,
                    editMode = editMode,
                    onMove = { newEndDp, newBottomDp ->
                        val next = config.copy(
                            auxBarEndDp = newEndDp.coerceIn(8f, 600f),
                            auxBarBottomDp = newBottomDp.coerceIn(8f, 360f),
                        )
                        config = next
                    },
                    onMoveFinished = {
                        GenshinTouchConfigStore.save(context, config)
                    },
                    onAuxChange = { slot, pressed ->
                        controller.setSkillPressed(slot.keycode, pressed)
                    },
                    modifier = Modifier.align(Alignment.BottomEnd),
                )
            }
        }

        // 3. 상단 컴팩트 제어 칩 + 메뉴 / 캘리브레이션 패널
        // 세로 모드: 우측 상단 버프창 바로 아래에 접이식 드랍박스로 배치 (평소엔 1개 소형 칩으로 접혀 있음)
        // 가로 모드: 기존 상단 중앙 칩 그대로 유지
        var portraitControlsExpanded by remember { mutableStateOf(false) }
        Column(
            modifier = if (isPortrait) {
                Modifier
                    .align(Alignment.TopEnd)
                    .padding(top = 46.dp, end = 6.dp)
            } else {
                Modifier
                    .align(Alignment.TopCenter)
                    .padding(top = 8.dp)
            },
            horizontalAlignment = if (isPortrait) Alignment.End else Alignment.CenterHorizontally,
        ) {
            if (isPortrait) {
                val collapsedLabel = when {
                    isPcMode -> "${stringResource(R.string.genshin_touch_pc_mode)} ${if (portraitControlsExpanded) "▴" else "▾"}"
                    dragMode -> "${stringResource(R.string.genshin_touch_drag_mode_on)} ${if (portraitControlsExpanded) "▴" else "▾"}"
                    else -> "⚙ ${if (portraitControlsExpanded) "▴" else "▾"}"
                }
                OverlayChip(
                    text = collapsedLabel,
                    active = isPcMode || dragMode || portraitControlsExpanded,
                    onClick = {
                        portraitControlsExpanded = !portraitControlsExpanded
                        if (!portraitControlsExpanded) menuExpanded = false
                    },
                )
                if (portraitControlsExpanded) {
                    Spacer(modifier = Modifier.height(4.dp))
                    Column(
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                        horizontalAlignment = Alignment.End,
                    ) {
                        if (isPcMode) {
                            OverlayChip(
                                text = stringResource(R.string.genshin_touch_pc_mode),
                                active = true,
                                onClick = {
                                    pcModeOverride = false
                                    portraitControlsExpanded = false
                                },
                            )
                            OverlayChip(
                                text = stringResource(R.string.genshin_touch_addon_settings),
                                active = false,
                                onClick = {
                                    controller.tapKey(com.winlator.xserver.XKeycode.KEY_INSERT)
                                    pendingReloadSyncToken++
                                    portraitControlsExpanded = false
                                },
                            )
                        } else {
                            OverlayChip(
                                text = if (config.enabled) {
                                    stringResource(R.string.genshin_touch_chip_on)
                                } else {
                                    stringResource(R.string.genshin_touch_chip_off)
                                },
                                active = config.enabled,
                                onClick = { menuExpanded = !menuExpanded },
                            )
                            if (config.enabled) {
                                OverlayChip(
                                    text = stringResource(R.string.genshin_touch_addon_settings),
                                    active = false,
                                    onClick = {
                                        controller.tapKey(com.winlator.xserver.XKeycode.KEY_INSERT)
                                        pendingReloadSyncToken++
                                        portraitControlsExpanded = false
                                    },
                                )
                                OverlayChip(
                                    text = if (dragMode) {
                                        stringResource(R.string.genshin_touch_drag_mode_on)
                                    } else {
                                        stringResource(R.string.genshin_touch_drag_mode)
                                    },
                                    active = dragMode,
                                    onClick = {
                                        dragMode = !dragMode
                                        if (!dragMode) pendingReloadSyncToken++
                                        portraitControlsExpanded = false
                                    },
                                )
                                OverlayChip(
                                    text = stringResource(R.string.genshin_touch_rotate_screen),
                                    icon = androidx.compose.material.icons.Icons.Default.ScreenRotation,
                                    active = false,
                                    onClick = {
                                        turnScreen()
                                        portraitControlsExpanded = false
                                    },
                                )
                                if (externalMouseConnected) {
                                    OverlayChip(
                                        text = stringResource(R.string.genshin_touch_pc_mode),
                                        active = false,
                                        onClick = {
                                            pcModeOverride = true
                                            portraitControlsExpanded = false
                                        },
                                    )
                                }
                                if (physicalGamepadConnected) {
                                    OverlayChip(
                                        text = "패드 모드",
                                        active = false,
                                        onClick = {
                                            gamepadModeOverride = true
                                            portraitControlsExpanded = false
                                        },
                                    )
                                }
                            }
                        }
                    }
                }
            } else {
                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (isPcMode) {
                        OverlayChip(
                            text = stringResource(R.string.genshin_touch_pc_mode),
                            active = true,
                            onClick = { pcModeOverride = false },
                        )
                        OverlayChip(
                            text = stringResource(R.string.genshin_touch_addon_settings),
                            active = false,
                            onClick = {
                                controller.tapKey(com.winlator.xserver.XKeycode.KEY_INSERT)
                                pendingReloadSyncToken++
                            },
                        )
                    } else if (isGamepadMode) {
                        OverlayChip(
                            text = "패드 모드",
                            active = true,
                            onClick = { gamepadModeOverride = false },
                        )
                        OverlayChip(
                            text = if (gamepadConfig.enabled) "패드 키 ON" else "패드 키",
                            active = gamepadConfig.enabled,
                            onClick = {
                                gamepadConfig = GamepadMappingStore.load(context)
                                showGamepadMapper = true
                            },
                        )
                        OverlayChip(
                            text = stringResource(R.string.genshin_touch_addon_settings),
                            active = false,
                            onClick = {
                                controller.tapKey(com.winlator.xserver.XKeycode.KEY_INSERT)
                                pendingReloadSyncToken++
                            },
                        )
                    } else {
                        OverlayChip(
                            text = if (config.enabled) {
                                stringResource(R.string.genshin_touch_chip_on)
                            } else {
                                stringResource(R.string.genshin_touch_chip_off)
                            },
                            active = config.enabled,
                            onClick = { menuExpanded = !menuExpanded },
                        )

                        if (config.enabled) {
                            if (physicalGamepadConnected) {
                                OverlayChip(
                                    text = "패드 모드",
                                    active = false,
                                    onClick = {
                                        gamepadModeOverride = true
                                        menuExpanded = false
                                    },
                                )
                            }
                            OverlayChip(
                                text = stringResource(R.string.genshin_touch_addon_settings),
                                active = false,
                                onClick = {
                                    controller.tapKey(com.winlator.xserver.XKeycode.KEY_INSERT)
                                    pendingReloadSyncToken++
                                },
                            )
                            OverlayChip(
                                text = if (dragMode) {
                                    stringResource(R.string.genshin_touch_drag_mode_on)
                                } else {
                                    stringResource(R.string.genshin_touch_drag_mode)
                                },
                                active = dragMode,
                                onClick = {
                                    dragMode = !dragMode
                                    if (!dragMode) {
                                        pendingReloadSyncToken++
                                    }
                                },
                            )
                            OverlayChip(
                                text = stringResource(R.string.genshin_touch_rotate_screen),
                                icon = androidx.compose.material.icons.Icons.Default.ScreenRotation,
                                active = false,
                                onClick = { turnScreen() },
                            )
                            if (externalMouseConnected) {
                                OverlayChip(
                                    text = stringResource(R.string.genshin_touch_pc_mode),
                                    active = false,
                                    onClick = { pcModeOverride = true },
                                )
                            }
                        }
                    }

                    if (menuExpanded) {
                    OverlayChip(
                        text = if (config.enabled) {
                            stringResource(R.string.genshin_touch_disable)
                        } else {
                            stringResource(R.string.genshin_touch_enable)
                        },
                        active = false,
                        onClick = {
                            val next = config.copy(enabled = !config.enabled)
                            config = next
                            GenshinTouchConfigStore.save(context, next)
                            if (!next.enabled) {
                                PluviaApp.inputControlsView?.visibility = View.VISIBLE
                            }
                        },
                    )
                    if (config.enabled) {
                        OverlayChip(
                            text = if (editMode) {
                                stringResource(R.string.genshin_touch_edit_done)
                            } else {
                                stringResource(R.string.genshin_touch_edit)
                            },
                            active = editMode,
                            onClick = {
                                editMode = !editMode
                                if (!editMode) {
                                    GenshinTouchConfigStore.save(context, config)
                                }
                            },
                        )
                        OverlayChip(
                            text = stringResource(R.string.genshin_touch_sync),
                            active = false,
                            onClick = {
                                syncNow(force = true)
                                menuExpanded = false
                            },
                        )
                        OverlayChip(
                            text = if (config.floatingJoystick) "스틱: 플로팅" else "스틱: 고정형",
                            active = config.floatingJoystick,
                            onClick = {
                                controller.releaseJoystick()
                                val next = config.copy(
                                    floatingJoystick = !config.floatingJoystick,
                                    joystickMode = JoystickInputMode.ANALOG_GAMEPAD,
                                )
                                config = next
                                GenshinTouchConfigStore.save(context, next)
                            },
                        )
                        OverlayChip(
                            text = if (gamepadConfig.enabled) "패드 키 ON" else "패드 키",
                            active = gamepadConfig.enabled,
                            onClick = {
                                gamepadConfig = GamepadMappingStore.load(context)
                                showGamepadMapper = true
                                menuExpanded = false
                            },
                        )
                        OverlayChip(
                            text = if (isPortrait) {
                                stringResource(R.string.genshin_touch_orientation_landscape)
                            } else {
                                stringResource(R.string.genshin_touch_orientation_portrait)
                            },
                            active = isPortrait,
                            onClick = {
                                turnScreen()
                                menuExpanded = false
                            },
                        )
                    }
                }
                }
            }

            if (isPortrait && portraitControlsExpanded && menuExpanded) {
                Spacer(modifier = Modifier.height(4.dp))
                Column(
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                    horizontalAlignment = Alignment.End,
                ) {
                    OverlayChip(
                        text = if (config.enabled) {
                            stringResource(R.string.genshin_touch_disable)
                        } else {
                            stringResource(R.string.genshin_touch_enable)
                        },
                        active = false,
                        onClick = {
                            val next = config.copy(enabled = !config.enabled)
                            config = next
                            GenshinTouchConfigStore.save(context, next)
                            if (!next.enabled) {
                                PluviaApp.inputControlsView?.visibility = View.VISIBLE
                            }
                        },
                    )
                    if (config.enabled) {
                        OverlayChip(
                            text = if (editMode) {
                                stringResource(R.string.genshin_touch_edit_done)
                            } else {
                                stringResource(R.string.genshin_touch_edit)
                            },
                            active = editMode,
                            onClick = {
                                editMode = !editMode
                                if (!editMode) GenshinTouchConfigStore.save(context, config)
                            },
                        )
                        OverlayChip(
                            text = stringResource(R.string.genshin_touch_sync),
                            active = false,
                            onClick = {
                                syncNow(force = true)
                                menuExpanded = false
                                portraitControlsExpanded = false
                            },
                        )
                        OverlayChip(
                            text = stringResource(R.string.genshin_touch_orientation_landscape),
                            active = true,
                            onClick = {
                                holdScreen(false)
                                menuExpanded = false
                                portraitControlsExpanded = false
                            },
                        )
                    }
                }
            }

            if (editMode && config.enabled) {
                Spacer(modifier = Modifier.height(6.dp))
                CalibrationPanel(
                    config = config,
                    onConfigChange = { config = it },
                    onSave = {
                        GenshinTouchConfigStore.save(context, config)
                        editMode = false
                        menuExpanded = false
                    },
                    onReset = {
                        val reset = GenshinTouchConfig(
                            enabled = true,
                            joystickMode = config.joystickMode,
                        )
                        config = reset
                        GenshinTouchConfigStore.save(context, reset)
                    },
                )
            }
        }

        if (showGamepadMapper) {
            GamepadMappingDialog(
                config = gamepadConfig,
                onUpdate = { updated ->
                    gamepadConfig = updated
                    GamepadMappingStore.save(context, updated)
                },
                onDismiss = { showGamepadMapper = false },
            )
        }
    }
}

@Composable
private fun CameraTouchLayer(
    sensitivity: Float,
    forceLeftDrag: Boolean,
    controller: GenshinTouchController,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    val dragSlopPx = with(density) { 10.dp.toPx() }
    val doubleTapSlopPx = with(density) { 48.dp.toPx() }
    val pinchStepPx = with(density) { 28.dp.toPx() }
    var lastTapTimeMs by remember { mutableStateOf(0L) }
    var lastTapPos by remember { mutableStateOf(Offset.Zero) }

    Box(
        modifier = modifier.pointerInput(sensitivity, forceLeftDrag, dragSlopPx) {
            awaitEachGesture {
                val firstDown = awaitFirstDown(requireUnconsumed = true)
                firstDown.consume()
                val viewW = size.width.toFloat()
                val viewH = size.height.toFloat()

                val startPos = firstDown.position
                var lastPos = startPos
                var dragging = false
                var leftDragging = false
                var pinching = false
                var hadPinch = false
                var lastPinchDist = 0f
                var pinchAccum = 0f

                try {
                    while (true) {
                        val event = awaitPointerEvent()
                        val primary = event.changes.firstOrNull { it.id == firstDown.id }
                        // 조이스틱이나 스킬 버튼이 이미 소비한 포인터는 무시해야 이동 중 카메라 회전이 핀치로 오인되지 않는다.
                        val otherCameraPointers = event.changes.filter {
                            it.pressed && it.id != firstDown.id && !it.isConsumed
                        }
                        if ((primary == null || !primary.pressed) && otherCameraPointers.isEmpty()) {
                            primary?.consume()
                            break
                        }

                        // 두 손가락 핀치: 오직 줌 인/아웃만 처리
                        if (primary != null && primary.pressed && otherCameraPointers.isNotEmpty()) {
                            if (dragging) {
                                controller.endCameraDrag()
                                dragging = false
                            }
                            if (leftDragging) {
                                controller.endLeftDrag()
                                leftDragging = false
                            }
                            hadPinch = true
                            val p0 = primary.position
                            val p1 = otherCameraPointers[0].position
                            val dist = hypot((p1.x - p0.x).toDouble(), (p1.y - p0.y).toDouble()).toFloat()
                            if (!pinching) {
                                pinching = true
                                lastPinchDist = dist
                                pinchAccum = 0f
                            } else {
                                pinchAccum += (dist - lastPinchDist)
                                lastPinchDist = dist
                                while (pinchAccum >= pinchStepPx) {
                                    controller.injectZoomScroll(zoomIn = true)
                                    pinchAccum -= pinchStepPx
                                }
                                while (pinchAccum <= -pinchStepPx) {
                                    controller.injectZoomScroll(zoomIn = false)
                                    pinchAccum += pinchStepPx
                                }
                            }
                            primary.consume()
                            otherCameraPointers.forEach { it.consume() }
                            continue
                        }

                        val change = primary ?: break
                        if (!change.pressed) {
                            change.consume()
                            break
                        }
                        if (pinching) {
                            pinching = false
                            lastPos = change.position
                            change.consume()
                            continue
                        }
                        if (hadPinch) {
                            lastPos = change.position
                            change.consume()
                            continue
                        }

                        val pos = change.position
                        if (leftDragging) {
                            controller.moveLeftDrag(pos.x, pos.y, viewW, viewH)
                            lastPos = pos
                            change.consume()
                            continue
                        }

                        if (!dragging) {
                            val moved = hypot((pos.x - startPos.x).toDouble(), (pos.y - startPos.y).toDouble()).toFloat()
                            if (moved >= dragSlopPx) {
                                if (forceLeftDrag) {
                                    leftDragging = true
                                    controller.beginLeftDrag(startPos.x, startPos.y, viewW, viewH)
                                    controller.moveLeftDrag(pos.x, pos.y, viewW, viewH)
                                } else {
                                    dragging = true
                                    controller.beginCameraDrag(startPos.x, startPos.y, viewW, viewH)
                                    controller.moveCameraDelta(pos.x - lastPos.x, pos.y - lastPos.y, sensitivity)
                                }
                            }
                        } else {
                            controller.moveCameraDelta(pos.x - lastPos.x, pos.y - lastPos.y, sensitivity)
                        }
                        lastPos = pos
                        change.consume()
                    }
                } finally {
                    if (dragging) {
                        controller.endCameraDrag()
                    }
                    if (leftDragging) {
                        controller.endLeftDrag()
                    }
                }

                // 드래그·핀치가 아닌 짧은 탭: 320ms 내 더블탭이면 우클릭(아이템/루팅/NPC), 단일 탭이면 좌클릭
                if (!dragging && !leftDragging && !hadPinch) {
                    val now = android.os.SystemClock.uptimeMillis()
                    val tapDist = hypot((startPos.x - lastTapPos.x).toDouble(), (startPos.y - lastTapPos.y).toDouble()).toFloat()
                    if (now - lastTapTimeMs <= 320L && tapDist <= doubleTapSlopPx) {
                        lastTapTimeMs = 0L
                        controller.injectRightTap(startPos.x, startPos.y, viewW, viewH)
                    } else {
                        lastTapTimeMs = now
                        lastTapPos = startPos
                        controller.injectLeftTap(startPos.x, startPos.y, viewW, viewH)
                    }
                }
            }
        },
    )
}

@Composable
private fun FloatingVirtualJoystickZone(
    config: GenshinTouchConfig,
    isPortraitScreen: Boolean,
    rootWidthPx: Float,
    rootHeightPx: Float,
    resumeToken: Int,
    controller: GenshinTouchController,
    onMove: (Float, Float) -> Unit,
    onRelease: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    val sizePx = with(density) { config.joySizeDp.dp.toPx() }
    val outerRadius = sizePx / 2f - 4f
    val maxRadius = sizePx * 0.38f
    val dragSlopPx = with(density) { 8.dp.toPx() }
    val doubleTapSlopPx = with(density) { 36.dp.toPx() }
    val restStartPx = with(density) { (if (isPortraitScreen) 18f else config.joyMarginStartDp).dp.toPx() }
    val restBottomPx = with(density) {
        (if (isPortraitScreen) maxOf(config.joyMarginBottomDp, 158f) else config.joyMarginBottomDp).dp.toPx()
    }

    var active by remember { mutableStateOf(false) }
    var anchorX by remember { mutableFloatStateOf(0f) }
    var anchorY by remember { mutableFloatStateOf(0f) }
    var knobOffsetX by remember { mutableFloatStateOf(0f) }
    var knobOffsetY by remember { mutableFloatStateOf(0f) }
    var lastTapTimeMs by remember { mutableLongStateOf(0L) }
    var lastTapPos by remember { mutableStateOf(Offset.Zero) }

    LaunchedEffect(resumeToken) {
        active = false
        knobOffsetX = 0f
        knobOffsetY = 0f
    }

    Box(
        modifier = modifier
            .pointerInput(config.joySizeDp, config.joyDeadzone, rootWidthPx, rootHeightPx, resumeToken) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    down.consume()
                    val startPos = down.position
                    val zoneW = size.width.toFloat().coerceAtLeast(1f)
                    val zoneH = size.height.toFloat().coerceAtLeast(1f)
                    val cx = startPos.x.coerceIn(outerRadius, (zoneW - outerRadius).coerceAtLeast(outerRadius))
                    val cy = startPos.y.coerceIn(outerRadius, (zoneH - outerRadius).coerceAtLeast(outerRadius))
                    var activated = false

                    fun dispatch(pos: Offset) {
                        val dx = pos.x - cx
                        val dy = pos.y - cy
                        val dist = hypot(dx.toDouble(), dy.toDouble()).toFloat()
                        val clamped = if (dist > maxRadius && dist > 0f) maxRadius / dist else 1f
                        knobOffsetX = dx * clamped
                        knobOffsetY = dy * clamped
                        val nx = (knobOffsetX / maxRadius).coerceIn(-1f, 1f)
                        val ny = (knobOffsetY / maxRadius).coerceIn(-1f, 1f)
                        onMove(nx, ny)
                    }

                    try {
                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) {
                                change.consume()
                                break
                            }
                            val pos = change.position
                            if (!activated) {
                                val moved = hypot((pos.x - startPos.x).toDouble(), (pos.y - startPos.y).toDouble()).toFloat()
                                if (moved >= dragSlopPx) {
                                    activated = true
                                    active = true
                                    anchorX = cx
                                    anchorY = cy
                                    dispatch(pos)
                                }
                            } else {
                                dispatch(pos)
                            }
                            change.consume()
                        }
                    } finally {
                        if (activated) {
                            active = false
                            knobOffsetX = 0f
                            knobOffsetY = 0f
                            onRelease()
                        }
                    }

                    // 짧은 탭은 인게임 클릭(좌클릭 / 320ms 내 더블탭 우클릭)으로 그대로 전달
                    if (!activated && rootWidthPx > 0f && rootHeightPx > 0f) {
                        val screenX = startPos.x
                        val screenY = (rootHeightPx - zoneH) + startPos.y
                        val now = android.os.SystemClock.uptimeMillis()
                        val tapDist = hypot((screenX - lastTapPos.x).toDouble(), (screenY - lastTapPos.y).toDouble()).toFloat()
                        if (now - lastTapTimeMs <= 320L && tapDist <= doubleTapSlopPx) {
                            lastTapTimeMs = 0L
                            controller.injectRightTap(screenX, screenY, rootWidthPx, rootHeightPx)
                        } else {
                            lastTapTimeMs = now
                            lastTapPos = Offset(screenX, screenY)
                            controller.injectLeftTap(screenX, screenY, rootWidthPx, rootHeightPx)
                        }
                    }
                }
            },
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val restCenter = Offset(
                x = (restStartPx + sizePx / 2f).coerceIn(outerRadius, (size.width - outerRadius).coerceAtLeast(outerRadius)),
                y = (size.height - restBottomPx - sizePx / 2f).coerceIn(outerRadius, (size.height - outerRadius).coerceAtLeast(outerRadius)),
            )
            val center = if (active) Offset(anchorX, anchorY) else restCenter
            val baseAlpha = if (active) config.joyAlpha.coerceAtLeast(0.45f) else (config.joyAlpha * 0.45f)

            drawCircle(
                color = Color.Black.copy(alpha = baseAlpha * 0.45f),
                radius = outerRadius,
                center = center,
            )
            drawCircle(
                color = Color.White.copy(alpha = baseAlpha),
                radius = outerRadius,
                center = center,
                style = Stroke(width = 2f),
            )
            drawCircle(
                color = if (active) {
                    Color(0xFF38BDF8).copy(alpha = 0.85f)
                } else {
                    Color.White.copy(alpha = baseAlpha)
                },
                radius = outerRadius * 0.38f,
                center = Offset(center.x + knobOffsetX, center.y + knobOffsetY),
            )
        }
    }
}

@Composable
private fun VirtualJoystickPad(
    config: GenshinTouchConfig,
    editMode: Boolean,
    resumeToken: Int,
    onMove: (Float, Float) -> Unit,
    onRelease: () -> Unit,
    onDragPosition: (Float, Float) -> Unit,
    onDragPositionEnd: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    val sizePx = with(density) { config.joySizeDp.dp.toPx() }
    val maxRadius = sizePx * 0.38f

    var knobOffsetX by remember { mutableFloatStateOf(0f) }
    var knobOffsetY by remember { mutableFloatStateOf(0f) }
    var active by remember { mutableStateOf(false) }
    var curStartDp by remember(config.joyMarginStartDp) { mutableFloatStateOf(config.joyMarginStartDp) }
    var curBottomDp by remember(config.joyMarginBottomDp) { mutableFloatStateOf(config.joyMarginBottomDp) }

    LaunchedEffect(resumeToken) {
        active = false
        knobOffsetX = 0f
        knobOffsetY = 0f
    }

    Box(
        modifier = modifier
            .size(config.joySizeDp.dp)
            .pointerInput(config.joySizeDp, config.joyDeadzone, config.joystickMode, editMode, resumeToken) {
                if (editMode) {
                    detectDragGestures(
                        onDragEnd = { onDragPositionEnd() },
                        onDragCancel = { onDragPositionEnd() },
                    ) { change, dragAmount ->
                        change.consume()
                        val dxDp = with(density) { dragAmount.x.toDp().value }
                        val dyDp = with(density) { dragAmount.y.toDp().value }
                        curStartDp = (curStartDp + dxDp).coerceIn(4f, 320f)
                        curBottomDp = (curBottomDp - dyDp).coerceIn(4f, 220f)
                        onDragPosition(curStartDp, curBottomDp)
                    }
                } else {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        down.consume()
                        val centerX = size.width / 2f
                        val centerY = size.height / 2f
                        active = true

                        fun dispatch(pos: Offset) {
                            val dx = pos.x - centerX
                            val dy = pos.y - centerY
                            val dist = hypot(dx.toDouble(), dy.toDouble()).toFloat()
                            val clamped = if (dist > maxRadius && dist > 0f) maxRadius / dist else 1f
                            knobOffsetX = dx * clamped
                            knobOffsetY = dy * clamped
                            val nx = (knobOffsetX / maxRadius).coerceIn(-1f, 1f)
                            val ny = (knobOffsetY / maxRadius).coerceIn(-1f, 1f)
                            onMove(nx, ny)
                        }

                        try {
                            dispatch(down.position)

                            while (true) {
                                val event = awaitPointerEvent()
                                val change = event.changes.firstOrNull { it.id == down.id } ?: break
                                if (!change.pressed) {
                                    change.consume()
                                    break
                                }
                                change.consume()
                                dispatch(change.position)
                            }
                        } finally {
                            active = false
                            knobOffsetX = 0f
                            knobOffsetY = 0f
                            onRelease()
                        }
                    }
                }
            },
    ) {
        Canvas(modifier = Modifier.fillMaxSize()) {
            val baseAlpha = if (editMode) 0.72f else config.joyAlpha
            val center = Offset(size.width / 2f, size.height / 2f)
            val outerRadius = size.minDimension / 2f - 4f

            drawCircle(
                color = Color.Black.copy(alpha = baseAlpha * 0.45f),
                radius = outerRadius,
                center = center,
            )
            drawCircle(
                color = if (editMode) {
                    Color(0xFF38BDF8).copy(alpha = 0.9f)
                } else {
                    Color.White.copy(alpha = baseAlpha)
                },
                radius = outerRadius,
                center = center,
                style = Stroke(width = if (editMode) 3f else 2f),
            )
            drawCircle(
                color = if (active) {
                    Color(0xFF38BDF8).copy(alpha = 0.85f)
                } else {
                    Color.White.copy(alpha = baseAlpha)
                },
                radius = outerRadius * 0.38f,
                center = Offset(center.x + knobOffsetX, center.y + knobOffsetY),
            )
        }
    }
}

@Composable
private fun RadialSkillCluster(
    config: GenshinTouchConfig,
    editMode: Boolean,
    onSkillChange: (RadialSkillSlot, Boolean) -> Unit,
    onSlotDragged: (String, Float, Float) -> Unit,
    onSlotDragEnd: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    val slots = remember(config.mainButtonDiameterDp, config.subButtonDiameterDp, config.extraSlotCount) {
        config.buildSkillSlots()
    }

    // 각 스킬 버튼이 개별 자유 드래그될 수 있도록 전체 화면 기준 BottomEnd 정렬 Box 사용
    // (Box 자체에는 pointerInput이 없으므로 빈 영역 터치는 100% 게임으로 통과)
    Box(
        modifier = modifier.fillMaxSize(),
        contentAlignment = Alignment.BottomEnd,
    ) {
        slots.forEach { slot ->
            val diameterDp = if (slot.isMain) config.mainButtonDiameterDp else config.subButtonDiameterDp
            val btnRadiusPx = with(density) { (diameterDp / 2f).dp.toPx() }
            val posDp = config.resolveSlotOffsetDp(slot)

            var curEndDp by remember(slot.id, posDp.endDp) { mutableFloatStateOf(posDp.endDp) }
            var curBottomDp by remember(slot.id, posDp.bottomDp) { mutableFloatStateOf(posDp.bottomDp) }

            val centerX = with(density) { -curEndDp.dp.toPx() }
            val centerY = with(density) { -curBottomDp.dp.toPx() }
            val offsetX = (centerX + btnRadiusPx).roundToInt()
            val offsetY = (centerY + btnRadiusPx).roundToInt()

            RadialSkillButton(
                slot = slot,
                diameterDp = diameterDp,
                editMode = editMode,
                touchFeedbackAlpha = config.touchFeedbackAlpha,
                onPressChanged = { pressed -> onSkillChange(slot, pressed) },
                onDragDeltaDp = { dxDp, dyDp ->
                    curEndDp = (curEndDp - dxDp).coerceIn(12f, 700f)
                    curBottomDp = (curBottomDp - dyDp).coerceIn(12f, 400f)
                    onSlotDragged(slot.id, curEndDp, curBottomDp)
                },
                onDragEnd = onSlotDragEnd,
                modifier = Modifier.offset { IntOffset(offsetX, offsetY) },
            )
        }
    }
}

@Composable
private fun DraggableAuxActionBar(
    config: GenshinTouchConfig,
    editMode: Boolean,
    onMove: (Float, Float) -> Unit,
    onMoveFinished: () -> Unit,
    onAuxChange: (RadialSkillSlot, Boolean) -> Unit,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    val auxSlots = remember(config) { config.buildAuxSlots() }
    var currentEndDp by remember(config.auxBarEndDp) { mutableFloatStateOf(config.auxBarEndDp) }
    var currentBottomDp by remember(config.auxBarBottomDp) { mutableFloatStateOf(config.auxBarBottomDp) }

    val offsetX = with(density) { -currentEndDp.dp.toPx().roundToInt() }
    val offsetY = with(density) { -currentBottomDp.dp.toPx().roundToInt() }

    Row(
        modifier = modifier
            .offset { IntOffset(offsetX, offsetY) }
            .clip(RoundedCornerShape(24.dp))
            .background(
                if (editMode) Color(0x881E293B) else Color(0x330F172A),
            )
            .border(
                width = 1.dp,
                color = if (editMode) Color(0xFF7DD3FC) else Color(0x33FFFFFF),
                shape = RoundedCornerShape(24.dp),
            )
            .padding(horizontal = 6.dp, vertical = 4.dp),
        horizontalArrangement = Arrangement.spacedBy(6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // 드래그 핸들 (평소에도 잡아 끌어서 위치 이동 가능)
        Box(
            modifier = Modifier
                .size(width = 20.dp, height = 74.dp)
                .clip(RoundedCornerShape(10.dp))
                .background(if (editMode) Color(0xAA38BDF8) else Color(0x33FFFFFF))
                .pointerInput(Unit) {
                    detectDragGestures(
                        onDragEnd = { onMoveFinished() },
                        onDragCancel = { onMoveFinished() },
                    ) { change, dragAmount ->
                        change.consume()
                        val dxDp = with(density) { dragAmount.x.toDp().value }
                        val dyDp = with(density) { dragAmount.y.toDp().value }
                        currentEndDp = (currentEndDp - dxDp).coerceIn(8f, 600f)
                        currentBottomDp = (currentBottomDp - dyDp).coerceIn(8f, 360f)
                        onMove(currentEndDp, currentBottomDp)
                    }
                },
            contentAlignment = Alignment.Center,
        ) {
            Text(
                text = "⋮",
                color = Color.White.copy(alpha = 0.85f),
                fontSize = 14.sp,
                fontWeight = FontWeight.Bold,
            )
        }

        Column(
            verticalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            auxSlots.chunked(3).forEach { rowSlots ->
                Row(
                    horizontalArrangement = Arrangement.spacedBy(5.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    rowSlots.forEach { slot ->
                        RadialSkillButton(
                            slot = slot,
                            diameterDp = 40f,
                            editMode = editMode,
                            touchFeedbackAlpha = config.touchFeedbackAlpha,
                            onPressChanged = { pressed -> onAuxChange(slot, pressed) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun RadialSkillButton(
    slot: RadialSkillSlot,
    diameterDp: Float,
    editMode: Boolean,
    touchFeedbackAlpha: Float,
    onPressChanged: (Boolean) -> Unit,
    onDragDeltaDp: ((Float, Float) -> Unit)? = null,
    onDragEnd: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val density = LocalDensity.current
    var pressed by remember { mutableStateOf(false) }

    val fillColor = when {
        editMode && slot.isMain -> Color(0xFFF59E0B).copy(alpha = 0.35f)
        editMode && slot.isAux -> Color(0xFFA78BFA).copy(alpha = 0.38f)
        editMode -> Color(0xFF38BDF8).copy(alpha = 0.32f)
        pressed -> Color.White.copy(alpha = (touchFeedbackAlpha + 0.14f).coerceAtMost(0.45f))
        slot.isAux -> Color(0xFF0F172A).copy(alpha = 0.42f)
        else -> Color.Transparent
    }
    val borderColor = when {
        editMode && slot.isMain -> Color(0xFFFBBF24)
        editMode && slot.isAux -> Color(0xFFC4B5FD)
        editMode -> Color(0xFF7DD3FC)
        pressed -> Color.White.copy(alpha = 0.65f)
        slot.isAux -> Color.White.copy(alpha = 0.38f)
        else -> Color.Transparent
    }

    Box(
        modifier = modifier
            .size(diameterDp.dp)
            .clip(CircleShape)
            .background(fillColor)
            .then(
                if (borderColor != Color.Transparent) {
                    Modifier.border(width = if (editMode) 2.dp else 1.dp, color = borderColor, shape = CircleShape)
                } else {
                    Modifier
                },
            )
            .pointerInput(slot.id, editMode) {
                if (editMode && onDragDeltaDp != null) {
                    detectDragGestures(
                        onDragEnd = { onDragEnd?.invoke() },
                        onDragCancel = { onDragEnd?.invoke() },
                    ) { change, dragAmount ->
                        change.consume()
                        val dxDp = with(density) { dragAmount.x.toDp().value }
                        val dyDp = with(density) { dragAmount.y.toDp().value }
                        onDragDeltaDp(dxDp, dyDp)
                    }
                } else {
                    awaitEachGesture {
                        val down = awaitFirstDown(requireUnconsumed = false)
                        down.consume()
                        pressed = true
                        onPressChanged(true)

                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) {
                                change.consume()
                                break
                            }
                        }

                        pressed = false
                        onPressChanged(false)
                    }
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        if (editMode || slot.isAux) {
            val displayLabel = slot.labelRes?.let { stringResource(it) } ?: slot.label
            Text(
                text = displayLabel,
                color = if (editMode) Color.White else Color.White.copy(alpha = 0.85f),
                fontSize = if (slot.isMain) 14.sp else 11.sp,
                fontWeight = FontWeight.Bold,
            )
        }
    }
}

@Composable
private fun OverlayChip(
    text: String,
    active: Boolean,
    onClick: () -> Unit,
    icon: androidx.compose.ui.graphics.vector.ImageVector? = null,
) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(14.dp))
            .background(
                if (active) Color(0xCC0284C7) else Color(0x990F172A),
            )
            .border(
                width = 1.dp,
                color = if (active) Color(0xFF7DD3FC) else Color(0x66FFFFFF),
                shape = RoundedCornerShape(14.dp),
            )
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 5.dp),
    ) {
        if (icon != null) {
            androidx.compose.material3.Icon(
                imageVector = icon,
                contentDescription = text,
                tint = Color.White,
                modifier = Modifier.size(15.dp),
            )
        } else {
            Text(
                text = text,
                color = Color.White,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
            )
        }
    }
}

@Composable
private fun CalibrationPanel(
    config: GenshinTouchConfig,
    onConfigChange: (GenshinTouchConfig) -> Unit,
    onSave: () -> Unit,
    onReset: () -> Unit,
) {
    Column(
        modifier = Modifier
            .width(290.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(Color(0xD90F172A))
            .border(1.dp, Color(0x557DD3FC), RoundedCornerShape(12.dp))
            .padding(horizontal = 12.dp, vertical = 10.dp)
            .verticalScroll(rememberScrollState()),
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(
            text = stringResource(R.string.genshin_touch_cal_title),
            color = Color(0xFF7DD3FC),
            fontSize = 12.sp,
            fontWeight = FontWeight.Bold,
        )

        CalibrationSlider(
            label = stringResource(R.string.genshin_touch_cal_joy_size, config.joySizeDp.roundToInt()),
            value = config.joySizeDp,
            range = 60f..260f,
            step = 8f,
            onChange = { onConfigChange(config.copy(joySizeDp = it)) },
        )
        CalibrationSlider(
            label = stringResource(R.string.genshin_touch_cal_main_size, config.mainButtonDiameterDp.roundToInt()),
            value = config.mainButtonDiameterDp,
            range = 48f..110f,
            step = 4f,
            onChange = { onConfigChange(config.copy(mainButtonDiameterDp = it)) },
        )
        CalibrationSlider(
            label = stringResource(R.string.genshin_touch_cal_sub_size, config.subButtonDiameterDp.roundToInt()),
            value = config.subButtonDiameterDp,
            range = 36f..84f,
            step = 4f,
            onChange = { onConfigChange(config.copy(subButtonDiameterDp = it)) },
        )
        CalibrationSlider(
            label = stringResource(R.string.genshin_touch_cal_cam_sens, config.cameraSensitivity),
            value = config.cameraSensitivity,
            range = 0.4f..3.0f,
            step = 0.1f,
            onChange = { onConfigChange(config.copy(cameraSensitivity = it)) },
        )

        Spacer(modifier = Modifier.height(4.dp))
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
        ) {
            OverlayChip(
                text = stringResource(R.string.genshin_touch_cal_reset),
                active = false,
                onClick = onReset,
            )
            OverlayChip(
                text = stringResource(R.string.genshin_touch_cal_save),
                active = true,
                onClick = onSave,
            )
        }
    }
}

@Composable
private fun CalibrationSlider(
    label: String,
    value: Float,
    range: ClosedFloatingPointRange<Float>,
    step: Float = 4f,
    onChange: (Float) -> Unit,
) {
    Column {
        Row(
            modifier = Modifier.fillMaxWidth(),
            horizontalArrangement = Arrangement.SpaceBetween,
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = label,
                color = Color.White,
                fontSize = 11.sp,
            )
            Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                OverlayChip(
                    text = "-",
                    active = false,
                    onClick = { onChange((value - step).coerceIn(range.start, range.endInclusive)) },
                )
                OverlayChip(
                    text = "+",
                    active = false,
                    onClick = { onChange((value + step).coerceIn(range.start, range.endInclusive)) },
                )
            }
        }
        Slider(
            value = value,
            onValueChange = onChange,
            valueRange = range,
            modifier = Modifier.height(24.dp),
            colors = SliderDefaults.colors(
                thumbColor = Color(0xFF38BDF8),
                activeTrackColor = Color(0xFF38BDF8),
                inactiveTrackColor = Color(0x44FFFFFF),
            ),
        )
    }
}
