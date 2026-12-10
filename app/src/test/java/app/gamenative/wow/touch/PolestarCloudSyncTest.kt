package app.gamenative.wow.touch

import java.io.File
import java.nio.file.Files
import org.junit.Assert.assertArrayEquals
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class PolestarCloudSyncTest {
    @Test
    fun collectLocalFilesOnlyPicksPolestarLuaFiles() {
        val wtf = Files.createTempDirectory("polestar-wtf").toFile()
        val accSv = File(wtf, "Account/11138039#2/SavedVariables").apply { mkdirs() }
        val charSv = File(wtf, "Account/11138039#2/92/말퓨리-온/SavedVariables").apply { mkdirs() }

        val accPolestar = File(accSv, "Polestar.lua").apply {
            writeText("PolestarDB = { step = 10 }", Charsets.UTF_8)
            setLastModified(1_700_000_000_000L)
        }
        val charPolestar = File(charSv, "Polestar.lua").apply {
            writeText("PolestarCharDB = { zone = \"타나리스\" }", Charsets.UTF_8)
            setLastModified(1_700_000_050_000L)
        }
        File(accSv, "GenshinTouchBar.lua").writeText("ignored", Charsets.UTF_8)
        File(charSv, "StandAndHit.lua").writeText("ignored", Charsets.UTF_8)

        val (newest, files) = PolestarCloudSync.collectLocalFiles(wtf)
        assertEquals(1_700_000_050_000L, newest)
        assertEquals(2, files.size)
        assertArrayEquals(accPolestar.readBytes(), files["Account/11138039#2/SavedVariables/Polestar.lua"])
        assertArrayEquals(charPolestar.readBytes(), files["Account/11138039#2/92/말퓨리-온/SavedVariables/Polestar.lua"])
    }

    @Test
    fun encodeDecodeAndApplyPayloadRoundTripsUtf8AndTimestamps() {
        val sample = "PolestarCharDB = { [\"guide\"] = \"타나리스 45-50\" }\r\n".toByteArray(Charsets.UTF_8)
        val original = PolestarCloudSync.Payload(
            updatedAt = 1_796_906_157_000L,
            source = "PC",
            files = mapOf("Account/11138039#2/92/말퓨리-온/SavedVariables/Polestar.lua" to sample),
        )

        val json = PolestarCloudSync.encodePayload(original)
        val decoded = PolestarCloudSync.decodePayload(json)
        assertEquals(original.updatedAt, decoded.updatedAt)
        assertEquals("PC", decoded.source)
        assertArrayEquals(sample, decoded.files["Account/11138039#2/92/말퓨리-온/SavedVariables/Polestar.lua"])

        val targetWtf = Files.createTempDirectory("polestar-target").toFile()
        val written = PolestarCloudSync.applyPayload(targetWtf, decoded)
        assertEquals(1, written)
        val writtenFile = File(targetWtf, "Account/11138039#2/92/말퓨리-온/SavedVariables/Polestar.lua")
        assertTrue(writtenFile.isFile)
        assertArrayEquals(sample, writtenFile.readBytes())
        assertEquals(original.updatedAt, writtenFile.lastModified())
    }

    @Test
    fun isSafeRelativePathRejectsTraversalAndOtherAddons() {
        assertTrue(PolestarCloudSync.isSafeRelativePath("Account/11138039#2/SavedVariables/Polestar.lua"))
        assertTrue(PolestarCloudSync.isSafeRelativePath("Account/11138039#2/92/말퓨리-온/SavedVariables/Polestar.lua"))
        assertFalse(PolestarCloudSync.isSafeRelativePath("../SavedVariables/Polestar.lua"))
        assertFalse(PolestarCloudSync.isSafeRelativePath("Account/11138039#2/SavedVariables/StandAndHit.lua"))
        assertFalse(PolestarCloudSync.isSafeRelativePath("/Account/11138039#2/SavedVariables/Polestar.lua"))
    }
}
