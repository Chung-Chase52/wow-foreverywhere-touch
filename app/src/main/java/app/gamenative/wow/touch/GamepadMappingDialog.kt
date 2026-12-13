package app.gamenative.wow.touch

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

@Composable
fun GamepadMappingDialog(
    config: GamepadMappingConfig,
    onUpdate: (GamepadMappingConfig) -> Unit,
    onDismiss: () -> Unit,
) {
    var editingButton by remember { mutableStateOf<GamepadButton?>(null) }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.72f))
            .clickable(onClick = onDismiss)
            .padding(12.dp),
        contentAlignment = Alignment.Center,
    ) {
        Column(
            modifier = Modifier
                .widthIn(max = 560.dp)
                .fillMaxWidth()
                .clip(RoundedCornerShape(18.dp))
                .background(Color(0xFF111827))
                .border(1.5.dp, Color(0xFF334155), RoundedCornerShape(18.dp))
                .clickable(enabled = false) {}
                .verticalScroll(rememberScrollState())
                .padding(14.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            // Header
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Column {
                    Text(
                        text = "게임패드 버튼 매핑",
                        color = Color.White,
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Bold,
                    )
                    Text(
                        text = "버튼을 눌러 패드 전용(P1~P12)·부채꼴(1~12)·기능 지정 · P1~P12 스킬은 인게임 스킬 설정에서 등록",
                        color = Color(0xFF94A3B8),
                        fontSize = 11.sp,
                    )
                }
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    HeaderChip(
                        text = if (config.enabled) "매핑 ON" else "매핑 OFF",
                        active = config.enabled,
                        onClick = { onUpdate(config.copy(enabled = !config.enabled)) },
                    )
                    HeaderChip(
                        text = "초기화",
                        active = false,
                        onClick = { onUpdate(config.copy(bindings = emptyMap())) },
                    )
                    HeaderChip(
                        text = "닫기",
                        active = false,
                        onClick = onDismiss,
                    )
                }
            }

            // Visual Gamepad Silhouette (GameSir G8 layout)
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(16.dp))
                    .background(Color(0xFF1E293B))
                    .border(1.dp, Color(0xFF475569), RoundedCornerShape(16.dp))
                    .padding(12.dp),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                // Top triggers & bumpers: LT / LB ... RB / RT
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        PadRectButton(GamepadButton.LT, config.actionFor(GamepadButton.LT), 68.dp) {
                            editingButton = GamepadButton.LT
                        }
                        PadRectButton(GamepadButton.LB, config.actionFor(GamepadButton.LB), 68.dp) {
                            editingButton = GamepadButton.LB
                        }
                    }
                    Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        PadRectButton(GamepadButton.RB, config.actionFor(GamepadButton.RB), 68.dp) {
                            editingButton = GamepadButton.RB
                        }
                        PadRectButton(GamepadButton.RT, config.actionFor(GamepadButton.RT), 68.dp) {
                            editingButton = GamepadButton.RT
                        }
                    }
                }

                // View / Menu row
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    PadRectButton(GamepadButton.VIEW, config.actionFor(GamepadButton.VIEW), 64.dp) {
                        editingButton = GamepadButton.VIEW
                    }
                    Text(
                        text = "스틱 이동 · 카메라 회전: 패드 기본 유지",
                        color = Color(0xFF94A3B8),
                        fontSize = 10.sp,
                        textAlign = TextAlign.Center,
                    )
                    PadRectButton(GamepadButton.MENU, config.actionFor(GamepadButton.MENU), 64.dp) {
                        editingButton = GamepadButton.MENU
                    }
                }

                // Main Left & Right grips
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    // Left side: L3 stick + Cross D-Pad
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        PadCircleButton(
                            button = GamepadButton.L3,
                            action = config.actionFor(GamepadButton.L3),
                            size = 54.dp,
                            tint = Color(0xFF475569),
                        ) { editingButton = GamepadButton.L3 }

                        // Cross D-Pad
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            PadRectButton(GamepadButton.DPAD_UP, config.actionFor(GamepadButton.DPAD_UP), 52.dp) {
                                editingButton = GamepadButton.DPAD_UP
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                PadRectButton(GamepadButton.DPAD_LEFT, config.actionFor(GamepadButton.DPAD_LEFT), 52.dp) {
                                    editingButton = GamepadButton.DPAD_LEFT
                                }
                                PadRectButton(GamepadButton.DPAD_RIGHT, config.actionFor(GamepadButton.DPAD_RIGHT), 52.dp) {
                                    editingButton = GamepadButton.DPAD_RIGHT
                                }
                            }
                            PadRectButton(GamepadButton.DPAD_DOWN, config.actionFor(GamepadButton.DPAD_DOWN), 52.dp) {
                                editingButton = GamepadButton.DPAD_DOWN
                            }
                        }
                    }

                    // Right side: Y / X B / A diamond + R3 stick
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            PadCircleButton(
                                button = GamepadButton.Y,
                                action = config.actionFor(GamepadButton.Y),
                                size = 50.dp,
                                tint = Color(0xFF38BDF8),
                            ) { editingButton = GamepadButton.Y }
                            Row(horizontalArrangement = Arrangement.spacedBy(26.dp)) {
                                PadCircleButton(
                                    button = GamepadButton.X,
                                    action = config.actionFor(GamepadButton.X),
                                    size = 50.dp,
                                    tint = Color(0xFF60A5FA),
                                ) { editingButton = GamepadButton.X }
                                PadCircleButton(
                                    button = GamepadButton.B,
                                    action = config.actionFor(GamepadButton.B),
                                    size = 50.dp,
                                    tint = Color(0xFFA78BFA),
                                ) { editingButton = GamepadButton.B }
                            }
                            PadCircleButton(
                                button = GamepadButton.A,
                                action = config.actionFor(GamepadButton.A),
                                size = 50.dp,
                                tint = Color(0xFF818CF8),
                            ) { editingButton = GamepadButton.A }
                        }

                        PadCircleButton(
                            button = GamepadButton.R3,
                            action = config.actionFor(GamepadButton.R3),
                            size = 54.dp,
                            tint = Color(0xFF475569),
                        ) { editingButton = GamepadButton.R3 }
                    }
                }
            }

            Text(
                text = "※ 뒷면 L4/R4 스샷 방지: 패드에서 M + L4(또는 R4)를 길게 눌러 원하는 버튼에 복제하거나 해제하세요.",
                color = Color(0xFF94A3B8),
                fontSize = 10.sp,
            )
        }

        // Action picker modal when a button is tapped
        editingButton?.let { targetBtn ->
            val currentAction = config.actionFor(targetBtn)
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .background(Color.Black.copy(alpha = 0.6f))
                    .clickable { editingButton = null },
                contentAlignment = Alignment.Center,
            ) {
                Column(
                    modifier = Modifier
                        .widthIn(max = 320.dp)
                        .fillMaxWidth()
                        .heightIn(max = 380.dp)
                        .clip(RoundedCornerShape(14.dp))
                        .background(Color(0xFF0F172A))
                        .border(1.5.dp, Color(0xFF38BDF8), RoundedCornerShape(14.dp))
                        .clickable(enabled = false) {}
                        .padding(12.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Text(
                        text = "[${targetBtn.label}] 버튼에 연결할 동작 선택",
                        color = Color.White,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Bold,
                    )
                    Column(
                        modifier = Modifier
                            .weight(1f, fill = false)
                            .verticalScroll(rememberScrollState()),
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        for (action in GamepadAction.entries) {
                            val selected = action == currentAction
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(if (selected) Color(0xFF0EA5E9).copy(alpha = 0.28f) else Color(0xFF1E293B))
                                    .border(
                                        1.dp,
                                        if (selected) Color(0xFF38BDF8) else Color(0xFF334155),
                                        RoundedCornerShape(8.dp),
                                    )
                                    .clickable {
                                        val nextBindings = config.bindings.toMutableMap()
                                        if (action == GamepadAction.PASSTHROUGH) {
                                            nextBindings.remove(targetBtn)
                                        } else {
                                            nextBindings[targetBtn] = action
                                        }
                                        // Assigning any custom action auto-enables custom mapping
                                        val nextEnabled = if (action != GamepadAction.PASSTHROUGH) true else config.enabled
                                        onUpdate(config.copy(enabled = nextEnabled, bindings = nextBindings))
                                        editingButton = null
                                    }
                                    .padding(horizontal = 12.dp, vertical = 9.dp),
                                horizontalArrangement = Arrangement.SpaceBetween,
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = action.displayName,
                                    color = if (selected) Color(0xFF7DD3FC) else Color.White,
                                    fontSize = 12.sp,
                                    fontWeight = if (selected) FontWeight.Bold else FontWeight.Normal,
                                )
                                if (selected) {
                                    Text("선택됨", color = Color(0xFF38BDF8), fontSize = 10.sp)
                                }
                            }
                        }
                    }
                    Spacer(Modifier.height(2.dp))
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .background(Color(0xFF334155))
                            .clickable { editingButton = null }
                            .padding(vertical = 8.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text("취소", color = Color.White, fontSize = 12.sp)
                    }
                }
            }
        }
    }
}

@Composable
private fun HeaderChip(text: String, active: Boolean, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(8.dp))
            .background(if (active) Color(0xFF10B981).copy(alpha = 0.28f) else Color(0xFF1E293B))
            .border(1.dp, if (active) Color(0xFF34D399) else Color(0xFF475569), RoundedCornerShape(8.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp),
    ) {
        Text(
            text = text,
            color = if (active) Color(0xFF6EE7B7) else Color.White,
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
        )
    }
}

@Composable
private fun PadRectButton(
    button: GamepadButton,
    action: GamepadAction,
    width: Dp,
    onClick: () -> Unit,
) {
    val mapped = action != GamepadAction.PASSTHROUGH
    Column(
        modifier = Modifier
            .width(width)
            .clip(RoundedCornerShape(9.dp))
            .background(if (mapped) Color(0xFF0EA5E9).copy(alpha = 0.28f) else Color(0xFF0F172A))
            .border(1.5.dp, if (mapped) Color(0xFF38BDF8) else Color(0xFF475569), RoundedCornerShape(9.dp))
            .clickable(onClick = onClick)
            .padding(vertical = 5.dp, horizontal = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(button.label, color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold)
        Text(
            text = action.shortLabel,
            color = if (mapped) Color(0xFF7DD3FC) else Color(0xFF94A3B8),
            fontSize = 9.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
private fun PadCircleButton(
    button: GamepadButton,
    action: GamepadAction,
    size: Dp,
    tint: Color,
    onClick: () -> Unit,
) {
    val mapped = action != GamepadAction.PASSTHROUGH
    Column(
        modifier = Modifier
            .size(size)
            .clip(CircleShape)
            .background(if (mapped) Color(0xFF0EA5E9).copy(alpha = 0.34f) else tint.copy(alpha = 0.28f))
            .border(1.5.dp, if (mapped) Color(0xFF38BDF8) else tint.copy(alpha = 0.85f), CircleShape)
            .clickable(onClick = onClick),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center,
    ) {
        Text(button.label, color = Color.White, fontSize = 11.sp, fontWeight = FontWeight.Bold)
        Text(
            text = action.shortLabel,
            color = if (mapped) Color(0xFF7DD3FC) else Color(0xFFCBD5E1),
            fontSize = 9.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}
