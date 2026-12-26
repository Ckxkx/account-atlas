package dev.huichen.atlas

import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.padding
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import java.io.ByteArrayOutputStream
import java.io.InputStream
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private fun InputStream.readCSV(): ByteArray {
  val buffer = ByteArray(8192)
  val out = ByteArrayOutputStream()
  while (true) {
    val count = read(buffer)
    if (count < 0) return out.toByteArray()
    if (out.size() + count > PasswordCSV.MAX_BYTES) throw PasswordCSV.Invalid("请选择 8 MB 以内的 CSV 文件")
    out.write(buffer, 0, count)
  }
}

@Composable
internal fun CSVImportPage() {
  val ctx = LocalContext.current
  val scope = rememberCoroutineScope()
  var rows by remember { mutableStateOf<List<CSVLogin>>(emptyList()) }
  var status by remember { mutableStateOf<String?>(null) }
  var reading by remember { mutableStateOf(false) }
  var saving by remember { mutableStateOf(false) }
  val existing = Store.data.accounts
  val plan = remember(rows, existing, Store.cats) {
    rows.takeIf { it.isNotEmpty() }?.let { PasswordCSV.plan(it, existing) { row -> Store.catOr(categoryFor(row.name, row.domain)) } }
  }
  BackHandler(enabled = saving) {}
  val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
    if (uri != null) {
      reading = true; rows = emptyList(); status = null
      scope.launch {
        try {
          val parsed = withContext(Dispatchers.IO) {
            runCatching {
              val data = ctx.contentResolver.openInputStream(uri)?.use { it.readCSV() } ?: error("Unreadable file")
              PasswordCSV.parse(data)
            }
          }
          parsed.onSuccess { rows = it }.onFailure { status = (it as? PasswordCSV.Invalid)?.message ?: "文件读不出来，请重新选择" }
        } finally { reading = false }
      }
    }
  }

  fun save(current: PasswordCSV.Plan) {
    if (saving || Store.sandbox || current.accounts.isEmpty()) return
    val act = ctx.fragmentActivity() ?: return
    val route = Store.routes.lastOrNull()?.takeIf { it.route == Route.ImportPasswords } ?: return
    fun visible() = Store.routes.lastOrNull()?.key == route.key
    fun canCommit() = visible() && !Store.sandbox && Store.data.accounts == existing
    saving = true; status = null
    scope.launch {
      try {
        if (!PwVault.storeImported(act, current.passwords, ::canCommit)) {
          if (visible()) status = if (Store.data.accounts != existing) "账号列表有变动，请重新确认导入数量" else "密码未保存，请完成系统验证后重试"
          return@launch
        }
        if (!canCommit()) return@launch
        Store.unhideApps(current.accounts.map { it.name })
        Store.mutate { it.copy(accounts = it.accounts + current.accounts) }
        PwSync.noteSaved(current.passwords)
        val passwordIds = current.passwords.keys.toList()
        val message = "已导入 ${current.accounts.size} 条账号"
        Store.show(message, "撤销") {
          Store.undo()
          PwVault.delete(passwordIds.filter { Store.account(it) == null })
        }
        rows = emptyList(); status = message
      } finally { saving = false }
    }
  }

  Column {
    SheetBar(if (saving) null else "返回", "导入密码 CSV", null, leftIcon = true)
    FormScroll {
      FormGroup(footer = "支持 KeePass、KeePassXC、Bitwarden、1Password 和浏览器导出的登录 CSV。文件通常含有明文密码，请妥善处理原文件。") {
        val open: (() -> Unit)? = if (reading || saving || Store.sandbox) null else ({
          AppLock.expectReturn()
          picker.launch(arrayOf("*/*"))
        })
        SettingRow(null, "选择 CSV 文件", color = if (open == null) pal.tertiary else pal.accent, onClick = open)
        if (reading) CircularProgressIndicator(Modifier.padding(16.dp))
      }
      plan?.let { current ->
        FormGroup(footer = "账号会追加到「全部 App」。密码会在系统验证后保存在设备的密码库中，开启加密同步时随密码库同步。") {
          SettingRow(null, "新增账号", trailing = { T(current.accounts.size.toString(), 16f, color = pal.secondary) })
          Divider()
          SettingRow(null, "附带密码", trailing = { T(current.passwords.size.toString(), 16f, color = pal.secondary) })
          Divider()
          SettingRow(null, "重复跳过", trailing = { T(current.skipped.toString(), 16f, color = pal.secondary) })
          Divider()
          val submit: (() -> Unit)? = if (saving || current.accounts.isEmpty() || Store.sandbox) null else ({ save(current) })
          SettingRow(null, if (saving) "正在导入…" else "导入账号", color = if (submit == null) pal.tertiary else pal.accent, onClick = submit)
        }
      }
      status?.let { T(it, 14f, color = pal.secondary, modifier = Modifier.padding(horizontal = 32.dp, vertical = 12.dp)) }
    }
  }
}
