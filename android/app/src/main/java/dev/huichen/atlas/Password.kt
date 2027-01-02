package dev.huichen.atlas

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.os.Build
import android.os.PersistableBundle
import android.security.keystore.KeyGenParameterSpec
import android.security.keystore.KeyPermanentlyInvalidatedException
import android.security.keystore.KeyProperties
import android.security.keystore.UserNotAuthenticatedException
import android.view.WindowManager
import androidx.biometric.BiometricManager
import androidx.biometric.BiometricManager.Authenticators.BIOMETRIC_STRONG
import androidx.biometric.BiometricManager.Authenticators.DEVICE_CREDENTIAL
import androidx.biometric.BiometricPrompt
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.ContentCopy
import androidx.compose.material.icons.outlined.Delete
import androidx.compose.material.icons.outlined.Edit
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.Icon
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.input.VisualTransformation
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.SecureFlagPolicy
import androidx.fragment.app.FragmentActivity
import java.security.KeyStore
import java.security.MessageDigest
import java.security.SecureRandom
import java.util.Base64
import javax.crypto.Cipher
import javax.crypto.KeyGenerator
import javax.crypto.SecretKey
import javax.crypto.spec.GCMParameterSpec
import javax.crypto.spec.SecretKeySpec
import kotlin.coroutines.resume
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.suspendCancellableCoroutine
import kotlinx.coroutines.withContext

/*
 * 密码: an optional password per website / App, kept in this device's Keystore.
 *
 * - Never in Account / AtlasData, so never in the data file, backup export, widget, share card or logs.
 *   Whether an account has one is answered by PwVault.has(account id).
 * - 2.9: with 加密同步 on they also sync, end-to-end encrypted with the sync key in their own file (PwSync.kt).
 *   A password pulled from another device waits in the sealed sync book and moves into the Keystore the first time
 *   it is viewed or copied (that same fingerprint / screen-lock check encrypts it here).
 * - AES-256-GCM key in AndroidKeyStore (TEE, not StrongBox), user authentication required:
 *   API 30+: for every single use (timeout 0, fingerprint / face of class 3 or the screen-lock PIN / pattern /
 *   password, BiometricPrompt with a CryptoObject); API 26-29: within 15 s of a screen-lock / class 3 check.
 *   Not invalidated by a new fingerprint (the screen lock opens it anyway); removing the screen lock destroys it.
 * - Sealed blobs live in their own file shared_prefs/atlas_pw.xml, left out of backup and device-to-device
 *   transfer (android:allowBackup="false" + res/xml/data_extraction_rules.xml). The Keystore key never leaves
 *   the device, so a copied blob is useless anyway. The account id is the GCM AAD: a blob only opens for its account.
 */

/** where the sealed blobs live (SharedPreferences in the app, a map in tests) */
interface PwBlobs {
  fun get(id: String): String?
  fun put(id: String, v: String): Boolean = putAll(mapOf(id to v))
  fun putAll(values: Map<String, String>): Boolean
  fun removeAll(ids: Collection<String>)
  fun clear()
  fun ids(): Set<String>
}

/** blob text: "<v>:" + base64(iv) + ":" + base64(ciphertext with GCM tag).
 *  v = 1: sealed with the old key atlas.pw.v1 (made StrongBox-first, #31); v = 3: the TEE key atlas.pw.v2.
 *  ("2:" is a CSV-imported record, see PwVault.imported.) KeystoreBox keeps writing v = 1 with its own key. */
object PwFormat {
  const val LEGACY = 1
  const val TEE = 3
  fun pack(iv: ByteArray, ct: ByteArray, v: Int = LEGACY): String =
    "$v:" + Base64.getEncoder().encodeToString(iv) + ":" + Base64.getEncoder().encodeToString(ct)
  /** the blob's key version, or null when it is not a well-formed blob */
  fun version(s: String?): Int? = if (unpack(s) == null) null else s!!.substringBefore(':').toInt()
  /** null for anything that is not a well-formed blob (12-byte IV, at least the 16-byte tag) */
  fun unpack(s: String?): Pair<ByteArray, ByteArray>? {
    val p = s?.split(':') ?: return null
    if (p.size != 3 || (p[0] != "$LEGACY" && p[0] != "$TEE")) return null
    val iv = runCatching { Base64.getDecoder().decode(p[1]) }.getOrNull() ?: return null
    val ct = runCatching { Base64.getDecoder().decode(p[2]) }.getOrNull() ?: return null
    return if (iv.size == 12 && ct.size >= 16) iv to ct else null
  }
}

/** the clipboard as SecretClip needs it */
interface ClipPort {
  fun set(text: String): Boolean
  /** what is on the clipboard now; null when it can't be read (Android 10+ in the background) */
  fun read(): String?
  fun clear()
}

/** A copied password is cleared after [ttlMs]. Only a SHA-256 of it is kept here, never the text. When the
 *  clipboard can't be read (background) it is cleared anyway; when it can and holds something else, it is left. */
class SecretClip(private val port: ClipPort, val ttlMs: Long = 30_000) {
  private var digest: ByteArray? = null
  private var at = 0L
  val pending: Boolean get() = digest != null
  fun copy(text: String, now: Long): Boolean {
    if (!port.set(text)) return false
    digest = sha(text); at = now
    return true
  }
  /** true when it cleared the clipboard */
  fun expire(now: Long): Boolean {
    val d = digest ?: return false
    if (now - at < ttlMs) return false
    digest = null
    val cur = port.read()
    if (cur != null && !MessageDigest.isEqual(sha(cur), d)) return false
    port.clear()
    return true
  }
  private fun sha(s: String) = MessageDigest.getInstance("SHA-256").digest(s.toByteArray())
}

private class PrefsBlobs(ctx: Context) : PwBlobs {
  private val p = ctx.getSharedPreferences(PwVault.FILE, Context.MODE_PRIVATE)
  override fun get(id: String) = p.getString(id, null)
  override fun putAll(values: Map<String, String>): Boolean = p.edit().apply {
    for ((id, blob) in values) putString(id, blob)
  }.commit()
  override fun removeAll(ids: Collection<String>) { p.edit().apply { ids.forEach { remove(it) } }.commit() }
  override fun clear() { p.edit().clear().commit() }
  override fun ids(): Set<String> = p.all.keys.toSet()
}

private class SystemClip(ctx: Context) : ClipPort {
  private val cm = ctx.applicationContext.getSystemService(Context.CLIPBOARD_SERVICE) as ClipboardManager
  override fun set(text: String): Boolean {
    val c = ClipData.newPlainText("密码", text)
    // ClipDescription.EXTRA_IS_SENSITIVE (Android 13+): no preview in the copy toast, kept out of keyboard history
    c.description.extras = PersistableBundle().apply { putBoolean("android.content.extra.IS_SENSITIVE", true) }
    return runCatching { cm.setPrimaryClip(c) }.isSuccess
  }
  override fun read(): String? = runCatching { cm.primaryClip?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.text?.toString() }.getOrNull()
  override fun clear() {
    runCatching { if (Build.VERSION.SDK_INT >= 28) cm.clearPrimaryClip() else cm.setPrimaryClip(ClipData.newPlainText("", "")) }
  }
}

object PwVault {
  const val FILE = "atlas_pw"
  /** 3.1 (#31): new passwords use a TEE-only key. Some StrongBox chips (e.g. Xiaomi 15 on Android 17) seal with
   *  AES-GCM + AAD but can't open again, and the old key was made StrongBox-first. The old key only opens old blobs. */
  private const val ALIAS = "atlas.pw.v2"
  private const val LEGACY_ALIAS = "atlas.pw.v1"
  private const val IMPORT_PREFIX = "csv."
  private const val GCM = "AES/GCM/NoPadding"
  /** API 26-29: how long one authentication opens the key */
  private const val LEGACY_SECONDS = 15
  private var blobs: PwBlobs? = null
  private var clip: SecretClip? = null
  /** bumped on every change, so rows that read has() recompose */
  var version by mutableIntStateOf(0); private set
  /** 2.8: an email (or 微信 / QQ / Facebook) card's own password is kept under "identity.<identity id>", so it can
   *  never share a slot (or a GCM AAD) with an account id. Same rules: this device only, never in the data. */
  fun identityKey(id: String) = "identity.$id"

  fun init(ctx: Context) {
    if (blobs == null) blobs = PrefsBlobs(ctx.applicationContext)
    if (clip == null) clip = SecretClip(SystemClip(ctx))
    PwSync.init(ctx); SavedConns.init(ctx)
  }
  private data class Imported(val group: String, val blob: String)
  private fun imported(raw: String?): Imported? {
    if (raw?.startsWith("2:") != true) return null
    val record = raw.split(':', limit = 3)
    if (record.size != 3 || !record[1].startsWith(IMPORT_PREFIX)) return null
    return Imported(record[1], record[2])
  }
  private fun inVault(id: String): Boolean {
    val raw = blobs?.get(id)
    return PwFormat.unpack(raw) != null || imported(raw)?.let { blobs?.get(it.group) != null } == true
  }

  /** saved here, or pulled from another device and not viewed yet */
  fun has(id: String): Boolean = inVault(id) || PwSync.pending(id) != null
  /** deleted by the user (or its entry is gone): the delete syncs to the other devices */
  fun delete(id: String) = delete(listOf(id))
  fun delete(ids: Collection<String>) {
    if (ids.isEmpty()) return
    removeLocal(ids); PwSync.noteDeleted(ids); version++
  }
  /** sync pulled a newer password or a delete for these ids: the old copy in the Keystore goes, has() / open() use the book */
  fun applySynced(changes: Map<String, PwItem>) {
    if (changes.isEmpty()) return
    removeLocal(changes.keys)
    version++
  }
  fun allIds(): Set<String> = blobs?.ids()?.filterNot { it.startsWith(IMPORT_PREFIX) }?.toSet() ?: emptySet()
  private fun removeLocal(ids: Collection<String>) {
    val vault = blobs ?: return
    val groups = ids.mapNotNull { imported(vault.get(it))?.group }.toSet()
    vault.removeAll(ids + unusedImportGroups(groups, ids))
  }
  private fun unusedImportGroups(groups: Set<String>, removed: Collection<String> = emptySet()): Set<String> {
    if (groups.isEmpty()) return emptySet()
    val vault = blobs ?: return emptySet()
    val liveGroups = (allIds() - removed.toSet()).mapNotNull { imported(vault.get(it))?.group }.toSet()
    return groups - liveGroups
  }
  /** passwords in the Keystore that the sync book doesn't hold yet (saved by an older build, or while sync was off) */
  fun unsynced(): List<String> = PwSync.unsynced(allIds().filter(::inVault))
  /** 加入同步: reads each one after authentication (one check per password on Android 11+) and adds it to the book */
  fun addToSync(act: FragmentActivity, done: (Int) -> Unit) {
    init(act)
    val ids = unsynced()
    var n = 0
    fun next(i: Int) {
      if (i >= ids.size) { done(n); return }
      val id = ids[i]
      openLocal(act, id, "加入同步（${i + 1}/${ids.size}）", onFailure = { done(n) }) { password ->
        PwSync.adopt(id, password); n++
        next(i + 1)
      }
    }
    next(0)
  }
  /** 清空全部数据 / the screen lock was removed: every blob and the key */
  fun deleteAll() {
    blobs?.clear()
    runCatching { keyStore().deleteEntry(ALIAS) }
    runCatching { keyStore().deleteEntry(LEGACY_ALIAS) }
    version++
  }

  private val perUse get() = Build.VERSION.SDK_INT >= 30
  private val authenticators get() = if (perUse) BIOMETRIC_STRONG or DEVICE_CREDENTIAL else AppLock.AUTHENTICATORS

  private fun keyStore() = KeyStore.getInstance("AndroidKeyStore").apply { load(null) }

  /** the key for [legacy] (old "1:" blobs, never created again) or the current TEE key (created on first use) */
  private fun key(legacy: Boolean = false): SecretKey {
    if (legacy) return keyStore().getKey(LEGACY_ALIAS, null) as? SecretKey ?: throw IllegalStateException("no legacy key")   // not KeyPermanentlyInvalidated: that would wipe the new blobs too
    (keyStore().getKey(ALIAS, null) as? SecretKey)?.let { return it }
    val b = KeyGenParameterSpec.Builder(ALIAS, KeyProperties.PURPOSE_ENCRYPT or KeyProperties.PURPOSE_DECRYPT)
      .setBlockModes(KeyProperties.BLOCK_MODE_GCM)
      .setEncryptionPaddings(KeyProperties.ENCRYPTION_PADDING_NONE)
      .setKeySize(256)
      .setUserAuthenticationRequired(true)
      .setInvalidatedByBiometricEnrollment(false)
    if (Build.VERSION.SDK_INT >= 30) b.setUserAuthenticationParameters(0, KeyProperties.AUTH_BIOMETRIC_STRONG or KeyProperties.AUTH_DEVICE_CREDENTIAL)
    else b.setUserAuthenticationValidityDurationSeconds(LEGACY_SECONDS)
    // deliberately not StrongBox (#31): the TEE is hardware-backed too and works the same on every phone
    return KeyGenerator.getInstance(KeyProperties.KEY_ALGORITHM_AES, "AndroidKeyStore").apply { init(b.build()) }.generateKey()
  }

  private fun available(ctx: Context) =
    runCatching { BiometricManager.from(ctx).canAuthenticate(authenticators) == BiometricManager.BIOMETRIC_SUCCESS }.getOrDefault(false)

  /** a cipher ready to use after authentication, or null (the message is already shown) */
  private fun cipher(mode: Int, iv: ByteArray?, legacy: Boolean = false): Cipher? {
    return try {
      val k = key(legacy)
      Cipher.getInstance(GCM).apply { if (iv == null) init(mode, k) else init(mode, k, GCMParameterSpec(128, iv)) }
    } catch (e: KeyPermanentlyInvalidatedException) {
      // the screen lock was removed (or reset): the key is gone for good, and so is every password sealed with it
      deleteAll(); Store.show("系统锁屏改过，本机保存的密码已失效，请重新添加"); null
    } catch (e: UserNotAuthenticatedException) {
      // API 26-29: a class 2 face unlock doesn't open Keystore keys
      Store.show("请用指纹或锁屏密码验证"); null
    } catch (e: Exception) {
      Store.show("无法使用系统钥匙串"); null
    }
  }

  /** authenticates, then runs [use] with a cipher the Keystore accepts. Per use on API 30+ (CryptoObject). */
  private fun withCipher(act: FragmentActivity, title: String, mode: Int, iv: ByteArray?, onFailure: () -> Unit = {}, legacy: Boolean = false, use: (Cipher) -> Unit) {
    if (!available(act)) { Store.show("请先在系统设置中设置锁屏密码"); onFailure(); return }
    if (perUse) {
      val c = cipher(mode, iv, legacy) ?: return onFailure()
      AppLock.authenticateWith(act, title, BiometricPrompt.CryptoObject(c), authenticators) { r ->
        val authorized = r?.cryptoObject?.cipher
        if (authorized != null) use(authorized) else onFailure()
      }
    } else {
      AppLock.authenticateWith(act, title, null, authenticators) { r ->
        val authorized = r?.let { cipher(mode, iv, legacy) }
        if (authorized != null) use(authorized) else onFailure()
      }
    }
  }

  private fun seal(c: Cipher, id: String, plain: ByteArray): String {
    c.updateAAD(id.toByteArray(Charsets.UTF_8))
    val ciphertext = c.doFinal(plain)
    return PwFormat.pack(c.iv, ciphertext, PwFormat.TEE)
  }

  private suspend fun sealAfterVerification(act: FragmentActivity, title: String, id: String, plain: ByteArray): String? =
    suspendCancellableCoroutine { cont ->
      withCipher(act, title, Cipher.ENCRYPT_MODE, null, onFailure = { if (cont.isActive) cont.resume(null) }) { c ->
        if (cont.isActive) cont.resume(runCatching { seal(c, id, plain) }.getOrNull())
      }
    }

  private fun writeNew(vault: PwBlobs, records: Map<String, String>): Boolean {
    if (!runCatching { vault.putAll(records) }.getOrDefault(false)) {
      // SharedPreferences can update memory even when its disk write fails.
      vault.removeAll(records.keys)
      return false
    }
    version++
    return true
  }

  /** Seals all new passwords before writing any of them. Each cipher uses the platform's normal authentication. */
  suspend fun storeNew(act: FragmentActivity, passwords: Map<String, String>, canCommit: () -> Boolean): Boolean {
    if (passwords.isEmpty()) return true
    init(act)
    val vault = blobs ?: return false
    val sealed = mutableMapOf<String, String>()
    for ((id, password) in passwords) {
      if (!canCommit()) return false
      val title = if (passwords.size == 1) "保存密码" else "保存密码（${sealed.size + 1}/${passwords.size}）"
      sealed[id] = sealAfterVerification(act, title, id, password.toByteArray(Charsets.UTF_8)) ?: return false
    }
    return canCommit() && writeNew(vault, sealed)
  }

  /** A CSV uses one verification to wrap a random batch key. Opening any record still requires Keystore authorization. */
  suspend fun storeImported(act: FragmentActivity, passwords: Map<String, String>, canCommit: () -> Boolean): Boolean {
    if (passwords.isEmpty()) return true
    init(act)
    val vault = blobs ?: return false
    val group = IMPORT_PREFIX + newID()
    val bytes = ByteArray(32).also { SecureRandom().nextBytes(it) }
    try {
      val wrapped = sealAfterVerification(act, "导入密码", group, bytes) ?: return false
      if (!canCommit()) return false
      val records = withContext(Dispatchers.Default) {
        runCatching {
          val batchKey = SecretKeySpec(bytes, "AES")
          val entries = passwords.mapValues { (id, password) ->
            val c = Cipher.getInstance(GCM).apply { init(Cipher.ENCRYPT_MODE, batchKey) }
            "2:$group:${seal(c, id, password.toByteArray(Charsets.UTF_8))}"
          }
          entries + (group to wrapped)
        }.getOrNull()
      } ?: return false
      return canCommit() && writeNew(vault, records)
    } finally { bytes.fill(0) }
  }

  /** seals and stores [pw] for account [id] (asks for authentication). done(true) once it is stored. */
  fun save(act: FragmentActivity, id: String, pw: String, done: (Boolean) -> Unit) {
    init(act)
    // the key is made before the prompt, so a phone without a screen lock is told so up front
    if (runCatching { key() }.isFailure) { Store.show("请先在系统设置中设置锁屏密码"); done(false); return }
    withCipher(act, "保存密码", Cipher.ENCRYPT_MODE, null, onFailure = { done(false) }) { c ->
      val vault = blobs
      val previous = imported(vault?.get(id))?.group
      val ok = runCatching { vault?.put(id, seal(c, id, pw.toByteArray(Charsets.UTF_8))) == true }.getOrDefault(false)
      if (ok) {
        if (previous != null) vault?.removeAll(unusedImportGroups(setOf(previous)))
        PwSync.noteSaved(id, pw)
      }
      version++
      if (!ok) Store.show("保存失败")
      done(ok)
    }
  }

  /** opens account [id]'s password after authentication; [got] only runs on success */
  fun open(act: FragmentActivity, id: String, title: String, got: (String) -> Unit) {
    init(act)
    if (inVault(id)) {
      openLocal(act, id, title, got = got)
    } else {
      // from another device: shown after the same check, and moved into this device's Keystore with it
      val p = PwSync.pending(id) ?: return
      withCipher(act, title, Cipher.ENCRYPT_MODE, null) { c ->
        runCatching { blobs?.put(id, seal(c, id, p.toByteArray(Charsets.UTF_8))) }
        version++
        got(p)
      }
    }
  }

  private fun openLocal(act: FragmentActivity, id: String, title: String, onFailure: () -> Unit = {}, got: (String) -> Unit) {
    val raw = blobs?.get(id)
    val entry = imported(raw)
    val wrappedId = entry?.group ?: id
    val wrapped = if (entry == null) raw else blobs?.get(wrappedId)
    val (iv, ct) = PwFormat.unpack(wrapped) ?: return onFailure()
    val legacy = PwFormat.version(wrapped) == PwFormat.LEGACY
    withCipher(act, title, Cipher.DECRYPT_MODE, iv, onFailure = onFailure, legacy = legacy) { c ->
      runCatching {
        c.updateAAD(wrappedId.toByteArray(Charsets.UTF_8))
        val plain = c.doFinal(ct)
        if (entry == null) String(plain, Charsets.UTF_8) else try {
          val (recordIv, recordCt) = requireNotNull(PwFormat.unpack(entry.blob))
          val record = Cipher.getInstance(GCM).apply {
            init(Cipher.DECRYPT_MODE, SecretKeySpec(plain, "AES"), GCMParameterSpec(128, recordIv))
            updateAAD(id.toByteArray(Charsets.UTF_8))
          }
          String(record.doFinal(recordCt), Charsets.UTF_8)
        } finally { plain.fill(0) }
      }.onSuccess(got).onFailure {
        // #31: an old blob the StrongBox key can't open. The user did just verify, so a copy in the sync book may
        // be shown; either way the next save (修改) puts it under the TEE key.
        val synced = if (legacy && entry == null) PwSync.pending(id) else null
        when {
          synced != null -> { blobs?.removeAll(listOf(id)); version++; got(synced) }
          legacy -> { Store.show("这台手机解不开之前保存的密码，请点「修改」重新保存一次"); onFailure() }
          else -> { Store.show("无法解开这个密码"); onFailure() }
        }
      }
    }
  }

  /** copies to the clipboard (sensitive) and clears it 30 s later */
  fun copy(ctx: Context, pw: String) {
    init(ctx)
    val c = clip ?: return
    if (!c.copy(pw, System.currentTimeMillis())) { Store.show("复制失败"); return }
    Store.show("已复制密码 · 30 秒后自动清除")
    Store.scope.launch { delay(c.ttlMs + 300); c.expire(System.currentTimeMillis()) }
  }
  /** back in the foreground: a clear that was due while away happens now */
  fun checkClipboard() { clip?.expire(System.currentTimeMillis()) }
}

/** 密码 on the account detail: 添加密码 / •••••• with 显示, 复制, 修改, 删除. */
@Composable
fun PasswordSection(accountId: String) {
  val ctx = LocalContext.current
  val act = ctx.fragmentActivity()
  val has = remember(PwVault.version, accountId) { PwVault.init(ctx); PwVault.has(accountId) }
  var shown by remember { mutableStateOf<String?>(null) }
  var editing by remember { mutableStateOf(false) }
  var askDelete by remember { mutableStateOf(false) }
  val hap = haptics()
  // hidden again as soon as the app leaves the front (also before the app-switcher thumbnail)
  LaunchedEffect(AppLock.resumed) { if (!AppLock.resumed) shown = null }
  LaunchedEffect(has) { if (!has) shown = null }
  // no screenshots / screen recording / app-switcher picture while it is on screen
  val secure = shown != null
  DisposableEffect(secure, act) {
    val w = act?.window
    if (secure) w?.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
    onDispose { if (secure) w?.clearFlags(WindowManager.LayoutParams.FLAG_SECURE) }
  }
  SectionLabel("密码")
  Column(Modifier.padding(horizontal = 20.dp).fillMaxWidth().glass(RoundedCornerShape(16.dp))) {
    if (!has) {
      Row(Modifier.fillMaxWidth().press(0.98f) { editing = true }.padding(horizontal = 14.dp, vertical = 14.dp), verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Outlined.Lock, null, Modifier.size(18.dp), tint = pal.accent)
        Spacer(Modifier.width(10.dp))
        T("添加密码", 16f, FontWeight.SemiBold, pal.accent, Modifier.weight(1f))
      }
    } else {
      Row(Modifier.fillMaxWidth().padding(start = 14.dp, end = 6.dp, top = 6.dp, bottom = 6.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(shown ?: "••••••••", Modifier.weight(1f), fontFamily = if (shown != null) FontFamily.Monospace else null, color = pal.primary, maxLines = 3)
        PwIcon(if (shown != null) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility, if (shown != null) "隐藏密码" else "显示密码") {
          if (shown != null) shown = null else act?.let { PwVault.open(it, accountId, "查看密码") { p -> shown = p } }
        }
        PwIcon(Icons.Outlined.ContentCopy, "复制密码") {
          val s = shown
          if (s != null) { PwVault.copy(ctx, s); hap(CONFIRM) }
          else act?.let { PwVault.open(it, accountId, "复制密码") { p -> PwVault.copy(ctx, p); hap(CONFIRM) } }
        }
        PwIcon(Icons.Outlined.Edit, "修改密码") { shown = null; editing = true }
        PwIcon(Icons.Outlined.Delete, "删除密码", destructive = true) { askDelete = true }
      }
    }
  }
  T("存在这台设备的系统钥匙串里，查看要验证指纹、面部或锁屏密码；开着加密同步时会端到端加密同步到你的其他设备（网页版看不到），不备份、不导出。", 12f, color = pal.tertiary,
    modifier = Modifier.fillMaxWidth().padding(horizontal = 36.dp).padding(top = 6.dp))
  if (editing && !AppLock.blocking) PasswordDialog(has, { editing = false }) { pw ->
    act?.let { PwVault.save(it, accountId, pw) { ok -> if (ok) { editing = false; Store.show(if (has) "已修改密码" else "已保存密码") } } }
  }
  if (askDelete) Confirm("删除这个密码？", (if (Sync.on) "开了同步的其他设备上也会一起删除，" else "只删除保存的密码，") + "不影响你在那个网站上的账号。", "删除", { askDelete = false }) {
    PwVault.delete(accountId); shown = null; Store.show("已删除密码")
  }
}

@Composable
private fun PwIcon(icon: androidx.compose.ui.graphics.vector.ImageVector, label: String, destructive: Boolean = false, fn: () -> Unit) {
  Icon(icon, label, Modifier.press(0.9f) { fn() }.padding(9.dp).size(20.dp), tint = if (destructive) pal.red else pal.accent)
}

/** enter a new password. The dialog is its own window: FLAG_SECURE there too. Text stays in this dialog only. */
@Composable
private fun PasswordDialog(replacing: Boolean, onDismiss: () -> Unit, onSave: (String) -> Unit) {
  var text by remember { mutableStateOf("") }
  var visible by remember { mutableStateOf(false) }
  DisposableEffect(Unit) { onDispose { text = "" } }
  GlassAlertDialog(onDismissRequest = onDismiss, title = { Text(if (replacing) "修改密码" else "添加密码") },
    properties = DialogProperties(securePolicy = SecureFlagPolicy.SecureOn),
    text = {
      Column {
        OutlinedTextField(text, { text = it }, Modifier.fillMaxWidth(), singleLine = true, label = { Text("密码") },
          visualTransformation = if (visible) VisualTransformation.None else PasswordVisualTransformation(),
          keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false),
          trailingIcon = {
            Icon(if (visible) Icons.Outlined.VisibilityOff else Icons.Outlined.Visibility, if (visible) "隐藏" else "显示",
              Modifier.press(0.9f) { visible = !visible }.padding(8.dp))
          })
        T("保存时需要验证一次；开着加密同步时会加密同步到你的其他设备。", 12f, color = pal.secondary, modifier = Modifier.padding(top = 8.dp))
      }
    },
    confirmButton = { TextButton({ if (text.isNotEmpty()) onSave(text) }, enabled = text.isNotEmpty()) { Text("保存") } },
    dismissButton = { TextButton(onDismiss) { Text("取消") } })
}
