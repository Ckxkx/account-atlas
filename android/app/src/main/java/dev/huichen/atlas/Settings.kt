package dev.huichen.atlas

import android.text.format.DateUtils
import androidx.activity.compose.BackHandler
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.foundation.border
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Brush
import androidx.compose.material.icons.automirrored.filled.OpenInNew
import androidx.compose.material.icons.filled.Apps
import androidx.compose.material.icons.filled.Cloud
import androidx.compose.material.icons.filled.Code
import androidx.compose.material.icons.filled.Contrast
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material.icons.filled.PersonOff
import androidx.compose.material.icons.filled.Storage
import androidx.compose.material.icons.filled.Timer
import androidx.compose.material.icons.filled.TouchApp
import androidx.compose.material.icons.filled.Update
import androidx.compose.material.icons.filled.ViewCarousel
import androidx.compose.material.icons.filled.VisibilityOff
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.ui.zIndex
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.draw.drawBehind
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.key
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.animation.core.animate
import androidx.compose.animation.core.Spring
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.slideInHorizontally
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.DragHandle
import androidx.compose.material.icons.filled.Email
import androidx.compose.material.icons.filled.SimCard
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Cloud
import androidx.compose.material.icons.outlined.CloudSync
import androidx.compose.material.icons.outlined.Apps
import androidx.compose.material.icons.outlined.Contrast
import androidx.compose.material.icons.outlined.DeleteOutline
import androidx.compose.material.icons.outlined.Download
import androidx.compose.material.icons.outlined.ErrorOutline
import androidx.compose.material.icons.outlined.NewReleases
import androidx.compose.material.icons.outlined.PlaylistAdd
import androidx.compose.material.icons.outlined.PlaylistRemove
import androidx.compose.material.icons.outlined.SwapVert
import androidx.compose.material.icons.outlined.Folder
import androidx.compose.material.icons.outlined.School
import androidx.compose.material.icons.outlined.PersonOff
import androidx.compose.material.icons.outlined.Restore
import androidx.compose.material.icons.outlined.Share
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.Upload
import androidx.compose.material.icons.outlined.Lock
import androidx.compose.material.icons.outlined.Timer
import androidx.compose.material.icons.outlined.Update
import androidx.compose.material.icons.outlined.Code
import androidx.compose.material.icons.outlined.Visibility
import androidx.compose.material.icons.outlined.VisibilityOff
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.DialogProperties
import androidx.compose.ui.window.SecureFlagPolicy
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import java.time.LocalDate
import kotlin.math.roundToInt

@Composable
fun SettingRow(icon: ImageVector?, title: String, color: Color? = null, trailing: (@Composable () -> Unit)? = null, chevron: Boolean = false, onClick: (() -> Unit)? = null) {
  Row(Modifier.fillMaxWidth().then(if (onClick != null) Modifier.press(1f, onClick = onClick) else Modifier).padding(horizontal = 16.dp, vertical = 13.dp),
    verticalAlignment = Alignment.CenterVertically) {
    if (icon != null) { Icon(icon, null, Modifier.size(22.dp), tint = color ?: pal.accent); Spacer(Modifier.width(14.dp)) }
    T(title, 17f, color = color ?: pal.primary, modifier = Modifier.weight(1f))
    trailing?.invoke()
    if (chevron) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = pal.tertiary)
  }
}

fun syncStatus(): String = when (Sync.state) {
  "off" -> "未开启"; "syncing" -> "同步中…"; "error" -> "出错了"
  else -> if (Sync.at > 0) "已同步 " + DateUtils.getRelativeTimeSpanString(Sync.at.toLong(), System.currentTimeMillis(), DateUtils.MINUTE_IN_MILLIS) else "已开启"
}

/** 我的 (3.0, like iOS SettingsSheet(inTab: true)): a tab of its own instead of a sheet behind ⋯. Up top the star-map
 *  hero card (avatar, nickname, numbers, 分享) and the 年报 strip, then settings-style groups; 备份与恢复 and the other
 *  rarely used pages are one level down. */
@Composable
fun MeScreen() {
  var page by rememberSaveable { mutableStateOf("main") }
  BackHandler(enabled = page != "main" && Store.routes.isEmpty()) { page = "main" }
  AnimatedContent(page, transitionSpec = {
    if (targetState != "main") (slideInHorizontally(calm()) { it } + fadeIn()) togetherWith (slideOutHorizontally(calm()) { -it / 3 } + fadeOut())
    else (slideInHorizontally(calm()) { -it / 3 } + fadeIn()) togetherWith (slideOutHorizontally(calm()) { it } + fadeOut())
  }, label = "me") { p ->
    if (p == "main") MeMain { page = it }
    else Box(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars).padding(bottom = 64.dp)) {
      when (p) {
        "sync" -> SyncPage(active = page == "sync") { page = "main" }
        "order" -> OrderPage { page = "main" }
        "cats" -> CategoriesPage { page = "main" }
        "update" -> UpdatePage { page = "main" }
        "backup" -> BackupPage { page = "main" }
      }
    }
  }
}

/** a list row in the Settings style: white symbol on a small coloured squircle, then the title */
@Composable
fun MeRow(icon: ImageVector, title: String, color: String, trailing: (@Composable () -> Unit)? = null, chevron: Boolean = false, out: Boolean = false,
          enabled: Boolean = true, onClick: (() -> Unit)? = null) {
  Row(Modifier.fillMaxWidth().then(if (onClick != null) Modifier.press(1f, enabled = enabled, onClick = onClick) else Modifier).padding(horizontal = 16.dp).height(50.dp),
    verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.size(29.dp).clip(RoundedCornerShape(7.dp)).background(Brush.verticalGradient(listOf(hex(color).copy(alpha = 0.85f), hex(color)))), contentAlignment = Alignment.Center) {
      Icon(icon, null, Modifier.size(18.dp), tint = Color.White)
    }
    Spacer(Modifier.width(12.dp))
    T(title, 17f, color = if (enabled) pal.primary else pal.tertiary, modifier = Modifier.weight(1f), lines = 1)
    trailing?.invoke()
    if (chevron) Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = pal.tertiary)
    if (out) Icon(Icons.AutoMirrored.Filled.OpenInNew, null, Modifier.size(16.dp), tint = pal.tertiary)
  }
}

@Composable
private fun MeSwitch(on: Boolean, enabled: Boolean = true, onChange: (Boolean) -> Unit) =
  Switch(on, onChange, enabled = enabled, colors = SwitchDefaults.colors(checkedTrackColor = hex("#34c759"), checkedThumbColor = Color.White, checkedBorderColor = Color.Transparent))

@Composable
fun MeMain(go: (String) -> Unit) {
  val ctx = LocalContext.current
  val act = ctx.fragmentActivity()
  val uri = LocalUriHandler.current
  var themeMenu by remember { mutableStateOf(false) }
  var iconMenu by remember { mutableStateOf(false) }
  var relockMenu by remember { mutableStateOf(false) }
  var appIcon by remember { mutableStateOf(AppIcon.current(ctx)) }
  val ry = YearReports.defaultYear(LocalDate.now())
  Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState())) {
    Spacer(Modifier.windowInsetsPadding(WindowInsets.statusBars).height(16.dp))
    LargeTitle("我的")
    Column(Modifier.padding(horizontal = 16.dp).padding(top = 14.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
      MeHero { Store.push(Route.Share) }
      Box(Modifier.press(0.97f) { YearReportUI.open = ry }) { MeReportStrip(ry) }
    }
    // 隐私
    val lockOK = remember(AppLock.resumeTick) { AppLock.available(ctx) }
    FormGroup("隐私", if (!lockOK) "账号默认打码，卡片上的眼睛可以临时显示。应用锁要先在系统设置中设置锁屏密码。"
      else "账号默认打码，卡片上的眼睛可以临时显示，App 退到后台会重新打码。应用锁开启后，打开账号星图和查看完整账号要验证指纹、面部或锁屏密码。") {
      // 2.6: with the 应用锁 on, showing every value (turning this off) asks for authentication first
      val setMask: (Boolean) -> Unit = { v -> if (v) Store.putMask(true) else AppLock.reveal(act) { Store.putMask(false) } }
      MeRow(Icons.Filled.VisibilityOff, "默认隐藏账号", "#5e5ce6", trailing = { MeSwitch(Store.maskValues) { setMask(it) } }) { setMask(!Store.maskValues) }
      Divider(54)
      MeRow(Icons.Filled.PersonOff, "隐藏用户名", "#8e8e93", trailing = { MeSwitch(Store.hideNames) { Store.putHideNames(it) } }) { Store.putHideNames(!Store.hideNames) }
      Divider(54)
      MeRow(Icons.Filled.Lock, "应用锁", "#30b158", enabled = lockOK || AppLock.enabled, trailing = {
        MeSwitch(AppLock.enabled, lockOK || AppLock.enabled) { on -> act?.let { AppLock.setEnabled(it, on) } }
      }) { if (lockOK || AppLock.enabled) act?.let { AppLock.setEnabled(it, !AppLock.enabled) } }
      if (AppLock.enabled) {
        Divider(54)
        Box {
          MeRow(Icons.Filled.Timer, "重新锁定", "#30b158", trailing = { T(AppLock.relockLabel(), 17f, color = pal.secondary) }) { relockMenu = true }
          RowMenu(relockMenu, { relockMenu = false }) {
            AppLock.RELOCK.forEach { (sec, n) -> DropdownMenuItem({ Text(if (sec == 0) "立即" else "离开 $n 后") }, { relockMenu = false; AppLock.setRelock(sec) }) }
          }
        }
      }
    }
    // 外观与整理
    FormGroup("外观与整理") {
      Box {
        MeRow(Icons.Filled.Contrast, "外观", "#0a84ff", trailing = { T(mapOf("dark" to "深色", "light" to "浅色", "system" to "跟随系统")[Store.theme] ?: "深色", 17f, color = pal.secondary) }) { themeMenu = true }
        RowMenu(themeMenu, { themeMenu = false }) {
          listOf("dark" to "深色", "light" to "浅色", "system" to "跟随系统").forEach { (k, n) ->
            DropdownMenuItem({ Text(n) }, { themeMenu = false; Store.putTheme(k) })
          }
        }
      }
      Divider(54)
      // 2.7 可更换图标 (launcher may take a few seconds to redraw the home-screen icon)
      Box {
        MeRow(Icons.Filled.Apps, "App 图标", "#ff9f0a", trailing = { T(AppIcon.options.toMap()[appIcon] ?: "星轨", 17f, color = pal.secondary) }) { iconMenu = true }
        RowMenu(iconMenu, { iconMenu = false }) {
          AppIcon.options.forEach { (k, n) ->
            DropdownMenuItem({ Text(n) }, { iconMenu = false; AppIcon.set(ctx, k); appIcon = AppIcon.current(ctx) })
          }
        }
      }
      Divider(54)
      MeRow(Icons.Filled.ViewCarousel, "卡片顺序", "#ff375f", chevron = true) { go("order") }
      Divider(54)
      MeRow(Icons.Filled.Folder, "分类管理", "#64d2ff", chevron = true) { go("cats") }
    }
    // 数据
    FormGroup("数据") {
      MeRow(Icons.Filled.Cloud, "加密同步", "#0a84ff", trailing = { T(syncStatus(), 15f, color = pal.secondary, lines = 1) }, chevron = true) { go("sync") }
      Divider(54)
      MeRow(Icons.Filled.Storage, "备份与恢复", "#8e8e93", chevron = true) { go("backup") }
    }
    // 帮助与关于
    FormGroup("帮助与关于", "新版本在蓝奏云下载，密码 0874，直接覆盖安装，数据不会丢失。") {
      val ver = remember { runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() }
      MeRow(Icons.Filled.TouchApp, "操作演示", "#bf5af2") { Tour.start(firstRun = false) }
      Divider(54)
      // 软件更新: its own page (checks when opened; 自动检查更新 is there too)
      MeRow(Icons.Filled.Update, "软件更新", "#30b158", trailing = { if (ver != null) T(ver, 15f, color = pal.secondary) }, chevron = true) { go("update") }
      Divider(54)
      MeRow(Icons.Filled.Download, "下载新版本", "#0a84ff", out = true) { runCatching { uri.openUri("https://wwbsj.lanzoup.com/b01i61dn1a") } }
      Divider(54)
      MeRow(Icons.Filled.Code, "源代码", "#1d1d1f", out = true) { runCatching { uri.openUri("https://github.com/Ckxkx/account-atlas") } }
    }
    Column(Modifier.fillMaxWidth().padding(top = 24.dp, start = 24.dp, end = 24.dp), horizontalAlignment = Alignment.CenterHorizontally) {
      T("账号星图", 13f, FontWeight.SemiBold, pal.secondary)
      T("数据只在本机和你自己的私有 Gist / WebDAV · 密码存本机系统钥匙串", 11f, color = pal.tertiary, modifier = Modifier.padding(top = 4.dp), align = TextAlign.Center)
    }
    Spacer(Modifier.windowInsetsPadding(WindowInsets.navigationBars).height(110.dp))
  }
}

/** 我的 header: the user's own star map in miniature. A night panel tinted by the first card, the avatar and
 *  nickname, the first three identity cards fanned out like the wallet, the numbers that matter and 分享. */
@Composable
fun MeHero(share: () -> Unit) {
  val hap = haptics()
  val d = Store.realData()
  val ids = d.identities.filter { !it.isDemo }
  val accs = d.accounts.filter { it.demo != true }
  val first = accs.minOfOrNull { it.createdAt }
  val days = first?.let {
    val start = java.time.Instant.ofEpochMilli(it.toLong()).atZone(java.time.ZoneId.systemDefault()).toLocalDate()
    maxOf(1L, java.time.temporal.ChronoUnit.DAYS.between(start, LocalDate.now()))
  } ?: 0L
  val fan = (ids.filter { it.type == "email" } + ids.filter { it.type == "phone" } + ids.filter { it.isLogin }).take(3)
  val tint = hex(fan.firstOrNull()?.let { cardHex(it) } ?: "#5e5ce6")
  val name = Store.profile.nameText
  val shape = RoundedCornerShape(26.dp)
  Column(Modifier.fillMaxWidth().heightIn(min = 230.dp).clip(shape)
    .drawBehind {
      drawRect(Brush.verticalGradient(listOf(hex("#0b0b1a"), hex("#15122e"))))
      val c = Offset(size.width * 0.95f, size.height * 0.05f)
      drawCircle(Brush.radialGradient(listOf(tint.copy(alpha = 0.55f), Color.Transparent), c, 260.dp.toPx()), 260.dp.toPx(), c)
      val rnd = kotlin.random.Random(7)
      repeat(38) {
        val r = (0.4f + rnd.nextFloat() * 1.1f).dp.toPx()
        drawCircle(Color.White.copy(alpha = 0.15f + rnd.nextFloat() * 0.45f), r, Offset(rnd.nextFloat() * size.width, rnd.nextFloat() * size.height))
      }
    }
    .border(1.dp, Color.White.copy(alpha = 0.08f), shape).padding(18.dp)) {
    Row(verticalAlignment = Alignment.Top) {
      Row(Modifier.weight(1f).press(0.96f) { hap(TICK); Store.push(Route.Profile) }, verticalAlignment = Alignment.CenterVertically) {
        AvatarView(48.dp)
        Spacer(Modifier.width(11.dp))
        Column {
          T(name.ifEmpty { "给自己起个名字" }, 17f, FontWeight.Bold, Color.White.copy(alpha = if (name.isEmpty()) 0.75f else 1f), lines = 1)
          Row(verticalAlignment = Alignment.CenterVertically) {
            T(if (name.isEmpty()) "点这里换头像" else "我的星图", 12f, FontWeight.Medium, Color.White.copy(alpha = 0.55f))
            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, Modifier.size(14.dp), tint = Color.White.copy(alpha = 0.55f))
          }
        }
      }
      Spacer(Modifier.width(8.dp))
      MeFan(fan, Modifier.padding(top = 2.dp, end = 6.dp))
    }
    Spacer(Modifier.height(14.dp))
    if (accs.isEmpty()) T("还没有星星", 30f, FontWeight.ExtraBold, Color.White)
    else {
      Row(verticalAlignment = Alignment.Bottom) {
        T("${accs.size}", 36f, FontWeight.ExtraBold, Color.White)
        Spacer(Modifier.width(5.dp))
        T("个 App", 15f, FontWeight.Bold, Color.White.copy(alpha = 0.9f), Modifier.padding(bottom = 6.dp))
      }
      val bound = accs.flatMap { it.identityIds }.toSet().intersect(ids.map { it.id }.toSet()).size
      T("绑定在 $bound 个身份上 · 相伴 $days 天", 12f, FontWeight.Medium, Color.White.copy(alpha = 0.6f), Modifier.padding(top = 2.dp))
    }
    Spacer(Modifier.height(16.dp))
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.Bottom) {
      val logins = ids.count { it.isLogin }
      @Composable fun num(n: Int, l: String) = Column { T("$n", 19f, FontWeight.Bold, Color.White); T(l, 11f, FontWeight.Medium, Color.White.copy(alpha = 0.55f)) }
      @Composable fun bar() = Box(Modifier.padding(horizontal = 14.dp).width(1.dp).height(26.dp).background(Color.White.copy(alpha = 0.14f)))
      num(ids.count { it.type == "email" }, "邮箱")
      bar()
      num(ids.count { it.type == "phone" }, "手机号")
      if (logins > 0) { bar(); num(logins, loginGroupName(d).replace(" ", "")) }
      Spacer(Modifier.weight(1f).widthIn(min = 8.dp))
      val ok = accs.isNotEmpty()
      Row(Modifier.graphicsLayer { alpha = if (ok) 1f else 0.5f }.press(0.94f, enabled = ok) { hap(TICK); share() }.height(34.dp).clip(CircleShape).background(Color.White).padding(horizontal = 14.dp),
        verticalAlignment = Alignment.CenterVertically) {
        Icon(Icons.Outlined.Share, null, Modifier.size(16.dp), tint = Color.Black)
        Spacer(Modifier.width(5.dp))
        T("分享", 14f, FontWeight.SemiBold, Color.Black)
      }
    }
  }
}

/** up to three mini cards fanned like a hand of cards; dashed outlines when there are none yet */
@Composable
private fun MeFan(cards: List<Identity>, modifier: Modifier = Modifier) {
  Box(modifier.size(120.dp, 64.dp), contentAlignment = Alignment.BottomCenter) {
    if (cards.isEmpty()) {
      (0 until 3).forEach { k ->
        Box(Modifier.graphicsLayer { rotationZ = (k - 1) * 11f; transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0.5f, 1f); translationX = (k - 1) * 16.dp.toPx() }
          .size(74.dp, 48.dp).drawBehind {
            drawRoundRect(Color.White.copy(alpha = 0.25f), cornerRadius = androidx.compose.ui.geometry.CornerRadius(6.dp.toPx()),
              style = androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx(), pathEffect = androidx.compose.ui.graphics.PathEffect.dashPathEffect(floatArrayOf(4.dp.toPx(), 3.dp.toPx()))))
          })
      }
    } else {
      val n = cards.size
      cards.withIndex().reversed().forEach { (k, i) ->
        val c = k - (n - 1) / 2f
        Box(Modifier.graphicsLayer {
          rotationZ = c * 11f; transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0.5f, 1f)
          translationX = c * 16.dp.toPx(); translationY = kotlin.math.abs(c) * 3.dp.toPx()
          shadowElevation = 6.dp.toPx(); shape = CardShape(i.isPhone); clip = false
        }) { SmallCard(i, kindIcon(i), 74.dp, 48.dp) }
      }
    }
  }
}

/** the 年报 strip: one slim line, the report's own sunset gradient */
@Composable
private fun MeReportStrip(year: Int) {
  Row(Modifier.fillMaxWidth().height(62.dp).clip(RoundedCornerShape(20.dp))
    .background(Brush.horizontalGradient(listOf(hex("#3b1a7a"), hex("#c0306a"), hex("#ff8a00")))).padding(horizontal = 16.dp),
    verticalAlignment = Alignment.CenterVertically) {
    T("$year", 15f, FontWeight.Black, hex("#241046"), Modifier.clip(RoundedCornerShape(7.dp)).background(hex("#ffd60a")).padding(horizontal = 8.dp, vertical = 3.dp))
    Spacer(Modifier.width(12.dp))
    Column(Modifier.weight(1f)) {
      T("星图年报", 16f, FontWeight.Bold, Color.White)
      T(if (YearReports.inSeason(LocalDate.now())) "这一年你在哪里留下了账号" else "这一年到现在", 12f, FontWeight.Medium, Color.White.copy(alpha = 0.8f))
    }
    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, null, tint = Color.White.copy(alpha = 0.8f))
  }
}

/** 备份与恢复: export / import, the restore point, 示例数据 and 清空 — used now and then, so one level down */
@Composable
fun BackupPage(back: () -> Unit) {
  val ctx = LocalContext.current
  var askWipe by remember { mutableStateOf(false) }
  val act = ctx.fragmentActivity()
  // 2.6: what 导出 writes (encrypted or plain) is made first, then the file picker saves exactly that
  var pendingExport by remember { mutableStateOf<String?>(null) }
  var askExport by remember { mutableStateOf(false) }
  val exporter = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
    val text = pendingExport; pendingExport = null
    if (uri != null && text != null) runCatching { ctx.contentResolver.openOutputStream(uri)!!.use { it.write(text.toByteArray(Charsets.UTF_8)) } }
      .onSuccess { Store.show("备份已导出") }.onFailure { Store.show("导出失败") }
  }
  var pendingImport by remember { mutableStateOf<String?>(null) }
  var encImport by remember { mutableStateOf<String?>(null) }
  // a plain backup (as read from the file, or just decrypted) goes down the existing import path
  val importPlain: (String) -> Unit = { text ->
    when {
      Store.readBackup(text) == null -> Store.show("这不是账号星图的备份文件")
      // replacing what is there is asked first; the old data is kept as a restore point either way
      Store.data.identities.isNotEmpty() || Store.data.accounts.isNotEmpty() -> pendingImport = text
      Store.importBackup(text) -> back()
    }
  }
  var askDemo by remember { mutableStateOf(false) }
  var askRestore by remember { mutableStateOf(false) }
  val importer = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
    if (uri != null) {
      val text = runCatching { ctx.contentResolver.openInputStream(uri)!!.use { String(it.readBytes(), Charsets.UTF_8) } }.getOrNull()
      when {
        text == null -> Store.show("这不是账号星图的备份文件")
        BackupCrypto.isEnvelope(text) -> encImport = text   // 2.6: password-protected backup
        else -> importPlain(text)
      }
    }
  }
  Column {
    SheetBar("我的", "备份与恢复", null, onLeft = back, leftIcon = true)
    FormScroll {
      FormGroup(footer = "备份是 JSON 文件，和网页版、iOS 版通用。导入或清空前的数据会先存一份，可以在这里恢复。") {
        // 2.6: exporting always asks for the screen lock first (when the device has one), then for a password
        SettingRow(Icons.Outlined.Upload, "导出备份") { act?.let { AppLock.require(it, "导出备份") { askExport = true } } }
        Divider()
        SettingRow(Icons.Outlined.Download, "导入备份") { AppLock.expectReturn(); importer.launch(arrayOf("application/json", "text/plain", "application/octet-stream")) }
        Divider()
        SettingRow(Icons.Outlined.Download, "导入密码 CSV") { Store.push(Route.ImportPasswords) }
        Store.restoreTitle()?.let { t ->
          Divider()
          SettingRow(Icons.Outlined.Restore, t, trailing = {
            T(java.text.SimpleDateFormat("M月d日 HH:mm", java.util.Locale.CHINA).format(java.util.Date(Store.restoreAt)), 13f, color = pal.secondary)
          }) { askRestore = true }
        }
      }
      FormGroup(footer = when {
        Store.hasDemo -> null
        Sync.on -> "开着同步时不能载入示例。"
        Demo.hasReal(Store.data) -> "已经有自己的数据时不能载入示例，免得和真实数据混在一起。"
        else -> "加入几个虚构的邮箱、手机号和 App，看看星图长什么样。"
      }) {
        if (Store.hasDemo) SettingRow(Icons.Outlined.PlaylistRemove, "清除示例数据", color = pal.red) { Store.clearDemo() }
        else {
          val ok = Store.canLoadDemo
          SettingRow(Icons.Outlined.PlaylistAdd, "载入示例", color = if (ok) null else pal.tertiary) { if (ok) askDemo = true }
        }
      }
      FormGroup {
        SettingRow(Icons.Outlined.DeleteOutline, "清空全部数据", color = pal.red) { askWipe = true }
      }
    }
  }
  if (askWipe) Confirm("清空全部数据？",
    if (Sync.on) "所有邮箱、手机号和网站记录都会删除，开了同步的其他设备也会一起清空；这台设备上保存的密码也会删除。建议先导出备份。" else "所有邮箱、手机号、网站记录和这台设备上保存的密码都会删除。建议先导出备份。",
    "清空全部数据", { askWipe = false }) {
    Store.saveRestorePoint("wipe")
    PwSync.wipe(PwVault.allIds(), Sync.on)   // with sync on, the passwords go on the other devices too
    PwVault.deleteAll()   // 本机保存的密码 too (they were never in the restore point)
    Store.mutate("已清空") { it.copy(identities = emptyList(), accounts = emptyList()) }
    Store.setKind(Store.kind); back()
  }
  pendingImport?.let { text ->
    Confirm("导入备份？", "导入会替换现在的 ${Store.data.identities.size} 个身份和 ${Store.data.accounts.size} 个网站与 App。替换前的数据会先存一份，可以在「备份与恢复」里换回来。", "导入", { pendingImport = null }) {
      if (Store.importBackup(text)) back() else Store.show("这不是账号星图的备份文件")
    }
  }
  if (askExport) ExportDialog({ askExport = false }) { text ->
    askExport = false; pendingExport = text
    AppLock.expectReturn(); exporter.launch("账号备份-${LocalDate.now()}.json")
  }
  encImport?.let { env -> BackupPasswordDialog(env, { encImport = null }) { plain -> encImport = null; importPlain(plain) } }
  if (askDemo) Confirm("载入示例数据？", "会加入几个虚构的邮箱、手机号和 App，都带示例标记，「清除示例数据」只会删掉它们。", "载入", { askDemo = false }) {
    Store.loadDemo(); back()
  }
  if (askRestore) Confirm(Store.restoreTitle() ?: "恢复数据", "会把数据换回那时的样子。现在的数据也会先存一份，可以再换回来。", "恢复", { askRestore = false }) {
    Store.restore(); back()
  }
}

/** Long-press a row and drag it; the first card in each group shows first in the wallet. */
@Composable
fun OrderPage(backLabel: String = "我的", back: () -> Unit) {
  Column {
    SheetBar(backLabel, "卡片顺序", null, onLeft = back, leftIcon = true)
    FormScroll {
      // the hint goes under the last group that has cards
      val last = listOf("login", "phone", "email").firstOrNull { t -> Store.data.identities.any { it.type == t } }
      val hint = "长按拖动排序，排在第一位的卡会在卡包里最先出现。"
      OrderGroup("email", "邮箱", if (last == "email") hint else null)
      OrderGroup("phone", "手机号", if (last == "phone") hint else null)
      OrderGroup("login", loginGroupName(Store.data), if (last == "login") hint else null)
    }
  }
}

@Composable
fun OrderGroup(type: String, title: String, footer: String?) {
  val list = Store.data.identities.filter { it.type == type }
  if (list.isEmpty()) return
  val hap = haptics()
  val scope = rememberCoroutineScope()
  val rowH = 58.dp
  val slot = with(LocalDensity.current) { rowH.toPx() }
  val ids = list.map { it.id }
  // Local order; rows never move in the layout while a finger is down. Neighbours slide out of the
  // way with a translation, the lifted row follows the finger, and the new order is committed once,
  // after the lifted row has settled into its slot (same frame the translations are dropped).
  var order by remember { mutableStateOf(ids) }
  var dragId by remember { mutableStateOf<String?>(null) }
  var settling by remember { mutableStateOf(false) }
  var from by remember { mutableIntStateOf(0) }
  var to by remember { mutableIntStateOf(0) }
  var dy by remember { mutableFloatStateOf(0f) }
  LaunchedEffect(ids) { if (dragId == null) order = ids }
  FormGroup(title, footer) {
    order.forEachIndexed { k, id ->
      key(id) {
        val i = list.firstOrNull { it.id == id }
        if (i != null) {
          val dragging = dragId == id
          val target = when {
            dragId == null || dragging -> 0f
            k in (from + 1)..to -> -slot
            k in to until from -> slot
            else -> 0f
          }
          val shift = remember { Animatable(0f) }
          LaunchedEffect(target, dragId) { if (dragId == null) shift.snapTo(0f) else shift.animateTo(target, calm(Spring.StiffnessMedium)) }
          val lift by animateFloatAsState(if (dragging && !settling) 1.03f else 1f, calm(), label = "lift")
          val shadow by animateFloatAsState(if (dragging && !settling) 14f else 0f, calm(), label = "shadow")
          val sep = pal.stroke
          Row(Modifier.fillMaxWidth().height(rowH).zIndex(if (dragging) 1f else 0f)
            .graphicsLayer {
              translationY = if (dragId == null) 0f else if (dragging) dy else shift.value
              scaleX = lift; scaleY = lift
              shadowElevation = shadow; shape = RoundedCornerShape(12.dp); clip = false
            }
            .background(if (dragging) pal.field else Color.Transparent, RoundedCornerShape(12.dp))
            .drawBehind { if (k > 0 && dragId == null) drawRect(sep, Offset(16.dp.toPx(), 0f), Size(size.width - 16.dp.toPx(), 0.5.dp.toPx())) }
            .pointerInput(id) {
              detectDragGesturesAfterLongPress(
                onDragStart = {
                  if (dragId == null && !settling) {
                    from = order.indexOf(id); to = from; dy = 0f; dragId = id
                    hap(android.view.HapticFeedbackConstants.LONG_PRESS)
                  }
                },
                onDragEnd = {
                  if (dragId == id && !settling) {
                    settling = true
                    scope.launch {
                      animate(dy, (to - from) * slot, animationSpec = calm(Spring.StiffnessMedium)) { v, _ -> dy = v }
                      val next = order.toMutableList().apply { removeAt(from); add(to, id) }
                      val moved = from != to
                      order = next; dragId = null; dy = 0f; settling = false
                      if (moved) Store.mutate(null) { s ->
                        val ranked = next.mapIndexed { n, x -> x to n.toDouble() }.toMap()
                        val updated = s.identities.map { if (it.id in ranked) it.copy(order = ranked[it.id]) else it }
                        val grp = next.mapNotNull { x -> updated.firstOrNull { it.id == x } }
                        val others = updated.filter { it.type != type }
                        val groups = KINDS.map { t -> if (type == t) grp else others.filter { it.type == t } }
                        s.copy(identities = groups.flatten() + others.filter { it.type !in KINDS })
                      }
                    }
                  }
                },
                onDragCancel = {
                  if (dragId == id && !settling) {
                    settling = true
                    scope.launch { animate(dy, 0f, animationSpec = calm(Spring.StiffnessMedium)) { v, _ -> dy = v }; to = from; dragId = null; dy = 0f; settling = false }
                  }
                },
              ) { ch, d ->
                if (dragId != id || settling) return@detectDragGesturesAfterLongPress
                ch.consume()
                dy = (dy + d.y).coerceIn(-from * slot, (order.size - 1 - from) * slot)
                val n = (from + (dy / slot).roundToInt()).coerceIn(0, order.size - 1)
                if (n != to) { to = n; hap(TICK) }
              }
            }
            .padding(horizontal = 16.dp), verticalAlignment = Alignment.CenterVertically) {
            SmallCard(i, kindIcon(i), 46.dp, 30.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
              T(Store.title(i), 16f, FontWeight.Medium, lines = 1)
              if (i.label.isNotEmpty() || i.isLogin) T(Store.display(i), 13f, color = pal.secondary, lines = 1)
            }
            Icon(Icons.Filled.DragHandle, "拖动", tint = pal.tertiary)
          }
        }
      }
    }
  }
}

@Composable
private fun SyncPage(active: Boolean, back: () -> Unit) {
  var prov by remember { mutableStateOf("gitee") }
  var token by remember { mutableStateOf("") }
  var pass by remember { mutableStateOf("") }
  var davUrl by remember { mutableStateOf(androidx.compose.ui.text.input.TextFieldValue("")) }
  var davPick by remember { mutableStateOf("") }
  var davUser by remember { mutableStateOf("") }
  val urlFocus = remember { androidx.compose.ui.focus.FocusRequester() }
  var busy by remember { mutableStateOf(false) }
  var error by remember { mutableStateOf("") }
  var askOff by remember { mutableStateOf(false) }
  var shownPass by remember { mutableStateOf<String?>(null) }
  var askForget by remember { mutableStateOf<SavedConn?>(null) }
  var joining by remember { mutableStateOf<String?>(null) }
  val scope = rememberCoroutineScope()
  val uri = LocalUriHandler.current
  val ctx = LocalContext.current
  val act = ctx.fragmentActivity()
  val pageActive by rememberUpdatedState(active)
  LaunchedEffect(active) { if (!active) shownPass = null }
  LaunchedEffect(Sync.on) { if (Sync.on) { token = ""; pass = "" } }
  DisposableEffect(act) {
    val observer = LifecycleEventObserver { _, event ->
      if (event == Lifecycle.Event.ON_PAUSE) shownPass = null
    }
    act?.lifecycle?.addObserver(observer)
    onDispose { act?.lifecycle?.removeObserver(observer) }
  }
  val saved = remember(SavedConns.version, Sync.on) { PwVault.init(ctx); SavedConns.all() }
  val unsynced = remember(PwSync.version, PwVault.version, Sync.on) { PwVault.init(ctx); if (Sync.on) PwVault.unsynced().size else 0 }
  val pwCount = remember(PwSync.version, Sync.on) { PwSync.book().values.count { it.p != null && !it.dead } }
  fun revealPass(savedId: String? = null) {
    val activity = act ?: return
    AppLock.requireBiometrics(activity, "查看同步密码") {
      if (!scope.isActive || !pageActive || !AppLock.resumed || AppLock.blocking) return@requireBiometrics
      val password = if (savedId == null) Sync.storedPass() else SavedConns.all().firstOrNull { it.id == savedId }?.pass
      if (!password.isNullOrEmpty()) shownPass = password
      else Store.show("这台设备没有保存同步密码，请在保存过密码的设备上查看")
    }
  }
  fun fill(s: SavedConn) {
    prov = s.provider; token = ""; pass = ""; davUser = s.user ?: ""
    val u = s.url ?: ""
    davUrl = androidx.compose.ui.text.input.TextFieldValue(u)
    davPick = Sync.DAV_PRESETS.firstOrNull { it.url.isNotEmpty() && it.url == u }?.id ?: if (s.provider == "webdav") "custom" else ""
  }
  fun reconnect(s: SavedConn) {
    if (busy) return
    busy = true; joining = s.id; error = ""
    scope.launch {
      try {
        val found = Sync.reconnect(s)
        Store.setKind(Store.kind)
        Store.show(if (found) "已重新连接，云端数据已合并" else "同步已开启")
      } catch (e: Exception) {
        fill(s); error = (e.message ?: "连接失败") + "。请重新填写凭据，可在已保存的连接中验证后查看同步密码。"
      }
      busy = false; joining = null
    }
  }
  Column {
    SheetBar("我的", "加密同步", null, onLeft = back, leftIcon = true)
    FormScroll {
      if (Sync.on) {
        FormGroup(footer = if (Sync.usesLocalHTTP) "当前使用局域网 HTTP，WebDAV 凭据会明文传送。建议改用 HTTPS。" else "查看同步密码需要验证指纹或人脸。") {
          Row(Modifier.padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
            val (ic, c) = when (Sync.state) { "error" -> Icons.Outlined.ErrorOutline to hex("#ff9f0a"); "syncing" -> Icons.Outlined.CloudSync to pal.accent; else -> Icons.Outlined.CheckCircle to pal.accent }
            Icon(ic, null, Modifier.size(32.dp), tint = c)
            Spacer(Modifier.width(12.dp))
            Column {
              T(if (Sync.state == "error") Sync.err else if (Sync.state == "syncing") "正在同步…" else "已开启加密同步", 16f, FontWeight.SemiBold)
              T("存放在 " + Sync.place +
                (if (Sync.at > 0) " · " + java.text.SimpleDateFormat("HH:mm", java.util.Locale.CHINA).format(java.util.Date(Sync.at.toLong())) else ""), 13f, color = pal.secondary)
            }
          }
          Divider()
          SettingRow(null, "立即同步", color = if (Sync.state == "syncing") pal.tertiary else pal.accent) { if (Sync.state != "syncing") Sync.runNow() }
          Divider()
          SettingRow(null, "查看同步密码", color = pal.accent) { revealPass() }
        }
        FormGroup("网站密码", footer = "保存在本机的网站与 App 密码会先用同步密码加密，再单独存一份到你的同步空间，其他设备开同步后就能看到（网页版看不到）。查看和复制仍要验证指纹或锁屏密码。" +
          (if (unsynced > 0) "以前存的密码要逐个验证一次才能加入。" else "")) {
          if (Sync.passwordSyncWarning.isNotEmpty()) {
            T(Sync.passwordSyncWarning, 15f, color = hex("#ff9f0a"), modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp))
          }
          if (unsynced > 0) SettingRow(null, "把本机的 $unsynced 个密码加入同步", color = pal.accent) {
            val activity = act ?: return@SettingRow
            PwVault.addToSync(activity) { n -> if (n > 0) { Store.show("已加入 $n 个密码，正在同步"); Sync.runNow() } }
          }
          else if (Sync.passwordSyncWarning.isEmpty()) SettingRow(null, if (pwCount > 0) "已同步 $pwCount 个密码" else "还没有保存密码", color = pal.secondary)
        }
        FormGroup(footer = "关闭后这台设备不再同步，云端和本机的数据都会保留。这次的连接会记在本机，下次点一下就能重新开启。") {
          SettingRow(null, "关闭同步", color = pal.red) { askOff = true }
        }
      } else {
        if (saved.isNotEmpty()) FormGroup("已保存的连接", footer = "点连接直接重新开启，点眼睛可验证指纹或人脸后查看同步密码。长按可以忘记连接。") {
          saved.forEachIndexed { k, s ->
            if (k > 0) Divider()
            Row(Modifier.fillMaxWidth().padding(end = 4.dp), verticalAlignment = Alignment.CenterVertically) {
              Row(Modifier.weight(1f).pointerInput(s.id, busy) {
                detectTapGestures(
                  onLongPress = { if (!busy) askForget = s },
                  onTap = { reconnect(s) })
              }.padding(start = 16.dp, top = 13.dp, bottom = 13.dp), verticalAlignment = Alignment.CenterVertically) {
                Icon(Icons.Outlined.Cloud, null, Modifier.size(22.dp), tint = pal.accent)
                Spacer(Modifier.width(14.dp))
                T(SavedConns.label(s), 16f, modifier = Modifier.weight(1f), lines = 1)
                if (joining == s.id) CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                else T("连接", 15f, FontWeight.SemiBold, if (busy) pal.tertiary else pal.accent)
              }
              IconButton(onClick = { revealPass(s.id) }, enabled = !busy) {
                Icon(Icons.Outlined.Visibility, "查看同步密码", tint = if (busy) pal.tertiary else pal.accent)
              }
            }
          }
        }
        FormGroup("同步方式") {
          listOf("gitee" to "Gitee · 国内直连", "github" to "GitHub Gist", "webdav" to "WebDAV · 坚果云、NAS 等").forEachIndexed { k, (v, n) ->
            if (k > 0) Divider()
            SettingRow(null, n, trailing = { if (prov == v) Icon(Icons.Outlined.CheckCircle, null, tint = pal.accent) }) { prov = v; error = "" }
          }
        }
        if (prov == "webdav") {
          val url = davUrl.text
          val nut = "jianguoyun" in url
          val preset = Sync.DAV_PRESETS.firstOrNull { it.id == davPick }
          FormGroup(footer = if (nut) "坚果云要用「第三方应用密码」，不是登录密码：网页版 账户信息 › 安全选项，或坚果云 App 设置 › 第三方应用管理 里添加。" +
            "数据先用同步密码加密，再存到服务器的 AccountAtlas/atlas.enc.json，别人看不到内容。每台设备填同样的账号、应用密码和同步密码即可。同步密码忘了就解不开。"
            else (preset?.hint?.takeIf { it.isNotEmpty() }?.let { "$it\n" } ?: "") +
            "数据先用同步密码加密，再存到服务器的 AccountAtlas/atlas.enc.json，别人看不到内容。每台设备填同样的服务器地址、账号、密码和同步密码即可。同步密码忘了就解不开。") {
            Box(Modifier.padding(vertical = 12.dp)) {
              Chips(Sync.DAV_PRESETS.map { it.name to null }, preset?.name) { name ->
                val p = Sync.DAV_PRESETS.first { it.name == name }
                davPick = p.id; error = ""
                // a template selects its first placeholder so typing replaces it
                val ph = listOf("NAS地址", "你的域名", "节点名", "地址").firstOrNull { it in p.url }
                val at = if (ph != null) p.url.indexOf(ph) else -1
                davUrl = androidx.compose.ui.text.input.TextFieldValue(p.url,
                  if (ph != null && at >= 0) androidx.compose.ui.text.TextRange(at, at + ph.length) else androidx.compose.ui.text.TextRange(p.url.length))
                if (p.template || p.url.isEmpty()) urlFocus.requestFocus()
              }
            }
            Divider()
            Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
              if (url.isEmpty()) T("https://example.com/dav/", 17f, color = pal.tertiary, lines = 1)
              androidx.compose.foundation.text.BasicTextField(davUrl, { davUrl = it }, Modifier.fillMaxWidth().focusRequester(urlFocus), singleLine = true,
                textStyle = androidx.compose.ui.text.TextStyle(color = pal.primary, fontSize = androidx.compose.ui.unit.TextUnit(17f, androidx.compose.ui.unit.TextUnitType.Sp)),
                cursorBrush = androidx.compose.ui.graphics.SolidColor(pal.accent),
                keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri, autoCorrectEnabled = false, capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.None))
            }
            if (url.trim().startsWith("http://", ignoreCase = true)) {
              T("局域网 HTTP 会明文传送 WebDAV 凭据，建议使用 HTTPS。", 13f, color = hex("#ff9f0a"),
                modifier = Modifier.padding(horizontal = 16.dp, vertical = 6.dp))
            }
            Divider()
            PlainField(davUser, { davUser = it }, if (nut) "账号（坚果云登录邮箱）" else "账号", KeyboardType.Email)
            Divider()
            SecretField(token, { token = it }, if (nut || "koofr" in url) "应用密码" else "密码")
            Divider()
            SecretField(pass, { pass = it }, "同步密码")
            if (nut) {
              Divider()
              SettingRow(null, "怎么获取坚果云应用密码", color = pal.accent) { uri.openUri("https://help.jianguoyun.com/?p=2064") }
            }
          }
        } else FormGroup(footer = "数据先用同步密码加密，再存进你自己的私有 Gist，别人看不到内容。每台设备填同一个令牌和同步密码即可。同步密码忘了就解不开。") {
          SecretField(token, { token = it }, if (prov == "gitee") "Gitee 私人令牌（勾选 gists）" else "GitHub 令牌（gist 权限）")
          Divider()
          SecretField(pass, { pass = it }, "同步密码")
          Divider()
          SettingRow(null, if (prov == "gitee") "去 Gitee 创建令牌" else "去 GitHub 创建令牌", color = pal.accent) {
            uri.openUri(if (prov == "gitee") "https://gitee.com/profile/personal_access_tokens/new" else "https://github.com/settings/tokens/new?scopes=gist&description=%E8%B4%A6%E5%8F%B7%E6%98%9F%E5%9B%BE")
          }
        }
        if (error.isNotEmpty()) FormGroup { T(error, 15f, color = pal.red, modifier = Modifier.padding(16.dp)) }
        FormGroup {
          val ok = !busy && token.isNotBlank() && pass.length >= 4 && (prov != "webdav" || (davUrl.text.isNotBlank() && davUser.isNotBlank()))
          Box(Modifier.fillMaxWidth().height(50.dp).press(1f, enabled = ok) {
            busy = true; error = ""
            scope.launch {
              try {
                val found = Sync.enable(token, pass, prov, davUrl.text, davUser)
                Store.setKind(Store.kind)
                Store.show(if (found) "已连接，云端数据已合并" else "同步已开启")
              } catch (e: Exception) { error = e.message ?: "同步失败" }
              busy = false
            }
          }, contentAlignment = Alignment.Center) {
            if (busy) CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
            else T("开启同步", 17f, FontWeight.SemiBold, if (ok) pal.accent else pal.tertiary)
          }
        }
      }
    }
  }
  if (active && AppLock.resumed && !AppLock.blocking) shownPass?.let { password ->
    GlassAlertDialog(onDismissRequest = { shownPass = null }, title = { Text("同步密码") },
      properties = DialogProperties(securePolicy = SecureFlagPolicy.SecureOn),
      text = { Text(password, fontSize = 20.sp, fontWeight = FontWeight.SemiBold) },
      confirmButton = { TextButton({ shownPass = null }) { Text("好") } },
      dismissButton = { TextButton({
        if (shownPass != null) PwVault.copy(ctx, password)
        shownPass = null
      }) { Text("拷贝") } })
  }
  if (askOff) Confirm("关闭同步？", "关闭后这台设备不再同步，云端和本机的数据都会保留。这次的连接会记在本机，下次可以一键重新开启。", "关闭同步", { askOff = false }) { Sync.disable() }
  askForget?.let { s ->
    Confirm("忘记「${SavedConns.label(s)}」？", "会从这台设备删除保存的令牌和同步密码，云端的数据不受影响。以后要连接需要重新填写。", "忘记", { askForget = null }) {
      SavedConns.forget(s.id); Store.show("已忘记")
    }
  }
}

@Composable
fun PlainField(value: String, onChange: (String) -> Unit, hint: String, keyboard: KeyboardType = KeyboardType.Text) {
  Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
    if (value.isEmpty()) T(hint, 17f, color = pal.tertiary, lines = 1)
    androidx.compose.foundation.text.BasicTextField(value, onChange, Modifier.fillMaxWidth(), singleLine = true,
      textStyle = androidx.compose.ui.text.TextStyle(color = pal.primary, fontSize = androidx.compose.ui.unit.TextUnit(17f, androidx.compose.ui.unit.TextUnitType.Sp)),
      cursorBrush = androidx.compose.ui.graphics.SolidColor(pal.accent),
      keyboardOptions = KeyboardOptions(keyboardType = keyboard, autoCorrectEnabled = false, capitalization = androidx.compose.ui.text.input.KeyboardCapitalization.None))
  }
}

@Composable
fun SecretField(value: String, onChange: (String) -> Unit, hint: String, enabled: Boolean = true) {
  Box(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
    if (value.isEmpty()) T(hint, 17f, color = pal.tertiary, lines = 1)
    androidx.compose.foundation.text.BasicTextField(value, onChange, Modifier.fillMaxWidth(), enabled = enabled, singleLine = true,
      textStyle = androidx.compose.ui.text.TextStyle(color = pal.primary, fontSize = androidx.compose.ui.unit.TextUnit(17f, androidx.compose.ui.unit.TextUnitType.Sp)),
      cursorBrush = androidx.compose.ui.graphics.SolidColor(pal.accent), visualTransformation = PasswordVisualTransformation(),
      keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false))
  }
}


// MARK: 2.6 password-protected backups (same file as the web app and iOS, see BackupCrypto)

/** 导出备份: 「设置密码加密」 is on by default; off exports the plain JSON exactly as before. */
@Composable
fun ExportDialog(onDismiss: () -> Unit, onReady: (String) -> Unit) {
  if (AppLock.blocking) return
  var encrypt by remember { mutableStateOf(true) }
  var p1 by remember { mutableStateOf("") }
  var p2 by remember { mutableStateOf("") }
  var error by remember { mutableStateOf("") }
  var busy by remember { mutableStateOf(false) }
  val scope = rememberCoroutineScope()
  GlassAlertDialog(onDismissRequest = { if (!busy) onDismiss() }, title = { Text("导出备份") },
    text = {
      Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Row(Modifier.fillMaxWidth().press(1f) { encrypt = !encrypt; error = "" }, verticalAlignment = Alignment.CenterVertically) {
          androidx.compose.material3.Checkbox(encrypt, { encrypt = it; error = "" })
          Text("设置密码加密")
        }
        if (encrypt) {
          PasswordBox(p1, { p1 = it; error = "" }, "密码（至少 4 位）")
          PasswordBox(p2, { p2 = it; error = "" }, "再输一次")
          if (error.isNotEmpty()) Text(error, color = pal.red)
          Text("忘记密码将无法恢复这份备份，我们也无法找回", color = hex("#ff9f0a"), fontSize = androidx.compose.ui.unit.TextUnit(13f, androidx.compose.ui.unit.TextUnitType.Sp))
        } else {
          Text("不加密的备份是明文 JSON，拿到文件的人能看到里面所有的邮箱和手机号。", color = pal.secondary, fontSize = androidx.compose.ui.unit.TextUnit(13f, androidx.compose.ui.unit.TextUnitType.Sp))
        }
      }
    },
    confirmButton = {
      androidx.compose.material3.TextButton({
        if (busy) return@TextButton
        val plain = Store.backupJSON()
        if (!encrypt) { onReady(plain); return@TextButton }
        when {
          p1.length < 4 -> error = "密码至少 4 位"
          p1 != p2 -> error = "两次输入的密码不一样"
          else -> {
            busy = true
            scope.launch {
              val out = runCatching { kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { BackupCrypto.encrypt(plain, p1) } }.getOrNull()
              busy = false
              if (out != null) onReady(out) else error = "加密失败"
            }
          }
        }
      }, enabled = !busy) { if (busy) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp) else Text("导出") }
    },
    dismissButton = { androidx.compose.material3.TextButton({ onDismiss() }, enabled = !busy) { Text("取消") } })
}

/** An encrypted backup was picked: ask for its password; a wrong one shows 密码错误 and can be tried again. */
@Composable
fun BackupPasswordDialog(env: String, onDismiss: () -> Unit, onPlain: (String) -> Unit) {
  if (AppLock.blocking) return
  var pass by remember { mutableStateOf("") }
  var error by remember { mutableStateOf("") }
  var busy by remember { mutableStateOf(false) }
  val scope = rememberCoroutineScope()
  GlassAlertDialog(onDismissRequest = { if (!busy) onDismiss() }, title = { Text("加密的备份") },
    text = {
      Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Text("这份备份设置了密码，输入导出时设的密码。", color = pal.secondary)
        PasswordBox(pass, { pass = it; error = "" }, "备份密码")
        if (error.isNotEmpty()) Text(error, color = pal.red)
      }
    },
    confirmButton = {
      androidx.compose.material3.TextButton({
        if (busy || pass.isEmpty()) return@TextButton
        busy = true
        scope.launch {
          val r = runCatching { kotlinx.coroutines.withContext(kotlinx.coroutines.Dispatchers.Default) { BackupCrypto.decrypt(env, pass) } }
          busy = false
          r.onSuccess { onPlain(it) }.onFailure { e ->
            if (e is BackupCrypto.WrongPassword) error = "密码错误"
            else { onDismiss(); Store.show("这不是账号星图的备份文件") }
          }
        }
      }, enabled = !busy && pass.isNotEmpty()) { if (busy) CircularProgressIndicator(Modifier.size(18.dp), strokeWidth = 2.dp) else Text("解锁") }
    },
    dismissButton = { androidx.compose.material3.TextButton({ onDismiss() }, enabled = !busy) { Text("取消") } })
}

@Composable
fun PasswordBox(value: String, onChange: (String) -> Unit, hint: String) {
  androidx.compose.material3.OutlinedTextField(value, onChange, Modifier.fillMaxWidth(), singleLine = true,
    placeholder = { Text(hint) }, visualTransformation = PasswordVisualTransformation(),
    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password, autoCorrectEnabled = false))
}


/** 3.0.1: a settings row's choices (外观, App 图标, 重新锁定) open under the row's right edge, by the value they change,
 *  like the iOS menus. Anchored on the whole row they opened at its left and covered the rows below. */
@Composable
fun androidx.compose.foundation.layout.BoxScope.RowMenu(expanded: Boolean, onDismiss: () -> Unit, content: @Composable androidx.compose.foundation.layout.ColumnScope.() -> Unit) {
  Box(Modifier.align(Alignment.BottomEnd).padding(end = 16.dp).size(1.dp)) {
    DropdownMenu(expanded, onDismiss, offset = androidx.compose.ui.unit.DpOffset(0.dp, 2.dp), shape = RoundedCornerShape(14.dp), content = content)
  }
}
