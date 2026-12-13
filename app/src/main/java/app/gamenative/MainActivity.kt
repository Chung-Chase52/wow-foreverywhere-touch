package app.gamenative

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.Intent
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.graphics.Color.TRANSPARENT
import android.hardware.input.InputManager
import android.os.Build
import android.os.Bundle
import android.view.KeyEvent
import android.view.MotionEvent
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.lifecycle.lifecycleScope
import kotlinx.coroutines.launch
import app.gamenative.BuildConfig
import app.gamenative.PrefManager
import app.gamenative.events.AndroidEvent
import app.gamenative.ui.PluviaMain
import app.gamenative.ui.enums.Orientation
import app.gamenative.ui.util.LocalSnackbarHostController
import app.gamenative.ui.util.SnackbarHostController
import app.gamenative.utils.LocaleHelper
import app.gamenative.ui.util.SnackbarManager
import app.gamenative.wow.ui.BackPressGuard
import com.winlator.core.AppUtils
import com.winlator.inputcontrols.ControllerManager
import dagger.hilt.android.AndroidEntryPoint
import java.util.EnumSet
import timber.log.Timber

@AndroidEntryPoint
class MainActivity : ComponentActivity() {

    private val onSetSystemUi: (AndroidEvent.SetSystemUIVisibility) -> Unit = {
        desiredSystemUiVisible = it.visible
        applyImmersiveMode()
    }

    private val onSetAllowedOrientation: (AndroidEvent.SetAllowedOrientation) -> Unit = {
        setOrientationTo(it.orientations)
    }

    private val onEndProcess: (AndroidEvent.EndProcess) -> Unit = {
        finishAndRemoveTask()
    }

    private var controllerInputManager: InputManager? = null
    private val controllerDeviceListener = object : InputManager.InputDeviceListener {
        override fun onInputDeviceAdded(deviceId: Int) {
            ControllerManager.getInstance().onDeviceConnected(deviceId)
        }

        override fun onInputDeviceRemoved(deviceId: Int) {
            ControllerManager.getInstance().onDeviceDisconnected(deviceId)
        }

        override fun onInputDeviceChanged(deviceId: Int) {
            ControllerManager.getInstance().onDeviceConnected(deviceId)
        }
    }

    private var desiredSystemUiVisible: Boolean = false

    override fun attachBaseContext(newBase: Context) {
        // Initialize PrefManager to read language setting
        PrefManager.init(newBase)

        // Apply the saved language preference before creating the activity
        val languageCode = PrefManager.appLanguage
        val context = LocaleHelper.applyLanguage(newBase, languageCode)
        super.attachBaseContext(context)
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        // Full immersive mode - transparent system bars for console-like experience
        enableEdgeToEdge(
            statusBarStyle = SystemBarStyle.dark(TRANSPARENT),
            navigationBarStyle = SystemBarStyle.dark(TRANSPARENT),
        )
        super.onCreate(savedInstanceState)

        // stale keepAlive from a prior crash/swipe — no container is actually running
        if (PluviaApp.keepAlive && PluviaApp.xEnvironment == null) {
            Timber.w("onCreate: clearing stale keepAlive — no container running")
            PluviaApp.shutdownEnvironment()
        }

        // Apply immersive mode based on user preference
        applyImmersiveMode()

        // Initialize the controller management system
        ControllerManager.getInstance().init(applicationContext)
        controllerInputManager = getSystemService(Context.INPUT_SERVICE) as InputManager
        controllerInputManager?.registerInputDeviceListener(controllerDeviceListener, null)
        AppUtils.keepScreenOn(this)

        PluviaApp.events.on<AndroidEvent.SetSystemUIVisibility, Unit>(onSetSystemUi)
        PluviaApp.events.on<AndroidEvent.SetAllowedOrientation, Unit>(onSetAllowedOrientation)
        PluviaApp.events.on<AndroidEvent.EndProcess, Unit>(onEndProcess)

        setContent {
            val snackbarController = remember { SnackbarHostController() }
            CompositionLocalProvider(
                LocalSnackbarHostController provides snackbarController,
            ) {
                PluviaMain()
            }
        }
    }
    // Home while the game runs shows it in picture-in-picture.
    override fun onUserLeaveHint() {
        super.onUserLeaveHint()
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        if (PluviaApp.xEnvironment == null || isInPictureInPictureMode) return
        val crop = PluviaApp.xServerView?.getxServer()?.viewCrop
        val ratio = if (crop != null && crop[2] > 0 && crop[3] > 0) crop[2].toFloat() / crop[3] else 16f / 9f
        val aspect = when {
            ratio > 2.39f -> android.util.Rational(239, 100)
            ratio < 1f / 2.39f -> android.util.Rational(100, 239)
            else -> android.util.Rational((ratio * 1000).toInt(), 1000)
        }
        runCatching {
            enterPictureInPictureMode(android.app.PictureInPictureParams.Builder().setAspectRatio(aspect).build())
        }.onFailure { Timber.w(it, "Couldn't enter picture-in-picture") }
    }

    // Closing the picture-in-picture window ends the game.
    override fun onPictureInPictureModeChanged(isInPictureInPictureMode: Boolean, newConfig: Configuration) {
        super.onPictureInPictureModeChanged(isInPictureInPictureMode, newConfig)
        app.gamenative.wow.PipState.active = isInPictureInPictureMode
        if (!isInPictureInPictureMode && lifecycle.currentState == androidx.lifecycle.Lifecycle.State.CREATED) {
            Timber.i("Picture-in-picture closed: ending the game")
            finishAndRemoveTask()
            return
        }
        if (!isInPictureInPictureMode) {
            val rendererView = PluviaApp.xServerView ?: return
            val androidView = rendererView as? android.view.View ?: return
            val refresh = Runnable {
                if (app.gamenative.wow.PipState.active) return@Runnable
                androidView.requestLayout()
                val w = androidView.width
                val h = androidView.height
                if (w > 0 && h > 0) {
                    val renderer = rendererView.renderer
                    if (renderer is com.winlator.renderer.VulkanRenderer) {
                        renderer.refreshAfterPip(w, h)
                    } else {
                        rendererView.requestRender()
                    }
                }
            }
            // Re-sync swapchain & viewport after Android's PiP expand animation settles.
            androidView.postDelayed(refresh, 180L)
            androidView.postDelayed(refresh, 500L)
        }
    }

    override fun onDestroy() {
        // emit before super so Compose DisposableEffects (which unregister
        // listeners during super.onDestroy's lifecycle transition) still fire
        if (!isChangingConfigurations) {
            PluviaApp.events.emit(AndroidEvent.ActivityDestroyed)

            // if exit() didn't run (listener already unregistered, race, etc.)
            // force-clear so the app isn't stuck on next launch
            if (PluviaApp.keepAlive) {
                Timber.w("onDestroy: keepAlive still set after ActivityDestroyed — forcing cleanup")
                PluviaApp.shutdownEnvironment()
            }
        }

        super.onDestroy()

        controllerInputManager?.unregisterInputDeviceListener(controllerDeviceListener)
        controllerInputManager = null

        PluviaApp.events.off<AndroidEvent.SetSystemUIVisibility, Unit>(onSetSystemUi)
        PluviaApp.events.off<AndroidEvent.SetAllowedOrientation, Unit>(onSetAllowedOrientation)
        PluviaApp.events.off<AndroidEvent.EndProcess, Unit>(onEndProcess)
    }

    private fun hasReadyGameLifecycleState(action: String): Boolean {
        if (!PluviaApp.keepAlive) return false
        if (!PluviaApp.hasValidSuspendPolicyState()) {
            Timber.d("Skipping game %s because suspend policy state is not initialized", action)
            return false
        }
        if (PluviaApp.xEnvironment == null) {
            Timber.d("Skipping game %s because xEnvironment is not ready", action)
            return false
        }
        return true
    }

    override fun onResume() {
        super.onResume()
        PluviaApp.isActivityInForeground = true
        // The game may have finished booting while the app was in the background, when Android doesn't allow
        // starting a foreground service.
        if (PluviaApp.xEnvironment != null) GameSessionService.ensureStarted(applicationContext)

        // Re-apply immersive mode to ensure fullscreen persists
        if (!desiredSystemUiVisible) {
            applyImmersiveMode()
        }

        // Resume game according to the active suspend policy.
        if (hasReadyGameLifecycleState("resume")) {
            when {
                PluviaApp.isNeverSuspendMode() -> {
                    Timber.d("Game resume skipped due to suspend policy=never")
                }
                PluviaApp.isOverlayPaused -> {
                    if (PluviaApp.isBootingSplashShowing) {
                        // The Resume overlay sits under the booting splash, so the user could
                        // never press it; nothing is being played yet, so just carry on booting.
                        PluviaApp.xEnvironment?.onResume()
                        PluviaApp.isOverlayPaused = false
                        Timber.d("Game resumed automatically: still booting behind the splash")
                    } else if (PluviaApp.isManualSuspendMode()) {
                        Timber.d("Game remains suspended until user presses Resume")
                    }
                }
                else -> {
                    PluviaApp.xEnvironment?.onResume()
                    Timber.d("Game resumed")
                }
            }
        }
    }

    override fun onPause() {
        PluviaApp.isActivityInForeground = false
        if (hasReadyGameLifecycleState("pause")) {
            when {
                PluviaApp.isNeverSuspendMode() -> {
                    Timber.d("Game pause skipped due to suspend policy=never")
                }
                else -> {
                    PluviaApp.xEnvironment?.onPause()
                    if (PluviaApp.isManualSuspendMode()) {
                        PluviaApp.isOverlayPaused = true
                        Timber.d("Game paused due to app backgrounded (manual resume required)")
                    } else {
                        Timber.d("Game paused due to app backgrounded")
                    }
                }
            }
        }
        super.onPause()
    }

    private var mouseBackHeld = false
    private var mouseForwardHeld = false
    private var f7RepeatJob: kotlinx.coroutines.Job? = null

    private fun startF7AutoRepeat() {
        if (f7RepeatJob?.isActive == true) return
        f7RepeatJob = lifecycleScope.launch {
            while (true) {
                val xs = PluviaApp.xServerView?.getxServer() ?: break
                xs.injectKeyPress(com.winlator.xserver.XKeycode.KEY_F7)
                kotlinx.coroutines.delay(45L)
                xs.injectKeyRelease(com.winlator.xserver.XKeycode.KEY_F7)
                kotlinx.coroutines.delay(135L)
            }
        }
    }

    private fun stopF7AutoRepeat() {
        f7RepeatJob?.cancel()
        f7RepeatJob = null
        PluviaApp.xServerView?.getxServer()?.injectKeyRelease(com.winlator.xserver.XKeycode.KEY_F7)
    }

    private fun handleExternalMouseSideButtons(ev: MotionEvent?): Boolean {
        if (ev == null || !PluviaApp.keepAlive) return false
        val xs = PluviaApp.xServerView?.getxServer() ?: return false
        if (!ev.isFromSource(android.view.InputDevice.SOURCE_MOUSE)) return false

        val action = ev.actionMasked
        val actionBtn = ev.actionButton
        val btnState = ev.buttonState

        if (action == MotionEvent.ACTION_BUTTON_PRESS) {
            if (actionBtn == MotionEvent.BUTTON_BACK) {
                mouseBackHeld = true
                startF7AutoRepeat()
                return true
            } else if (actionBtn == MotionEvent.BUTTON_FORWARD) {
                mouseForwardHeld = true
                xs.injectKeyPress(com.winlator.xserver.XKeycode.KEY_NUM_LOCK)
                return true
            }
        } else if (action == MotionEvent.ACTION_BUTTON_RELEASE) {
            if (actionBtn == MotionEvent.BUTTON_BACK) {
                mouseBackHeld = false
                stopF7AutoRepeat()
                return true
            } else if (actionBtn == MotionEvent.BUTTON_FORWARD) {
                mouseForwardHeld = false
                xs.injectKeyRelease(com.winlator.xserver.XKeycode.KEY_NUM_LOCK)
                return true
            }
        } else if (action == MotionEvent.ACTION_DOWN || action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_MOVE) {
            val backNow = (btnState and MotionEvent.BUTTON_BACK) != 0
            val fwdNow = (btnState and MotionEvent.BUTTON_FORWARD) != 0
            var consumed = false
            if (backNow != mouseBackHeld) {
                mouseBackHeld = backNow
                if (backNow) startF7AutoRepeat() else stopF7AutoRepeat()
                consumed = true
            }
            if (fwdNow != mouseForwardHeld) {
                mouseForwardHeld = fwdNow
                if (fwdNow) xs.injectKeyPress(com.winlator.xserver.XKeycode.KEY_NUM_LOCK)
                else xs.injectKeyRelease(com.winlator.xserver.XKeycode.KEY_NUM_LOCK)
                consumed = true
            }
            if (consumed || (action == MotionEvent.ACTION_DOWN && (btnState == MotionEvent.BUTTON_BACK || btnState == MotionEvent.BUTTON_FORWARD))) {
                return true
            }
        }
        return false
    }

    override fun dispatchTouchEvent(ev: MotionEvent?): Boolean {
        if (handleExternalMouseSideButtons(ev)) return true
        return super.dispatchTouchEvent(ev)
    }

    @SuppressLint("RestrictedApi")
    override fun dispatchKeyEvent(event: KeyEvent): Boolean {
        if (PluviaApp.keepAlive && event.keyCode == KeyEvent.KEYCODE_F7) {
            if (event.action == KeyEvent.ACTION_DOWN) {
                if (event.repeatCount == 0) startF7AutoRepeat()
                return true
            } else if (event.action == KeyEvent.ACTION_UP) {
                stopF7AutoRepeat()
                return true
            }
        }
        if (PluviaApp.keepAlive && event.isFromSource(android.view.InputDevice.SOURCE_MOUSE)) {
            val xs = PluviaApp.xServerView?.getxServer()
            if (xs != null) {
                if (event.keyCode == KeyEvent.KEYCODE_BACK) {
                    if (event.action == KeyEvent.ACTION_DOWN) startF7AutoRepeat()
                    else if (event.action == KeyEvent.ACTION_UP) stopF7AutoRepeat()
                    return true
                } else if (event.keyCode == KeyEvent.KEYCODE_FORWARD) {
                    if (event.action == KeyEvent.ACTION_DOWN) xs.injectKeyPress(com.winlator.xserver.XKeycode.KEY_NUM_LOCK)
                    else if (event.action == KeyEvent.ACTION_UP) xs.injectKeyRelease(com.winlator.xserver.XKeycode.KEY_NUM_LOCK)
                    return true
                }
            }
        }
        var eventDispatched = PluviaApp.events.emit(AndroidEvent.KeyEvent(event)) { keyEvent ->
            keyEvent.any { it }
        } == true

        if (event.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
            BackPressGuard.onKeyUp(event.eventTime)
        }

        if (!eventDispatched) {
            if (event.keyCode == KeyEvent.KEYCODE_BACK && PluviaApp.keepAlive) {
                if (event.action == KeyEvent.ACTION_DOWN) {
                    if (BackPressGuard.onKeyDown(event.eventTime, event.repeatCount)) {
                        PluviaApp.events.emit(AndroidEvent.BackPressed)
                    }
                    eventDispatched = true
                } else if (BuildConfig.MODERN_ANDROID && event.action == KeyEvent.ACTION_UP) {
                    eventDispatched = true
                }
            }
        }

        return if (!eventDispatched) super.dispatchKeyEvent(event) else true
    }

    override fun dispatchGenericMotionEvent(ev: MotionEvent?): Boolean {
        if (handleExternalMouseSideButtons(ev)) return true
        val eventDispatched = PluviaApp.events.emit(AndroidEvent.MotionEvent(ev)) { event ->
            event.any { it }
        } == true

        return if (!eventDispatched) super.dispatchGenericMotionEvent(ev) else true
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        // Log.d("MainActivity", "Requested orientation: $requestedOrientation => ${Orientation.fromActivityInfoValue(requestedOrientation)}")
    }

    private fun applyImmersiveMode() {
        if (desiredSystemUiVisible) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
                window.setDecorFitsSystemWindows(true)
                window.insetsController?.show(
                    android.view.WindowInsets.Type.statusBars() or
                        android.view.WindowInsets.Type.navigationBars(),
                )
            } else {
                @Suppress("DEPRECATION")
                run {
                    window.decorView.systemUiVisibility = android.view.View.SYSTEM_UI_FLAG_VISIBLE
                }
            }
            return
        }

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            window.setDecorFitsSystemWindows(false)
            window.insetsController?.let { controller ->
                controller.hide(
                    android.view.WindowInsets.Type.statusBars() or
                        android.view.WindowInsets.Type.navigationBars(),
                )
                controller.systemBarsBehavior =
                    android.view.WindowInsetsController.BEHAVIOR_SHOW_TRANSIENT_BARS_BY_SWIPE
            }
        } else {
            @Suppress("DEPRECATION")
            window.decorView.systemUiVisibility = (
                android.view.View.SYSTEM_UI_FLAG_LAYOUT_STABLE
                    or android.view.View.SYSTEM_UI_FLAG_LAYOUT_HIDE_NAVIGATION
                    or android.view.View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
                    or android.view.View.SYSTEM_UI_FLAG_HIDE_NAVIGATION
                    or android.view.View.SYSTEM_UI_FLAG_FULLSCREEN
                    or android.view.View.SYSTEM_UI_FLAG_IMMERSIVE_STICKY
                )
        }
    }

    override fun onWindowFocusChanged(hasFocus: Boolean) {
        super.onWindowFocusChanged(hasFocus)
        if (!hasFocus) {
            stopF7AutoRepeat()
        } else if (!desiredSystemUiVisible) {
            applyImmersiveMode()
        }
    }

    private fun setOrientationTo(conformTo: EnumSet<Orientation>) {
        if (app.gamenative.ui.screen.wow.WoWLauncherState.launchPortrait &&
            (conformTo.contains(Orientation.LANDSCAPE) || conformTo.contains(Orientation.REVERSE_LANDSCAPE)) &&
            !conformTo.contains(Orientation.PORTRAIT)
        ) {
            requestedOrientation = ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            return
        }
        requestedOrientation = when {
            conformTo.contains(Orientation.PORTRAIT) -> ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            conformTo.contains(Orientation.LANDSCAPE) && conformTo.contains(Orientation.REVERSE_LANDSCAPE) ->
                ActivityInfo.SCREEN_ORIENTATION_SENSOR_LANDSCAPE
            conformTo.contains(Orientation.LANDSCAPE) -> ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE
            conformTo.contains(Orientation.REVERSE_LANDSCAPE) -> ActivityInfo.SCREEN_ORIENTATION_REVERSE_LANDSCAPE
            else -> ActivityInfo.SCREEN_ORIENTATION_UNSPECIFIED
        }
    }
}
