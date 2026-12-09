package app.gamenative.wow.touch

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertEquals
import org.junit.Test

class GenshinTouchSyncSaveTimeTest {
    private fun file(root: File, path: String, modified: Long): File =
        File(root, path).apply {
            parentFile!!.mkdirs()
            writeText("x")
            setLastModified(modified)
        }

    @Test
    fun findsTheNewestAccountOrCharacterSavedVariables() {
        val root = Files.createTempDirectory("wow").toFile()
        file(root, "_forever_/WTF/Account/1#2/SavedVariables/Polestar.lua", 1_000_000L)
        file(root, "_forever_/WTF/Account/1#2/92/Realm/Char/SavedVariables/GenshinTouchBar.lua", 3_000_000L)
        // Not saved variables: a cache file and a non-flavor folder
        file(root, "_forever_/WTF/Account/1#2/config-cache.lua", 9_000_000L)
        file(root, "Data/WTF/Account/1/SavedVariables/Other.lua", 9_000_000L)

        assertEquals(3_000_000L, GenshinTouchSync.newestSavedVariablesTime(listOf(root)))
    }

    @Test
    fun isZeroWithoutAnySavedVariables() {
        val root = Files.createTempDirectory("wow").toFile()
        assertEquals(0L, GenshinTouchSync.newestSavedVariablesTime(listOf(root)))
    }
}
