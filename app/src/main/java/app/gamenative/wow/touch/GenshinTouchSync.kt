package app.gamenative.wow.touch

import android.os.Environment
import com.winlator.renderer.ViewTransformation
import com.winlator.xserver.XServer
import java.io.File

/**
 * WoW 인게임 Lua 애드온(GenshinTouchBar)이 저장한 SavedVariables/GenshinTouchBar.lua의
 * 정규화 좌표(sync)를 읽어 Android 투명 터치 원(1~6)의 위치와 크기를 1:1 자동 동기화한다.
 */
object GenshinTouchSync {
    private val SYNC_ENTRY_REGEX = Regex(""""(1[0-2]|[1-9]):([0-9.]+),([0-9.]+),([0-9.]+)"""")
    private val SLOT_IDS = listOf(
        "main_f1", "sub_2", "sub_3", "sub_4", "sub_5", "sub_6",
        "extra_7", "extra_8", "extra_9", "extra_10", "extra_11", "extra_12",
    )

    data class SyncFileInfo(
        val file: File,
        val lastModified: Long,
    )

    /** WoW Forever / World of Warcraft folders under shared storage that hold game flavors. */
    fun gameRoots(): List<File> {
        val ext = Environment.getExternalStorageDirectory() ?: return emptyList()
        return listOf("WoW Forever", "World of Warcraft").map { File(ext, it) }.filter { it.isDirectory }
    }

    /**
     * When any addon's SavedVariables file (account or character) was last written, 0 when there is none.
     * The game writes them all on a reload, so a newer time means a save went through.
     */
    fun newestSavedVariablesTime(roots: List<File> = gameRoots()): Long {
        var newest = 0L
        for (root in roots) {
            root.listFiles()?.forEach { flavor ->
                if (!flavor.isDirectory || !flavor.name.startsWith("_")) return@forEach
                File(flavor, "WTF/Account").walkTopDown().maxDepth(6)
                    .filter { it.isFile && it.name.endsWith(".lua") && it.parentFile?.name == "SavedVariables" }
                    .forEach { newest = maxOf(newest, it.lastModified()) }
            }
        }
        return newest
    }

    /** 가장 최근에 갱신된 SavedVariables/GenshinTouchBar.lua 파일을 찾는다. */
    fun findLatestSavedVariables(): SyncFileInfo? {
        val ext = Environment.getExternalStorageDirectory() ?: return null
        val candidates = mutableListOf<File>()
        for (rootName in listOf("WoW Forever", "World of Warcraft")) {
            val root = File(ext, rootName)
            if (!root.isDirectory) continue
            root.listFiles()?.forEach { flavor ->
                if (!flavor.isDirectory || !flavor.name.startsWith("_")) return@forEach
                val accountRoot = File(flavor, "WTF/Account")
                if (!accountRoot.isDirectory) return@forEach
                accountRoot.listFiles()?.forEach { acc ->
                    val sv = File(acc, "SavedVariables/GenshinTouchBar.lua")
                    if (sv.isFile) candidates += sv
                }
            }
        }
        val latest = candidates.maxByOrNull { it.lastModified() } ?: return null
        return SyncFileInfo(latest, latest.lastModified())
    }

    /**
     * SavedVariables에서 1~6번 버튼의 정규화 좌표를 파싱해 현재 Android 뷰 크기에 맞게 변환한 새 Config를 반환한다.
     */
    fun applySyncToConfig(
        file: File,
        current: GenshinTouchConfig,
        xServer: XServer?,
        viewW: Float,
        viewH: Float,
        density: Float,
    ): GenshinTouchConfig? {
        if (viewW <= 0f || viewH <= 0f || density <= 0f) return null
        val fileText = runCatching { file.readText() }.getOrNull() ?: return null
        // The addon keeps one list per orientation; a file from before that has a single "sync" list.
        val wanted = Regex("""\["${if (viewH > viewW) "portraitSync" else "landscapeSync"}"\]\s*=\s*\{([^}]*)\}""")
        val text = wanted.find(fileText)?.groupValues?.get(1)
            ?: if (fileText.contains("portraitSync") || fileText.contains("landscapeSync")) return null else fileText

        val parsed = mutableMapOf<Int, Triple<Float, Float, Float>>()
        for (m in SYNC_ENTRY_REGEX.findAll(text)) {
            val idx = m.groupValues[1].toIntOrNull() ?: continue
            val nx = m.groupValues[2].toFloatOrNull() ?: continue
            val ny = m.groupValues[3].toFloatOrNull() ?: continue
            val nd = m.groupValues[4].toFloatOrNull() ?: continue
            parsed[idx] = Triple(nx, ny, nd)
        }
        if (parsed.size < 6) return null

        // XServer 실제 게임 렌더링 영역 계산
        var renderOffsetX = 0f
        var renderOffsetY = 0f
        var renderW = viewW
        var renderH = viewH
        val screenInfo = xServer?.screenInfo
        val isFullscreen = xServer?.renderer?.isFullscreen == true
        if (screenInfo != null && !isFullscreen) {
            val vt = ViewTransformation()
            vt.update(viewW.toInt(), viewH.toInt(), screenInfo.width.toInt(), screenInfo.height.toInt(), xServer?.viewCrop)
            renderOffsetX = vt.viewOffsetX.toFloat()
            renderOffsetY = vt.viewOffsetY.toFloat()
            renderW = vt.viewWidth.toFloat().coerceAtLeast(1f)
            renderH = vt.viewHeight.toFloat().coerceAtLeast(1f)
        }

        val newPositions = current.customPositions.toMutableMap()
        var mainDiaDp = current.mainButtonDiameterDp
        var subDiaDp = current.subButtonDiameterDp
        val maxIdx = (parsed.keys.maxOrNull() ?: 6).coerceIn(6, SLOT_IDS.size)

        for (i in 1..maxIdx) {
            val (nx, ny, nd) = parsed[i] ?: continue
            val pxFromLeft = renderOffsetX + nx * renderW
            val pxFromTop = renderOffsetY + (1f - ny) * renderH
            val pxFromBottom = viewH - pxFromTop

            val endDp = ((viewW - pxFromLeft) / density).coerceIn(12f, 900f)
            val bottomDp = (pxFromBottom / density).coerceIn(12f, 500f)
            val diaDp = ((nd * renderH) / density).coerceIn(36f, 130f)

            newPositions[SLOT_IDS[i - 1]] = SkillOffsetDp(endDp = endDp, bottomDp = bottomDp)
            if (i == 1) {
                mainDiaDp = diaDp
            } else if (i == 2) {
                subDiaDp = diaDp
            }
        }

        return current.copy(
            mainButtonDiameterDp = mainDiaDp,
            subButtonDiameterDp = subDiaDp,
            extraSlotCount = (maxIdx - 6).coerceIn(0, 6),
            customPositions = newPositions,
        )
    }
}
