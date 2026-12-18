package dev.huichen.atlas

import android.content.Intent
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.Circle
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.time.LocalDate

// 2.5 分享我的星图: a card image of which apps the user has, grouped by identity. By default no email,
// number, QQ or 微信号 appears on it at all; the user picks which identities go in.

@Composable
fun ShareSheet() {
  val ctx = LocalContext.current
  val scope = rememberCoroutineScope()
  val layer = rememberGraphicsLayer()
  val withApps = Store.data.identities.filter { i -> Store.data.accounts.any { i.id in it.identityIds } }
  var hideValues by remember { mutableStateOf(true) }
  var showMe by remember { mutableStateOf(true) }
  var chosen by remember { mutableStateOf(withApps.map { it.id }.toSet()) }
  var busy by remember { mutableStateOf(false) }
  val hap = haptics()
  fun share() {
    if (busy) return
    busy = true
    scope.launch {
      runCatching {
        val bmp = layer.toImageBitmap().asAndroidBitmap()
        val file = withContext(Dispatchers.IO) {
          val dir = File(ctx.cacheDir, "share").apply { mkdirs() }
          File(dir, "账号星图-${LocalDate.now()}.png").also { f -> f.outputStream().use { bmp.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) } }
        }
        val uri = androidx.core.content.FileProvider.getUriForFile(ctx, ctx.packageName + ".share", file)
        val send = Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM, uri).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        AppLock.expectReturn(); ctx.startActivity(Intent.createChooser(send, "分享我的星图"))
      }.onFailure { Store.show("图片没生成成功") }
      busy = false
    }
  }
  androidx.compose.foundation.layout.Column {
    SheetBar("取消", "分享我的星图", if (busy) "生成中…" else "分享", chosen.isNotEmpty() && !busy) { hap(CONFIRM); share() }
    FormScroll {
      Box(Modifier.fillMaxWidth().padding(top = 12.dp), contentAlignment = Alignment.TopCenter) {
        // 3.0: the layer records the card square-cornered (full bleed, opaque), and only what is shown here is
        // clipped round. A rounded export had transparent corners that apps flatten to white.
        Box(Modifier.clip(RoundedCornerShape(28.dp)).drawWithContent { layer.record { this@drawWithContent.drawContent() }; drawLayer(layer) }) {
          ShareCard(withApps.filter { it.id in chosen }, hideValues, rounded = false, showMe = showMe)
        }
      }
      FormGroup(null, "打开时卡片上只有身份的种类和数量，不出现任何邮箱、手机号、QQ 号或微信号。") {
        SettingRow(null, "隐藏所有账号", trailing = {
          Switch(hideValues, { hideValues = it }, colors = SwitchDefaults.colors(checkedTrackColor = hex("#34c759"), checkedThumbColor = Color.White, checkedBorderColor = Color.Transparent))
        }) { hideValues = !hideValues }
        Divider()
        SettingRow(null, "显示头像和昵称", trailing = {
          Switch(showMe, { showMe = it }, colors = SwitchDefaults.colors(checkedTrackColor = hex("#34c759"), checkedThumbColor = Color.White, checkedBorderColor = Color.Transparent))
        }) { showMe = !showMe }
      }
      FormGroup("包含哪些身份") {
        withApps.forEachIndexed { k, i ->
          if (k > 0) Divider()
          val on = i.id in chosen
          Row(Modifier.fillMaxWidth().press(1f) { hap(TICK); chosen = if (on) chosen - i.id else chosen + i.id }.padding(horizontal = 16.dp, vertical = 10.dp),
            verticalAlignment = Alignment.CenterVertically) {
            SmallCard(i, kindIcon(i), 36.dp, 24.dp)
            Spacer(Modifier.width(12.dp))
            Column(Modifier.weight(1f)) {
              T(Store.title(i), 16f, lines = 1)
              T(kindName(i) + " · ${Store.accountsOf(i.id).size} 个 App", 12f, color = pal.secondary)
            }
            Icon(if (on) Icons.Filled.CheckCircle else Icons.Outlined.Circle, null, Modifier.size(24.dp), tint = if (on) cardColor(i) else pal.secondary.copy(alpha = 0.5f))
          }
        }
        if (withApps.isEmpty()) T("还没有关联了 App 的身份。", 15f, color = pal.secondary, modifier = Modifier.padding(16.dp))
      }
    }
  }
}

/** The image itself (3.0, like iOS): a poster instead of a stack of coloured blocks. The apps orbit the logo on three
 *  rings, each with a dot in the colour of the identity it uses (+n when they don't fit); under it the counts, one
 *  quiet line per identity and the top categories. Fixed width, plain fills (no blur / shadow) so it records cleanly. */
@Composable
fun ShareCard(ids: List<Identity>, hideValues: Boolean, rounded: Boolean = true, showMe: Boolean = true) {
  val dark = pal.dark
  val fg = if (dark) Color.White else hex("#15151a")
  val sub = if (dark) Color.White.copy(alpha = 0.58f) else hex("#3c3c43").copy(alpha = 0.66f)
  val line = if (dark) Color.White.copy(alpha = 0.1f) else Color.Black.copy(alpha = 0.08f)
  val accent = hex(ids.firstOrNull()?.let { cardHex(it) } ?: "#5e5ce6")
  val chosen = ids.map { it.id }.toSet()
  val accs = Store.data.accounts.filter { a -> a.identityIds.any { it in chosen } }.sortedBy { it.createdAt }
  val order = Store.cats
  val cats = accs.groupingBy { it.category }.eachCount().entries.sortedWith(compareByDescending<Map.Entry<String, Int>> { it.value }.thenBy { order.indexOf(it.key).let { k -> if (k < 0) Int.MAX_VALUE else k } })
  val meName = Store.profile.nameText
  val emails = ids.count { it.type == "email" }; val phones = ids.count { it.type == "phone" }; val logins = ids.count { it.isLogin }
  Column(Modifier.width(360.dp).clip(RoundedCornerShape(if (rounded) 30.dp else 0.dp))
    .drawBehind {
      drawRect(Brush.verticalGradient(if (dark) listOf(hex("#0d0d1a"), hex("#06060b")) else listOf(hex("#fbfbfd"), hex("#eceef5"))))
      val c = Offset(size.width * 0.5f, size.height * 0.36f)
      drawCircle(Brush.radialGradient(listOf(accent.copy(alpha = if (dark) 0.42f else 0.2f), Color.Transparent), c, 230.dp.toPx()), 230.dp.toPx(), c)
      val rnd = kotlin.random.Random(11)
      repeat(46) {
        val r = (0.4f + rnd.nextFloat() * 1.2f).dp.toPx()
        drawCircle((if (dark) Color.White else accent).copy(alpha = 0.12f + rnd.nextFloat() * 0.4f), r, Offset(rnd.nextFloat() * size.width, rnd.nextFloat() * size.height))
      }
    }
    .padding(22.dp)) {
    Row(verticalAlignment = Alignment.CenterVertically) {
      if (showMe) { AvatarView(38.dp, still = true); Spacer(Modifier.width(10.dp)) }
      Column(Modifier.weight(1f)) {
        T(if (showMe && meName.isNotEmpty()) "$meName 的账号星图" else "我的账号星图", 14f, FontWeight.Bold, fg, lines = 1)
        val d = LocalDate.now()
        T("${d.year}年${d.monthValue}月${d.dayOfMonth}日", 11f, color = sub)
      }
    }
    Row(Modifier.padding(top = 12.dp), verticalAlignment = Alignment.Bottom) {
      T("${accs.size}", 46f, FontWeight.ExtraBold, fg)
      Spacer(Modifier.width(6.dp))
      T("个网站与 App", 15f, FontWeight.SemiBold, fg, Modifier.padding(bottom = 10.dp))
    }
    Row(Modifier.padding(top = 8.dp).fillMaxWidth().clip(RoundedCornerShape(14.dp)).background(fg.copy(alpha = 0.06f)).padding(vertical = 10.dp)) {
      @Composable fun stat(n: Int, l: String) = Column(Modifier.weight(1f), horizontalAlignment = Alignment.CenterHorizontally) {
        T("$n", 18f, FontWeight.Bold, fg); T(l, 10.5f, FontWeight.Medium, sub, lines = 1)
      }
      stat(emails, "邮箱"); stat(phones, "手机号")
      if (logins > 0) stat(logins, loginGroupName(Store.data).replace(" ", ""))
      stat(ids.size, "身份")
    }
    Box(Modifier.padding(top = 10.dp).align(Alignment.CenterHorizontally)) { Orbit(accs, chosen, line, fg, dark) }
    if (ids.isEmpty()) T("选几个身份放进卡片里。", 14f, color = sub, modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp), align = androidx.compose.ui.text.style.TextAlign.Center)
    else Column(Modifier.padding(top = 14.dp)) {
      ids.take(5).forEachIndexed { k, i ->
        if (k > 0) Box(Modifier.fillMaxWidth().height(0.6.dp).background(line))
        val n = Store.accountsOf(i.id).size
        val name = if (hideValues) (if (i.label.isEmpty() || Store.hideNames) "" else Store.labelText(i.label)) else maskValue(i)
        Row(Modifier.padding(vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
          SmallCard(i, kindIcon(i), 30.dp, 20.dp)
          Spacer(Modifier.width(10.dp))
          T(kindName(i), 14f, FontWeight.SemiBold, fg)
          if (name.isNotEmpty()) { Spacer(Modifier.width(10.dp)); T(name, 13f, color = sub, lines = 1, modifier = Modifier.weight(1f, fill = false)) }
          Spacer(Modifier.weight(1f).widthIn(min = 6.dp))
          T("$n", 15f, FontWeight.Bold, fg)
          Spacer(Modifier.width(3.dp))
          T("个", 11f, FontWeight.Medium, sub)
        }
      }
      if (ids.size > 5) {
        Box(Modifier.fillMaxWidth().height(0.6.dp).background(line))
        T("还有 ${ids.size - 5} 个身份", 12f, FontWeight.Medium, sub, Modifier.padding(vertical = 9.dp))
      }
    }
    if (cats.isNotEmpty()) Row(Modifier.padding(top = 12.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) {
      cats.take(4).forEach { c ->
        T("${c.key} ${c.value}", 11f, FontWeight.SemiBold, fg.copy(alpha = 0.85f), Modifier.clip(CircleShape).background(fg.copy(alpha = 0.07f)).padding(horizontal = 9.dp, vertical = 3.dp), lines = 1)
      }
    }
    Row(Modifier.fillMaxWidth().padding(top = 16.dp), verticalAlignment = Alignment.CenterVertically) {
      Image(painterResource(R.mipmap.ic_launcher_flat), null, Modifier.size(16.dp).clip(RoundedCornerShape(4.dp)))
      Spacer(Modifier.width(6.dp))
      T("账号星图", 12f, FontWeight.SemiBold, fg)
      Spacer(Modifier.weight(1f))
      T("huichen.dev/account-atlas", 11f, color = sub)
    }
  }
}

private data class Ring(val r: Float, val n: Int, val size: Float)
private val RINGS = listOf(Ring(58f, 6, 30f), Ring(100f, 11, 30f), Ring(142f, 16, 28f))
private const val ORBIT = 316f

/** the logo in the middle, three faint rings, the apps placed evenly round them (inner ring first);
 *  what doesn't fit is a +n on the outer ring */
@Composable
private fun Orbit(accs: List<Account>, chosen: Set<String>, line: Color, fg: Color, dark: Boolean) {
  val c = ORBIT / 2
  val cap = RINGS.sumOf { it.n }
  val shown = accs.take(if (accs.size > cap) cap - 1 else cap)
  data class Slot(val a: Account?, val x: Float, val y: Float, val size: Float)
  val slots = ArrayList<Slot>()
  var left = shown
  RINGS.forEachIndexed { k, ring ->
    val take = left.take(ring.n); left = left.drop(take.size)
    val n = if (k == RINGS.size - 1 && accs.size > cap) take.size + 1 else take.size
    if (n == 0) return@forEachIndexed
    val start = -Math.PI / 2 + k * 0.35
    for (j in 0 until n) {
      val t = start + j * 2 * Math.PI / n
      slots += Slot(take.getOrNull(j), c + ring.r * kotlin.math.cos(t).toFloat(), c + ring.r * kotlin.math.sin(t).toFloat(), ring.size)
    }
  }
  Box(Modifier.size(ORBIT.dp).drawBehind {
    RINGS.forEach { drawCircle(line, it.r.dp.toPx(), Offset(c.dp.toPx(), c.dp.toPx()), style = androidx.compose.ui.graphics.drawscope.Stroke(1.dp.toPx())) }
  }) {
    Image(painterResource(R.mipmap.ic_launcher_flat), null, Modifier.offset((c - 27).dp, (c - 27).dp).size(54.dp).clip(RoundedCornerShape(14.dp)))
    slots.forEach { sl ->
      Box(Modifier.offset((sl.x - sl.size / 2).dp, (sl.y - sl.size / 2).dp).size(sl.size.dp)) {
        val a = sl.a
        if (a != null) {
          AppIcon(a, sl.size.dp)
          a.identityIds.firstOrNull { it in chosen }?.let { Store.identity(it) }?.let { i ->
            Box(Modifier.align(Alignment.BottomEnd).offset(2.dp, 2.dp).size(9.dp).clip(CircleShape).background(if (dark) Color.Black else Color.White).padding(1.5.dp)
              .clip(CircleShape).background(cardColor(i)))
          }
        } else {
          Box(Modifier.fillMaxSize().clip(CircleShape).background(fg.copy(alpha = 0.1f)), contentAlignment = Alignment.Center) {
            T("+${accs.size - shown.size}", 11f, FontWeight.Bold, fg, lines = 1)
          }
        }
      }
    }
  }
}
