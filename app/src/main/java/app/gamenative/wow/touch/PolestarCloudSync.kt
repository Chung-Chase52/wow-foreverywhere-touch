package app.gamenative.wow.touch

import android.content.Context
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import org.json.JSONObject
import timber.log.Timber
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.nio.charset.StandardCharsets
import java.text.SimpleDateFormat
import java.util.Base64
import java.util.Date
import java.util.Locale

/**
 * Syncs only Polestar SavedVariables (Polestar.lua) between PC and Android via the
 * dedicated `polestar-sync` branch on Chung-Chase52/wow-foreverywhere-touch.
 * Never touches UI layout or other addon SavedVariables.
 */
object PolestarCloudSync {
    private const val PREFS_NAME = "polestar_cloud_sync"
    private const val KEY_TOKEN = "github_token"
    private const val KEY_LAST_STATUS = "last_status"

    private const val REPO = "Chung-Chase52/wow-foreverywhere-touch"
    private const val BRANCH = "polestar-sync"
    private const val FILE_PATH = "polestar-sync.json"
    private const val API_BASE = "https://api.github.com/repos/$REPO/contents/$FILE_PATH"
    private const val TIMEOUT_MS = 6000
    private const val TIMESTAMP_MARGIN_MS = 2000L

    data class Payload(
        val updatedAt: Long,
        val source: String,
        val files: Map<String, ByteArray>,
    )

    data class RemoteSnapshot(
        val sha: String,
        val payload: Payload,
    )

    data class SyncResult(
        val ok: Boolean,
        val message: String,
    )

    fun getToken(context: Context): String =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_TOKEN, "")?.trim().orEmpty()

    fun setToken(context: Context, token: String) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_TOKEN, token.trim())
            .apply()
    }

    fun isConfigured(context: Context): Boolean = getToken(context).isNotEmpty()

    fun getLastStatus(context: Context): String =
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .getString(KEY_LAST_STATUS, "").orEmpty()

    private fun saveStatus(context: Context, status: String) {
        context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_LAST_STATUS, status)
            .apply()
    }

    /** Finds the primary _forever_/WTF directory (or first underscore-prefixed flavor WTF directory) on device storage. */
    fun findWtfDir(gameRoots: List<File> = GenshinTouchSync.gameRoots()): File? {
        val candidates = mutableListOf<File>()
        for (root in gameRoots) {
            if (!root.isDirectory) continue
            val foreverWtf = File(root, "_forever_/WTF")
            if (foreverWtf.isDirectory) return foreverWtf
            root.listFiles()?.forEach { flavor ->
                if (flavor.isDirectory && flavor.name.startsWith("_")) {
                    val wtf = File(flavor, "WTF")
                    if (wtf.isDirectory) candidates += wtf
                }
            }
        }
        return candidates.firstOrNull()
    }

    /** Collects all Polestar.lua files under WTF/Account/.../SavedVariables/Polestar.lua. */
    fun collectLocalFiles(wtfDir: File): Pair<Long, Map<String, ByteArray>> {
        val accountDir = File(wtfDir, "Account")
        if (!accountDir.isDirectory) return 0L to emptyMap()
        val files = linkedMapOf<String, ByteArray>()
        var newest = 0L
        accountDir.walkTopDown().maxDepth(6).forEach { f ->
            if (f.isFile && f.name == "Polestar.lua" && f.parentFile?.name == "SavedVariables") {
                val rel = f.relativeTo(wtfDir).path.replace('\\', '/')
                if (isSafeRelativePath(rel)) {
                    files[rel] = f.readBytes()
                    newest = maxOf(newest, f.lastModified())
                }
            }
        }
        return newest to files
    }

    fun isSafeRelativePath(relPath: String): Boolean {
        if (relPath.contains("..") || relPath.startsWith("/") || relPath.startsWith("\\")) return false
        return relPath.startsWith("Account/") && relPath.endsWith("/SavedVariables/Polestar.lua")
    }

    fun encodePayload(payload: Payload): String {
        val root = JSONObject()
        root.put("version", 1)
        root.put("updatedAt", payload.updatedAt)
        root.put("source", payload.source)
        val filesObj = JSONObject()
        for ((rel, bytes) in payload.files.toSortedMap()) {
            filesObj.put(rel, Base64.getEncoder().encodeToString(bytes))
        }
        root.put("files", filesObj)
        return root.toString(2)
    }

    fun decodePayload(jsonText: String): Payload {
        val root = JSONObject(jsonText)
        val updatedAt = root.optLong("updatedAt", 0L)
        val source = root.optString("source", "unknown")
        val filesObj = root.optJSONObject("files") ?: JSONObject()
        val files = linkedMapOf<String, ByteArray>()
        val keys = filesObj.keys()
        while (keys.hasNext()) {
            val rel = keys.next()
            if (isSafeRelativePath(rel)) {
                val b64 = filesObj.optString(rel, "")
                if (b64.isNotEmpty()) {
                    files[rel] = Base64.getDecoder().decode(b64)
                }
            }
        }
        return Payload(updatedAt = updatedAt, source = source, files = files)
    }

    fun applyPayload(wtfDir: File, payload: Payload): Int {
        var written = 0
        for ((rel, bytes) in payload.files) {
            if (!isSafeRelativePath(rel)) continue
            val target = File(wtfDir, rel)
            target.parentFile?.mkdirs()
            target.writeBytes(bytes)
            if (payload.updatedAt > 0L) {
                target.setLastModified(payload.updatedAt)
            }
            written++
        }
        return written
    }

    private fun fetchRemote(token: String): RemoteSnapshot? {
        val conn = (URL("$API_BASE?ref=$BRANCH").openConnection() as HttpURLConnection).apply {
            requestMethod = "GET"
            connectTimeout = TIMEOUT_MS
            readTimeout = TIMEOUT_MS
            setRequestProperty("Authorization", "Bearer $token")
            setRequestProperty("Accept", "application/vnd.github+json")
            setRequestProperty("X-GitHub-Api-Version", "2022-11-28")
        }
        try {
            val code = conn.responseCode
            if (code == 404) return null
            if (code !in 200..299) {
                val err = conn.errorStream?.bufferedReader()?.readText().orEmpty()
                throw IllegalStateException("GitHub HTTP $code: ${err.take(120)}")
            }
            val body = conn.inputStream.bufferedReader(StandardCharsets.UTF_8).readText()
            val json = JSONObject(body)
            val sha = json.getString("sha")
            val contentB64 = json.getString("content").replace("\n", "").replace("\r", "")
            val rawJson = String(Base64.getDecoder().decode(contentB64), StandardCharsets.UTF_8)
            return RemoteSnapshot(sha = sha, payload = decodePayload(rawJson))
        } finally {
            conn.disconnect()
        }
    }

    private fun pushRemote(token: String, payload: Payload, sha: String?) {
        val encoded = Base64.getEncoder().encodeToString(encodePayload(payload).toByteArray(StandardCharsets.UTF_8))
        val bodyJson = JSONObject().apply {
            put("message", "sync: Polestar progress from ${payload.source}")
            put("content", encoded)
            put("branch", BRANCH)
            if (!sha.isNullOrEmpty()) put("sha", sha)
        }
        val conn = (URL(API_BASE).openConnection() as HttpURLConnection).apply {
            requestMethod = "PUT"
            doOutput = true
            connectTimeout = TIMEOUT_MS
            readTimeout = TIMEOUT_MS
            setRequestProperty("Authorization", "Bearer $token")
            setRequestProperty("Accept", "application/vnd.github+json")
            setRequestProperty("Content-Type", "application/json; charset=utf-8")
            setRequestProperty("X-GitHub-Api-Version", "2022-11-28")
        }
        try {
            conn.outputStream.use { it.write(bodyJson.toString().toByteArray(StandardCharsets.UTF_8)) }
            val code = conn.responseCode
            if (code !in 200..299) {
                val err = conn.errorStream?.bufferedReader()?.readText().orEmpty()
                throw IllegalStateException("GitHub HTTP $code: ${err.take(120)}")
            }
        } finally {
            conn.disconnect()
        }
    }

    private fun timeTag(epochMs: Long): String =
        SimpleDateFormat("MM/dd HH:mm", Locale.getDefault()).format(Date(epochMs))

    suspend fun downloadIfNewer(context: Context): SyncResult = withContext(Dispatchers.IO) {
        val token = getToken(context)
        if (token.isEmpty()) return@withContext SyncResult(false, "토큰 미설정")
        val wtf = findWtfDir() ?: return@withContext SyncResult(false, "WTF 폴더 없음")
        runCatching {
            val remote = fetchRemote(token) ?: return@runCatching SyncResult(true, "클라우드 데이터 없음")
            val (localNewest, _) = collectLocalFiles(wtf)
            if (remote.payload.updatedAt > localNewest + TIMESTAMP_MARGIN_MS && remote.payload.files.isNotEmpty()) {
                val count = applyPayload(wtf, remote.payload)
                val msg = "받기 완료 (${remote.payload.source} · ${timeTag(remote.payload.updatedAt)}, ${count}개)"
                saveStatus(context, msg)
                Timber.i("PolestarCloudSync: $msg")
                SyncResult(true, msg)
            } else {
                SyncResult(true, "이미 최신 상태")
            }
        }.getOrElse { e ->
            Timber.w(e, "PolestarCloudSync download failed")
            SyncResult(false, "받기 실패: ${e.message}")
        }
    }

    suspend fun uploadIfNewer(context: Context): SyncResult = withContext(Dispatchers.IO) {
        val token = getToken(context)
        if (token.isEmpty()) return@withContext SyncResult(false, "토큰 미설정")
        val wtf = findWtfDir() ?: return@withContext SyncResult(false, "WTF 폴더 없음")
        runCatching {
            val (localNewest, localFiles) = collectLocalFiles(wtf)
            if (localFiles.isEmpty()) return@runCatching SyncResult(true, "로컬 Polestar.lua 없음")
            val remote = fetchRemote(token)
            val remoteUpdated = remote?.payload?.updatedAt ?: 0L
            if (localNewest > remoteUpdated + TIMESTAMP_MARGIN_MS) {
                val payload = Payload(updatedAt = localNewest, source = "Android", files = localFiles)
                pushRemote(token, payload, remote?.sha)
                val msg = "업로드 완료 (Android · ${timeTag(localNewest)}, ${localFiles.size}개)"
                saveStatus(context, msg)
                Timber.i("PolestarCloudSync: $msg")
                SyncResult(true, msg)
            } else {
                SyncResult(true, "변경 없음")
            }
        }.getOrElse { e ->
            Timber.w(e, "PolestarCloudSync upload failed")
            SyncResult(false, "업로드 실패: ${e.message}")
        }
    }

    suspend fun syncNow(context: Context): SyncResult = withContext(Dispatchers.IO) {
        val token = getToken(context)
        if (token.isEmpty()) return@withContext SyncResult(false, "GitHub 토큰을 먼저 입력하세요.")
        val wtf = findWtfDir() ?: return@withContext SyncResult(false, "WoW WTF 폴더를 찾을 수 없습니다.")
        runCatching {
            val (localNewest, localFiles) = collectLocalFiles(wtf)
            val remote = fetchRemote(token)
            val remoteUpdated = remote?.payload?.updatedAt ?: 0L
            when {
                remote != null && remoteUpdated > localNewest + TIMESTAMP_MARGIN_MS && remote.payload.files.isNotEmpty() -> {
                    val count = applyPayload(wtf, remote.payload)
                    val msg = "받기 완료 (${remote.payload.source} · ${timeTag(remoteUpdated)}, ${count}개)"
                    saveStatus(context, msg)
                    SyncResult(true, msg)
                }
                localFiles.isNotEmpty() && localNewest > remoteUpdated + TIMESTAMP_MARGIN_MS -> {
                    val payload = Payload(updatedAt = localNewest, source = "Android", files = localFiles)
                    pushRemote(token, payload, remote?.sha)
                    val msg = "업로드 완료 (Android · ${timeTag(localNewest)}, ${localFiles.size}개)"
                    saveStatus(context, msg)
                    SyncResult(true, msg)
                }
                else -> {
                    val msg = "이미 최신 상태 (${timeTag(maxOf(localNewest, remoteUpdated))})"
                    saveStatus(context, msg)
                    SyncResult(true, msg)
                }
            }
        }.getOrElse { e ->
            Timber.w(e, "PolestarCloudSync syncNow failed")
            SyncResult(false, "동기화 실패: ${e.message}")
        }
    }
}
