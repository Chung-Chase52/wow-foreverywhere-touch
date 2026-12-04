package app.gamenative.wow

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

// Whether the game is showing in picture-in-picture.
object PipState {
    var active by mutableStateOf(false)
}
