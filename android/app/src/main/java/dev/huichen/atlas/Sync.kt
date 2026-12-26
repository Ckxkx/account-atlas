package dev.huichen.atlas

import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.JsonArray
import kotlinx.serialization.json.JsonElement
import kotlinx.serialization.json.JsonNull
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.booleanOrNull
import kotlinx.serialization.json.buildJsonObject
import kotlinx.serialization.json.contentOrNull
import kotlinx.serialization.json.jsonPrimitive
import kotlinx.serialization.json.put
import okhttp3.Credentials
import okhttp3.HttpUrl
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import java.net.URLEncoder
import java.util.concurrent.TimeUnit
import javax.crypto.AEADBadTagException

// Same encrypted file as the web app and iOS: PBKDF2-SHA256 (310k) -> AES-GCM, stored in a private gist (Gitee or GitHub)
// or, apps only, on a WebDAV server (坚果云 etc.) as <server>/AccountAtlas/atlas.enc.json.
// WebDAV: provider "webdav", url = server folder (ends with /), user = account, token = 应用密码; gistId stays null.
// url / user are optional so configs saved by older builds still decode.
@Serializable
data class SyncConf(
  val provider: String? = null,
  val token: String,
  val salt: String,
  val key: String,
  val gistId: String? = null,
  val at: Double? = null,
  val url: String? = null,
  val user: String? = null,
)

class SyncError(msg: String) : Exception(msg)

object Sync {
  const val FILE = "atlas.enc.json"
  const val DESC = "账号星图 · 加密数据（只有同步密码能解开）"
  private const val LEGACY_CONF = "atlas.sync"
  private const val SEALED_CONF = "atlas.sync.sealed"
  var state by mutableStateOf("off")     // off | idle | syncing | error
  var err by mutableStateOf("")
  var passwordSyncWarning by mutableStateOf(""); private set
  var at by mutableDoubleStateOf(0.0)
  private var conf: SyncConf? = null
  private var key: ByteArray? = null
  private var busy = false
  private var again = false
  @Volatile private var generation = 0L
  private var timer: Job? = null
  private val http = OkHttpClient.Builder().connectTimeout(20, TimeUnit.SECONDS).readTimeout(20, TimeUnit.SECONDS)
    .followRedirects(false).followSslRedirects(false).build()

  val on get() = conf != null
  val usesLocalHTTP get() = conf?.provider == "webdav" && conf?.url?.startsWith("http://", ignoreCase = true) == true
  val provider get() = conf?.provider ?: "github"
  /** where the file lives, for the status line: 「存放在 …」 */
  val place get() = when (provider) {
    "gitee" -> "Gitee 私有 Gist"
    "webdav" -> davHost(conf?.url).let { h -> if ("jianguoyun" in h) "坚果云 WebDAV" else "WebDAV · $h" }
    else -> "GitHub 私有 Gist"
  }

  fun init() {
    val prefs = Store.prefs()
    val secure = KeystoreBox.open(SEALED_CONF, prefs.getString(SEALED_CONF, null))?.toString(Charsets.UTF_8)?.let(::decodeConf)
    val c = secure ?: prefs.getString(LEGACY_CONF, null)?.let(::decodeConf) ?: return
    if (secure != null) prefs.edit().remove(LEGACY_CONF).apply() else persistConf(c)
    conf = c; at = c.at ?: 0.0; state = "idle"
    key = runCatching { AtlasCrypto.unb64(c.key) }.getOrNull()
    if (key == null) { state = "error"; err = "本机的同步信息损坏，请重新开启" }
  }
  private fun decodeConf(text: String): SyncConf? = runCatching { JSON.decodeFromString(SyncConf.serializer(), text) }.getOrNull()

  private fun persistConf(c: SyncConf): Boolean {
    val raw = JSON.encodeToString(SyncConf.serializer(), c).toByteArray(Charsets.UTF_8)
    val sealed = KeystoreBox.seal(SEALED_CONF, raw) ?: return false
    return Store.prefs().edit().putString(SEALED_CONF, sealed).remove(LEGACY_CONF).commit()
  }

  // MARK: api (blocking, call on IO)
  private fun api(path: String, method: String = "GET", body: JsonObject? = null, token: String, prov: String, expected: Long? = null): JsonElement {
    val gitee = prov == "gitee"
    var url = (if (gitee) "https://gitee.com/api/v5" else "https://api.github.com") + path
    if (gitee && method == "GET") url += (if ("?" in url) "&" else "?") + "access_token=" + URLEncoder.encode(token, "UTF-8")
    val rb = Request.Builder().url(url).header("Cache-Control", "no-cache")
    val json = "application/json".toMediaType()
    if (gitee) {
      if (method != "GET") {
        val b = JsonObject((body ?: JsonObject(emptyMap())) + ("access_token" to JsonPrimitive(token)))
        rb.method(method, b.toString().toRequestBody(json))
      }
    } else {
      rb.header("Authorization", "Bearer $token").header("Accept", "application/vnd.github+json")
      if (body != null) rb.method(method, body.toString().toRequestBody(json))
    }
    val name = if (gitee) "Gitee" else "GitHub"
    val resp = try { SyncTransport.execute(http, rb.build(), authenticated = true) { checkGeneration(expected) } }
    catch (cancelled: CancellationException) { throw cancelled }
    catch (_: Exception) {
      throw SyncError("连不上 $name" + if (gitee) "" else "，国内网络建议改用 Gitee")
    }
    resp.use {
      val code = it.code
      if (code == 401) throw SyncError("令牌无效或已过期")
      if (code == 403 || code == 404) throw SyncError(if (gitee) "令牌没有 gists 权限" else "令牌没有 gist 权限")
      if (code !in 200..299) throw SyncError("$name 返回 $code")
      val t = it.body?.string() ?: ""
      return if (t.isBlank()) JsonNull else JSON.parseToJsonElement(t)
    }
  }
  private fun idOf(e: JsonElement?): String? = (e as? JsonPrimitive)?.contentOrNull
  private fun readGist(id: String, token: String, prov: String, file: String = FILE, expected: Long? = null): String? {
    val g = api("/gists/$id", token = token, prov = prov, expected = expected) as? JsonObject ?: throw SyncError("无法读取 Gist 文件列表")
    val files = g["files"] as? JsonObject ?: throw SyncError("无法读取 Gist 文件列表")
    if ((g["public"] as? JsonPrimitive)?.booleanOrNull != false) throw SyncError("无法确认同步 Gist 为私密，已暂停同步")
    val f = files[file] as? JsonObject ?: return null
    val content = (f["content"] as? JsonPrimitive)?.contentOrNull
    val truncated = (f["truncated"] as? JsonPrimitive)?.booleanOrNull == true
    if (content != null && !truncated) return content
    val raw = (f["raw_url"] as? JsonPrimitive)?.contentOrNull?.toHttpUrlOrNull()
    if (raw == null || !raw.isHttps || raw.encodedUsername.isNotEmpty() || raw.encodedPassword.isNotEmpty()) throw SyncError("Gist 文件下载地址无效")
    return SyncTransport.execute(http, Request.Builder().url(raw).build(), authenticated = false) { checkGeneration(expected) }.use {
      if (!it.isSuccessful) throw SyncError("无法下载 Gist 同步文件")
      it.body?.string() ?: throw SyncError("无法下载 Gist 同步文件")
    }
  }

  // MARK: WebDAV (blocking, call on IO)
  // GET / PUT with HTTP Basic auth; a strong ETag goes back as If-Match so two devices can't overwrite each other.
  // OkHttp sends any method name, so MKCOL needs no workaround.
  const val DAV_DIR = "AccountAtlas/"
  const val DAV_JIANGUOYUN = "https://dav.jianguoyun.com/dav/"
  /** 服务器地址 shortcuts on the WebDAV form, same order and wording as Sync.swift. A template's placeholder
   *  (NAS地址 / 你的域名 / 用户名 / 节点名 / 地址) is for the user to replace; 账号 and 密码 are never prefilled. */
  class DavPreset(val id: String, val name: String, val url: String, val template: Boolean, val hint: String)
  val DAV_PRESETS = listOf(
    DavPreset("jianguoyun", "坚果云", DAV_JIANGUOYUN, false, ""),
    DavPreset("synology", "群晖 NAS", "https://NAS地址:5006/", true, "在群晖套件中心安装 WebDAV Server 并开启 HTTPS（默认 5006 端口），账号密码用 DSM 账号；局域网也可以用 http://NAS地址:5005/。"),
    DavPreset("nextcloud", "Nextcloud", "https://你的域名/remote.php/dav/files/用户名/", true, "把「你的域名」「用户名」换成自己的；密码建议用 Nextcloud 设置 › 安全 里生成的应用密码。"),
    DavPreset("alist", "AList", "http://地址:5244/dav/", true, "在 /dav/ 后面接上 AList 里挂载的存储路径；AList 用户权限里要打开 WebDAV 读取和 WebDAV 管理。"),
    DavPreset("infinicloud", "InfiniCLOUD", "https://节点名.teracloud.jp/dav/", true, "完整地址在 InfiniCLOUD 我的页面 › 外部应用连接 里查看；账号填连接 ID，密码填应用密码。"),
    DavPreset("koofr", "Koofr", "https://app.koofr.net/dav/Koofr", false, "账号填 Koofr 登录邮箱；密码要用 Koofr 网页版 偏好设置 › 密码 里生成的应用密码。"),
    DavPreset("pcloud", "pCloud", "https://webdav.pcloud.com", false, "账号密码就是 pCloud 登录邮箱和密码；欧洲区账号把地址改成 https://ewebdav.pcloud.com；开了两步验证的话，首次连接要在邮件里确认。"),
    DavPreset("custom", "自定义", "", false, ""),
  )
  private val DAV_PLACEHOLDERS = listOf("NAS地址", "你的域名", "用户名", "节点名", "地址")
  private class Remote(val text: String?, val etag: String? = null)

  fun davHost(url: String?): String = url?.toHttpUrlOrNull()?.host ?: "WebDAV"
  /** normalizes what the user typed: adds https:// when missing, always ends with / */
  fun davBase(raw: String): String {
    var s = raw.trim()
    if (s.isEmpty()) throw SyncError("请填写 WebDAV 服务器地址")
    if (!s.startsWith("http://", true) && !s.startsWith("https://", true)) {
      if ("://" in s) throw SyncError("服务器地址须使用 https:// 或局域网 http://")
      s = "https://$s"
    }
    if (!s.endsWith("/")) s += "/"
    DAV_PLACEHOLDERS.firstOrNull { it in s }?.let { throw SyncError("把服务器地址里的「$it」换成你自己的") }
    validateDavUrl(s.toHttpUrlOrNull() ?: throw SyncError("服务器地址格式不对"))
    return s
  }
  private fun validateDavUrl(url: HttpUrl) {
    if (url.encodedUsername.isNotEmpty() || url.encodedPassword.isNotEmpty() || url.encodedQuery != null || url.fragment != null) {
      throw SyncError("服务器地址请填目录 URL，账号和密码请单独填写")
    }
    if (!url.isHttps && !SyncTransport.permitsDavHTTP(url.host)) throw SyncError("外网 WebDAV 必须使用 HTTPS")
  }
  private fun checkGeneration(expected: Long?) {
    if (expected != null && generation != expected) throw CancellationException()
  }
  private fun davCall(rb: Request.Builder, user: String, pass: String, expected: Long? = null): okhttp3.Response {
    val request = rb.header("Authorization", Credentials.basic(user, pass, Charsets.UTF_8)).header("Cache-Control", "no-cache").build()
    validateDavUrl(request.url)
    checkGeneration(expected)
    val response = try { SyncTransport.execute(http, request, authenticated = true) { checkGeneration(expected) } }
      catch (cancelled: CancellationException) { throw cancelled }
      catch (_: Exception) { throw SyncError("连不上 WebDAV 服务器，检查服务器地址和网络") }
    if (response.code in 300..399) {
      response.close()
      throw SyncError("WebDAV 请求被重定向，请填写服务器的最终地址")
    }
    return response
  }
  private fun davFail(code: Int, base: String): Nothing = throw SyncError(when (code) {
    401 -> if ("jianguoyun" in davHost(base)) "账号或应用密码不对（坚果云要用第三方应用密码，不是登录密码）"
           else "账号或密码不对（${davHost(base)}；有的服务要用应用密码，不是登录密码）"
    403 -> "WebDAV 拒绝访问（没有权限，或请求太频繁，稍后再试）"
    404, 409 -> "服务器地址不对，找不到这个目录"
    507 -> "WebDAV 空间已满"
    else -> "WebDAV 返回 $code"
  })
  /** null text = no file yet */
  private fun davRead(base: String, user: String, pass: String, file: String = FILE, expected: Long? = null): Remote {
    davCall(Request.Builder().url(base + DAV_DIR + file), user, pass, expected).use {
      // 坚果云 answers 409 (not 404) when the AccountAtlas folder itself doesn't exist yet
      if (it.code == 404 || it.code == 409) return Remote(null)
      if (it.code !in 200..299) davFail(it.code, base)
      return Remote(it.body?.string() ?: "", it.header("ETag"))
    }
  }
  /** MKCOL AccountAtlas/; 405 = it already exists */
  private fun davMkdir(base: String, user: String, pass: String, expected: Long? = null) {
    davCall(Request.Builder().url(base + DAV_DIR).method("MKCOL", null), user, pass, expected).use {
      if (it.code !in 200..299 && it.code != 405) davFail(it.code, base)
    }
  }
  /** false = 412, someone else wrote in between (read, merge and try again) */
  private fun davWrite(base: String, user: String, pass: String, content: String, etag: String?, creating: Boolean,
                       mkdir: Boolean = true, file: String = FILE, expected: Long? = null): Boolean {
    val rb = Request.Builder().url(base + DAV_DIR + file).put(content.toRequestBody("application/json; charset=utf-8".toMediaType()))
    if (etag != null && !etag.startsWith("W/")) rb.header("If-Match", etag)
    if (creating) rb.header("If-None-Match", "*")
    davCall(rb, user, pass, expected).use {
      if (it.code == 412) return false
      if ((it.code == 404 || it.code == 409) && mkdir) {
        davMkdir(base, user, pass, expected)
        return davWrite(base, user, pass, content, etag, creating, mkdir = false, file = file, expected = expected)
      }
      if (it.code !in 200..299) davFail(it.code, base)
      return true
    }
  }

  // MARK: card pictures on WebDAV (docs/card-backgrounds.md)
  // AccountAtlas/pics/<id>.bin = nonce(12) || ciphertext || tag(16), AES-GCM with the sync key. Content-addressed, so a
  // picture is never overwritten and needs no ETag. Gist / Gitee never carry pictures (file size limits).
  const val DAV_PICS = DAV_DIR + "pics/"
  private const val PICS_FOR = "atlas.sync.picsFor"
  private const val PICS_UP = "atlas.sync.picsUp"
  /** pics/ missing (first picture on this server): MKCOL it once and retry */
  private fun davPutPic(base: String, user: String, pass: String, id: String, blob: ByteArray, expected: Long, mkdir: Boolean = true) {
    val rb = Request.Builder().url("$base$DAV_PICS$id.bin").put(blob.toRequestBody("application/octet-stream".toMediaType()))
    davCall(rb, user, pass, expected).use {
      if ((it.code == 404 || it.code == 409) && mkdir) {
        davCall(Request.Builder().url(base + DAV_PICS).method("MKCOL", null), user, pass, expected).use { m -> if (m.code !in 200..299 && m.code != 405) davFail(m.code, base) }
        return davPutPic(base, user, pass, id, blob, expected, false)
      }
      if (it.code !in 200..299) davFail(it.code, base)
    }
  }
  /** null = not on the server (the other device hasn't uploaded it yet; 坚果云 says 409 while pics/ doesn't exist) */
  private fun davGetPic(base: String, user: String, pass: String, id: String, expected: Long): ByteArray? {
    davCall(Request.Builder().url("$base$DAV_PICS$id.bin"), user, pass, expected).use {
      if (it.code == 404 || it.code == 409) return null
      if (it.code !in 200..299) davFail(it.code, base)
      return it.body?.bytes()
    }
  }
  /** which pictures this device already put on this server: kept per sync config, so a new server / account / key starts over */
  private fun picsSig(c: SyncConf) = listOf(c.provider, c.url, c.user, c.salt).joinToString("|")
  private fun uploadedPics(c: SyncConf): MutableSet<String> {
    val p = Store.prefs()
    return if (p.getString(PICS_FOR, null) == picsSig(c)) (p.getStringSet(PICS_UP, null) ?: emptySet()).toMutableSet() else HashSet()
  }
  private fun clearUploadedPics() { Store.prefs().edit().remove(PICS_FOR).remove(PICS_UP).apply() }
  /** After the data file is merged and written: upload own pictures the server doesn't have from us yet, download the
   *  ones a card points at that aren't here. Never turns the status into an error: whatever fails is tried next run. */
  private suspend fun syncPics(c: SyncConf, k: ByteArray, d: AtlasData, expected: Long) {
    if (c.provider != "webdav") return
    val ids = picIds(d)
    if (ids.isEmpty()) return
    // same LAN-only http rule as when sync was turned on
    val base = runCatching { davBase(c.url ?: "") }.getOrNull() ?: return
    val user = c.user ?: return
    val up = uploadedPics(c); var changed = false
    try {
      for (id in ids) {
        if (CardPics.has(id)) {
          if (id in up) continue
          val sent = withContext(Dispatchers.IO) {
            val b = CardPics.bytes(id) ?: return@withContext false
            davPutPic(base, user, c.token, id, AtlasCrypto.sealBytes(b, k), expected); true
          }
          checkGeneration(expected)
          if (sent) { up += id; changed = true }
        } else {
          val blob = withContext(Dispatchers.IO) { davGetPic(base, user, c.token, id, expected) } ?: continue
          val jpeg = withContext(Dispatchers.Default) { runCatching { AtlasCrypto.openBytes(blob, k) }.getOrNull() } ?: continue
          checkGeneration(expected)
          // content-addressed: only bytes that are this id are kept; storing it redraws the cards that wear it
          if (picId(jpeg) == id) CardPics.store(jpeg)
        }
      }
    } catch (cancelled: CancellationException) { throw cancelled }
    catch (_: Exception) {
      // offline / server refused: stop here, the rest waits for the next run
    }
    checkGeneration(expected)
    if (changed) Store.prefs().edit().putString(PICS_FOR, picsSig(c)).putStringSet(PICS_UP, HashSet(up)).apply()
  }

  private fun readRemote(c: SyncConf, expected: Long): Remote =
    if (c.provider == "webdav") davRead(c.url ?: "", c.user ?: "", c.token, expected = expected)
    else Remote(readGist(c.gistId ?: "", c.token, c.provider ?: "github", expected = expected))
  private fun writeRemote(c: SyncConf, content: String, remote: Remote, expected: Long): Boolean {
    if (c.provider == "webdav") return davWrite(c.url ?: "", c.user ?: "", c.token, content, remote.etag, remote.text == null, expected = expected)
    api("/gists/${c.gistId}", "PATCH", filesBody(content), c.token, c.provider ?: "github", expected = expected)
    return true
  }

  // MARK: run
  fun schedule() {
    if (conf == null) return
    timer?.cancel()
    timer = Store.scope.launch { delay(1200); timer = null; runNow() }
  }

  fun runNow() { Store.scope.launch { run() } }

  suspend fun run() {
    val c = conf ?: return; val k = key ?: return
    if (c.provider == "webdav") { if (c.url == null || c.user == null) return } else if (c.gistId == null) return
    if (busy) { again = true; return }
    val expected = generation
    busy = true; state = "syncing"
    try {
      var conflicts = 0
      var synced: AtlasData
      while (true) {
        val r = withContext(Dispatchers.IO) { readRemote(c, expected) }
        val text = r.text
        val remote = withContext(Dispatchers.Default) { text?.let { AtlasCrypto.openData(it, k) } ?: AtlasData() }
        checkGeneration(expected)
        val local = Store.realData()
        val merged = Merge.merge(local, remote)
        synced = merged
        if (Merge.sig(merged) != Merge.sig(local)) Store.adopt(merged)
        if (text == null || Merge.sig(merged) != Merge.sig(remote)) {
          val content = AtlasCrypto.sealData(merged, k, c.salt)
          if (!withContext(Dispatchers.IO) { writeRemote(c, content, r, expected) }) {
            conflicts++
            if (conflicts >= 3) throw SyncError("云端文件正在被其他设备更新，请稍后重试")
            continue
          }
        }
        break
      }
      checkGeneration(expected)
      at = nowMS(); conf = conf?.copy(at = at)
      conf?.let { persistConf(it) }
      syncPics(c, k, synced, expected)
      syncPw(c, k, expected)
      checkGeneration(expected)
      state = "idle"; err = ""
    } catch (cancelled: CancellationException) {
      if (generation == expected) throw cancelled
    } catch (e: Exception) {
      if (generation == expected) {
        state = "error"
        err = when (e) { is SyncError -> e.message ?: "同步失败"; is AEADBadTagException -> "同步密码不对"; is AtlasCrypto.BadFormat -> e.message!!; else -> "同步失败" }
      }
    } finally {
      busy = false
      if (again) { again = false; schedule() }
    }
  }

  private fun filesBody(content: String, public: Boolean? = null, file: String = FILE, desc: String = DESC) = buildJsonObject {
    put("description", desc)
    if (public != null) put("public", public)
    put("files", buildJsonObject { put(file, buildJsonObject { put("content", content) }) })
  }

  // MARK: 密码同步 (PwSync.kt): the passwords' own encrypted file, never inside atlas.enc.json
  private var pwLooked: String? = null
  private var pwHinted = false
  internal fun passwordBook(text: String?, salt: String, key: ByteArray): Map<String, PwItem> {
    if (text == null) return emptyMap()
    val envelope = runCatching { JSON.parseToJsonElement(text) as? JsonObject }.getOrNull()
    if (envelope?.get("v") != JsonPrimitive(1)) throw SyncError("无法读取云端密码库的格式，原文件已保留")
    if (envelope?.get("salt") != JsonPrimitive(salt)) throw SyncError("云端密码库的加密信息与当前连接不一致，原文件已保留")
    return PwMerge.decode(String(AtlasCrypto.open(text, key), Charsets.UTF_8))
  }

  /** Password sync failures are shown independently of account data sync. */
  private suspend fun syncPw(c: SyncConf, k: ByteArray, expected: Long) {
    try {
      var conflicts = 0
      while (true) {
        val r = withContext(Dispatchers.IO) { readPw(c, expected) }
        val remote = withContext(Dispatchers.Default) { passwordBook(r.text, c.salt, k) }
        checkGeneration(expected)
        val local = PwSync.book()
        val merged = PwMerge.merge(local, remote)
        if (merged != local) PwVault.applySynced(PwSync.adoptMerged(merged))
        val up = PwMerge.uploadable(merged)
        if (up != PwMerge.uploadable(remote)) {
          val content = AtlasCrypto.seal(PwMerge.encode(up).toByteArray(Charsets.UTF_8), k, c.salt)
          if (!withContext(Dispatchers.IO) { writePw(c, content, r, expected) }) {
            conflicts++
            if (conflicts >= 3) throw SyncError("其他设备正在更新云端密码库，请稍后重试")
            continue
          }
        }
        break
      }
      checkGeneration(expected)
      passwordSyncWarning = ""
    } catch (cancelled: CancellationException) { throw cancelled }
    catch (error: Exception) {
      checkGeneration(expected)
      passwordSyncWarning = (error as? SyncError)?.message ?: "网站密码暂未同步，原有密码已保留"
      return
    }
    // an older build's passwords are not in the book yet: they need one look (fingerprint) to be added
    if (!pwHinted) {
      pwHinted = true   // checked once per launch
      val n = PwVault.unsynced().size
      if (n > 0) { Store.show("本机有 $n 个密码还没加入同步，去 我的 › 加密同步 里加入") }
    }
  }
  private fun readPw(c: SyncConf, expected: Long): Remote {
    if (c.provider == "webdav") return davRead(c.url ?: "", c.user ?: "", c.token, PwSync.FILE, expected)
    val prov = c.provider ?: "github"
    var id = PwSync.gistFor(c.gistId)
    if (id == null && pwLooked != c.gistId) {
      val list = api("/gists?per_page=100", token = c.token, prov = prov, expected = expected) as? JsonArray ?: JsonArray(emptyList())
      checkGeneration(expected)
      id = idOf((list.firstOrNull { ((it as? JsonObject)?.get("files") as? JsonObject)?.containsKey(PwSync.FILE) == true } as? JsonObject)?.get("id"))
      pwLooked = c.gistId
      if (id != null) PwSync.setGist(c.gistId, id)
    }
    if (id == null) return Remote(null)
    return try { Remote(readGist(id, c.token, prov, PwSync.FILE, expected)) }
    catch (error: SyncError) { checkGeneration(expected); PwSync.setGist(c.gistId, null); pwLooked = null; throw error }
  }
  private fun writePw(c: SyncConf, content: String, remote: Remote, expected: Long): Boolean {
    if (c.provider == "webdav") return davWrite(c.url ?: "", c.user ?: "", c.token, content, remote.etag, remote.text == null, file = PwSync.FILE, expected = expected)
    val prov = c.provider ?: "github"
    val id = PwSync.gistFor(c.gistId)
    if (id != null) {
      api("/gists/$id", "PATCH", filesBody(content, file = PwSync.FILE, desc = PwSync.DESC), c.token, prov, expected)
      return true
    }
    val made = api("/gists", "POST", filesBody(content, public = false, file = PwSync.FILE, desc = PwSync.DESC), c.token, prov, expected) as? JsonObject
    checkGeneration(expected)
    idOf(made?.get("id"))?.let { PwSync.setGist(c.gistId, it) }
    return true
  }

  /** returns true when existing data was found in the cloud */
  /** WebDAV: [raw] is the 应用密码, [url] / [user] the server and account */
  /** [known]: salt + key of a saved connection (reconnect without the 同步密码 when it is not stored) */
  suspend fun enable(raw: String, pass: String, prov: String, url: String? = null, user: String? = null, known: Pair<String, ByteArray>? = null): Boolean {
    val token = raw.trim()
    val dav = prov == "webdav"
    val base = if (dav) davBase(url ?: "") else null
    val u = user?.trim() ?: ""
    if (dav && u.isEmpty()) throw SyncError("请填写 WebDAV 账号")
    var gid: String? = null
    val existing: String? = if (dav) withContext(Dispatchers.IO) { davRead(base!!, u, token) }.text else {
      val list = withContext(Dispatchers.IO) { api("/gists?per_page=100", token = token, prov = prov) } as? JsonArray ?: JsonArray(emptyList())
      val g = list.firstOrNull { ((it as? JsonObject)?.get("files") as? JsonObject)?.containsKey(FILE) == true } as? JsonObject
      val id = g?.let { idOf(it["id"]) }
      if (id != null) { gid = id; withContext(Dispatchers.IO) { readGist(id, token, prov) } ?: throw SyncError("云端的同步文件损坏") } else null
    }
    val salt: String; val k: ByteArray; var found = false
    if (existing != null) {
      val text = existing
      val s = AtlasCrypto.saltOf(text) ?: throw SyncError("云端的同步文件损坏")
      val sd = runCatching { AtlasCrypto.unb64(s) }.getOrNull() ?: throw SyncError("云端的同步文件损坏")
      salt = s
      k = if (known != null && known.first == s) known.second
        else if (pass.isEmpty()) throw SyncError("请输入同步密码")
        else withContext(Dispatchers.Default) { AtlasCrypto.derive(pass, sd) }
      try { AtlasCrypto.open(text, k) } catch (e: Exception) { throw SyncError("同步密码不对（和第一次设置的不一样）") }
      found = true
    } else if (pass.isEmpty() && known != null) {
      salt = known.first; k = known.second
    } else {
      val b = AtlasCrypto.randomBytes(16)
      salt = AtlasCrypto.b64(b)
      k = withContext(Dispatchers.Default) { AtlasCrypto.derive(pass, b) }
    }
    // sample data stays on this device: it is taken out (without tombstones) before the first merge
    Store.realData().let { if (Demo.has(it)) Store.adopt(Demo.clear(it)) }
    if (dav) {
      // first device on this server: create AccountAtlas/ and put the file there now, so a bad address shows up here
      if (existing == null) withContext(Dispatchers.IO) {
        davMkdir(base!!, u, token)
        if (!davWrite(base, u, token, AtlasCrypto.sealData(Store.realData(), k, salt), null, creating = true)) {
          throw SyncError("另一台设备已创建同步文件，请重新连接")
        }
      }
    } else if (gid == null) {
      val content = AtlasCrypto.sealData(Store.data, k, salt)
      val made = withContext(Dispatchers.IO) { api("/gists", "POST", filesBody(content, public = false), token, prov) } as? JsonObject
      gid = idOf(made?.get("id"))
    }
    val connection = SyncConf(prov, token, salt, AtlasCrypto.b64(k), gid, 0.0, base, if (dav) u else null)
    if (!persistConf(connection)) throw SyncError("无法把同步凭据保存到系统钥匙串，请解锁设备后重试")
    generation++; passwordSyncWarning = ""; pwLooked = null; pwHinted = false
    conf = connection
    clearUploadedPics()
    key = k; state = "idle"
    conf?.let { SavedConns.remember(saved(it, pass.ifEmpty { null })) }
    run()
    return found
  }

  private fun saved(c: SyncConf, pass: String?) =
    SavedConn(c.provider ?: "github", c.token, pass, c.salt, c.key, c.url, c.user, c.gistId, nowMS().toLong())

  /** 3.0.1 查看同步密码: the 同步密码 this device keeps for the connection in use (saved with it when sync was turned
   *  on here); null when it was set up before 2.9 or reconnected without it. */
  fun storedPass(): String? {
    val c = conf ?: return null
    val id = SavedConns.idOf(c.provider ?: "github", c.url, c.user, c.gistId, c.token)
    val s = SavedConns.all().firstOrNull { it.id == id } ?: return null
    return s.pass?.takeIf { it.isNotEmpty() && (s.salt == null || s.salt == c.salt) }
  }

  /** 关闭同步: this device stops syncing, the connection is remembered (已保存的连接) */
  fun disable() {
    if (!Store.prefs().edit().remove(SEALED_CONF).remove(LEGACY_CONF).commit()) {
      Store.show("暂时无法删除同步凭据，请重试")
      return
    }
    conf?.let { SavedConns.remember(saved(it, null)) }
    generation++; http.dispatcher.cancelAll(); timer?.cancel(); again = false
    conf = null; key = null; state = "off"; err = ""; passwordSyncWarning = ""; clearUploadedPics()
  }

  /** one tap on a saved connection: the normal enable path with the saved values */
  suspend fun reconnect(s: SavedConn): Boolean {
    val k = s.key?.let { runCatching { AtlasCrypto.unb64(it) }.getOrNull() }
    val known = if (s.salt != null && k != null) s.salt to k else null
    return enable(s.token, s.pass ?: "", s.provider, s.url, s.user, known)
  }
}
