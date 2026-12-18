package dev.huichen.atlas

import android.content.Context
import androidx.compose.animation.core.FastOutLinearInEasing
import androidx.compose.animation.core.LinearOutSlowInEasing
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.spring
import androidx.compose.animation.scaleOut
import androidx.compose.animation.slideOutHorizontally
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.ui.platform.LocalDensity
import android.content.Intent
import androidx.activity.compose.BackHandler
import androidx.compose.animation.AnimatedContent
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.animation.fadeIn
import androidx.compose.animation.fadeOut
import androidx.compose.animation.togetherWith
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.wrapContentSize
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBars
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBars
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.windowInsetsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowForward
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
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
import androidx.compose.ui.graphics.Shadow
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.layer.drawLayer
import androidx.compose.ui.graphics.rememberGraphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.time.LocalDate
import java.time.format.DateTimeFormatter
import kotlin.math.abs
import kotlin.math.sin
import kotlin.random.Random

// 星图年报 (docs/year-report.md). A full-screen story over the app: tap the right side / swipe left for the
// next page, the left side / swipe right to go back; the last page saves a summary image. Only the user's
// own data on the device is read (sample data excluded); identities show their label or the masked value,
// never a full email or number, and 隐藏用户名 hides labels too.

object YearReportUI {
  /** the year being shown, null = closed */
  var open by mutableStateOf<Int?>(null)

  private fun prefs(ctx: Context) = ctx.getSharedPreferences("atlas.year", Context.MODE_PRIVATE)
  /** Dec / Jan, once per report year, with ≥ 3 real accounts: a toast offering the report (instead of the weekly 小提示) */
  fun maybeInvite(ctx: Context): Boolean {
    val today = LocalDate.now()
    if (!YearReports.inSeason(today) || Store.sandbox) return false
    val y = YearReports.defaultYear(today)
    val p = prefs(ctx)
    if (p.getBoolean("invited.$y", false)) return false
    if (Store.realData().accounts.count { it.demo != true } < 3) return false
    p.edit().putBoolean("invited.$y", true).apply()
    Store.show("你的 $y 星图年报生成好了", "去看看") { open = y }
    return true
  }
}

private data class Page(val top: Color, val bottom: Color, val content: @Composable ColumnScope.(Float) -> Unit)

private val Y_FMT = DateTimeFormatter.ofPattern("yyyy.M.d")
private fun Account.date(): LocalDate = java.time.Instant.ofEpochMilli(createdAt.toLong()).atZone(java.time.ZoneId.systemDefault()).toLocalDate()
private fun Account.time(): String = java.time.Instant.ofEpochMilli(createdAt.toLong()).atZone(java.time.ZoneId.systemDefault()).let { "%d:%02d".format(it.hour, it.minute) }

/** which way the last page turn went (1 = forward): the incoming page's parts drift in from that side */
private var yrDir by mutableFloatStateOf(1f)

/** 3.0: the report fades and settles in over the app (scale 1.04 → 1) and fades back out, instead of popping in */
@Composable
fun YearReportOverlay() {
  val req = YearReportUI.open
  val ctx = LocalContext.current
  val still = remember { Splash.reduceMotion(ctx) }
  var year by remember { mutableStateOf<Int?>(null) }
  val appear = remember { Animatable(0f) }
  LaunchedEffect(req) {
    if (req != null) {
      year = req
      appear.animateTo(1f, if (still) tween(200, easing = LinearOutSlowInEasing) else spring(dampingRatio = 1f, stiffness = 195f))
    } else if (year != null) {
      appear.animateTo(0f, tween(220, easing = FastOutLinearInEasing))
      year = null
    }
  }
  val y = year ?: req ?: return
  Box(Modifier.fillMaxSize().graphicsLayer {
    alpha = appear.value
    val sc = if (still) 1f else 1.04f - 0.04f * appear.value
    scaleX = sc; scaleY = sc
  }) { YearReportStory(y, still) }
}

@Composable
private fun YearReportStory(year: Int, still: Boolean) {
  val today = remember { LocalDate.now() }
  val r = remember(year) { YearReports.build(Store.realData(), year, today, catOrder = Store.cats) }
  val pages = remember(r) { pagesFor(r) }
  var at by remember(year) { mutableIntStateOf(0) }
  val hap = haptics()
  fun go(d: Int) {
    val n = (at + d).coerceIn(0, pages.size - 1)
    if (n != at) { yrDir = if (n > at) 1f else -1f; at = n; hap(TICK) }
  }
  BackHandler { if (at > 0) go(-1) else YearReportUI.open = null }
  val slide = with(LocalDensity.current) { 28.dp.roundToPx() }
  Box(Modifier.fillMaxSize().background(Color.Black)) {
    // the page background cross-fades a little slower than the words, so two pages never cut against each other
    AnimatedContent(at, transitionSpec = { fadeIn(tween(if (still) 250 else 500)) togetherWith fadeOut(tween(if (still) 250 else 500)) }, label = "yrbg") { k ->
      val p = pages[k]
      Box(Modifier.fillMaxSize().background(Brush.verticalGradient(listOf(p.top, p.bottom)))) { StarField(seed = k * 31 + year) }
    }
    AnimatedContent(at, transitionSpec = {
      if (still) fadeIn(tween(250)) togetherWith fadeOut(tween(250))
      else {
        val d = yrDir.toInt()
        fadeIn(tween(200, easing = LinearOutSlowInEasing)) togetherWith
          (fadeOut(tween(220, easing = FastOutLinearInEasing)) + slideOutHorizontally(tween(220, easing = FastOutLinearInEasing)) { -d * slide } +
            scaleOut(tween(220, easing = FastOutLinearInEasing), targetScale = 0.97f))
      }
    }, label = "yr") { k ->
      val p = pages[k]
      // entrance: 0 → 1 once per page, the parts of the page fade / drift in on it, staggered by their own offsets
      val enter = remember { Animatable(if (still) 1f else 0f) }
      LaunchedEffect(Unit) { if (!still) enter.animateTo(1f, tween(620, delayMillis = 80, easing = FastOutSlowInEasing)) }
      // content sits a little above the middle of the space between the top bar and the buttons; short screens scale it down
      BoxWithConstraints(Modifier.fillMaxSize().windowInsetsPadding(WindowInsets.statusBars).windowInsetsPadding(WindowInsets.navigationBars)
        .padding(start = 28.dp, end = 28.dp, top = 70.dp, bottom = 84.dp)) {
        val avail = maxHeight
        val sc = (avail / 640.dp).coerceIn(0.78f, 1f)
        Column(Modifier.fillMaxSize()) {
          Spacer(Modifier.weight(1f))
          Column(Modifier.fillMaxWidth().graphicsLayer { scaleX = sc; scaleY = sc; transformOrigin = androidx.compose.ui.graphics.TransformOrigin(0f, 0.5f) }) {
            p.content(this, enter.value)
          }
          Spacer(Modifier.weight(1f))
          Spacer(Modifier.height(avail * 0.16f))
        }
      }
    }
    // taps and swipes (the share button on the last page sits above this and takes its own taps); a swipe down closes
    Box(Modifier.fillMaxSize()
      .pointerInput(pages.size) {
        var dx = 0f; var dy = 0f
        detectDragGestures(onDragStart = { dx = 0f; dy = 0f }, onDragEnd = {
          if (abs(dx) > 60f && abs(dx) > abs(dy)) go(if (dx < 0) 1 else -1)
          else if (dy > 120.dp.toPx()) YearReportUI.open = null
        }) { ch, d -> ch.consume(); dx += d.x; dy += d.y }
      }
      .pointerInput(pages.size) { detectTapGestures { o -> go(if (o.x > size.width * 0.33f) 1 else -1) } })
    // story progress + close
    Column(Modifier.fillMaxWidth().windowInsetsPadding(WindowInsets.statusBars).padding(horizontal = 14.dp, vertical = 8.dp)) {
      Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(4.dp)) {
        pages.indices.forEach { i ->
          val a by animateFloatAsState(if (i <= at) 0.92f else 0.25f, tween(300), label = "seg")
          Box(Modifier.weight(1f).height(3.dp).clip(RoundedCornerShape(2.dp)).background(Color.White.copy(alpha = a)))
        }
      }
      Row(Modifier.fillMaxWidth().padding(top = 10.dp), verticalAlignment = Alignment.CenterVertically) {
        Image(painterResource(R.mipmap.ic_launcher_flat), null, Modifier.size(22.dp).clip(RoundedCornerShape(6.dp)))
        Spacer(Modifier.width(8.dp))
        T("星图年报", 14f, FontWeight.SemiBold, Color.White)
        T("  $year", 14f, FontWeight.Bold, Color(0xFFFFD60A))
        Spacer(Modifier.weight(1f))
        Box(Modifier.size(34.dp).clip(CircleShape).background(Color.White.copy(alpha = 0.16f)).press { YearReportUI.open = null }, contentAlignment = Alignment.Center) {
          Icon(Icons.Filled.Close, "关闭", Modifier.size(18.dp), tint = Color.White)
        }
      }
    }
    // bottom: page number + next
    Row(Modifier.align(Alignment.BottomCenter).fillMaxWidth().windowInsetsPadding(WindowInsets.navigationBars).padding(horizontal = 24.dp, vertical = 22.dp),
      verticalAlignment = Alignment.CenterVertically) {
      T("${at + 1} / ${pages.size}", 13f, FontWeight.Medium, Color.White.copy(alpha = 0.6f))
      Spacer(Modifier.weight(1f))
      if (at == pages.size - 1) ShareSummaryButton(r)
      else Row(Modifier.clip(RoundedCornerShape(50)).background(Color.White).press { go(1) }.padding(horizontal = 18.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically) {
        T(if (at == 0) "开始" else "下一页", 15f, FontWeight.Bold, Color.Black)
        Spacer(Modifier.width(6.dp))
        Icon(Icons.AutoMirrored.Filled.ArrowForward, null, Modifier.size(16.dp), tint = Color.Black)
      }
    }
  }
}

// MARK: - the pages

private fun pagesFor(r: YearReport): List<Page> {
  val out = ArrayList<Page>()
  out += Page(hex("#07071c"), hex("#2d1260")) { e -> Cover(r.year, e) }
  if (r.empty) {
    out += Page(hex("#0b1a3a"), hex("#1f1b78")) { e ->
      Rise(e, 0f) { Headline("星图还空着") }
      Rise(e, 0.2f) { Body("添加第一个邮箱或手机号，再记下它注册过的 App，明年这里就有你的故事了。") }
    }
    return out
  }
  // 1. the year in one number
  out += Page(hex("#0a3cff"), hex("#3b1fb8")) { e ->
    Rise(e, 0f) { Kicker("这一年") }
    Rise(e, 0.1f) { Headline("你在星图里\n新点亮了") }
    Rise(e, 0.25f) { BigNumber("${r.added}", "个网站与 App") }
    Spacer(Modifier.height(18.dp))
    Rise(e, 0.4f) {
      Body(if (r.added == 0) "今年没有新账号，星图稳稳当当。现在一共记着 ${r.total} 个。"
        else "它们挂在 ${r.identitiesUsed} 个身份下面。到现在，你的星图一共有 ${r.total} 颗星。")
    }
  }
  // 2. timeline (first ever / first and last of the year)
  if (r.firstEver != null) out += Page(hex("#1a1060"), hex("#b0306a")) { e ->
    Rise(e, 0f) { Headline("你和星图的\n时间线") }
    Spacer(Modifier.height(28.dp))
    val items = buildList {
      r.firstEver.let { a -> add(Triple(a.date().format(Y_FMT), "你记下了第一个账号「${a.name}」", "至今已经 ${r.daysTogether} 天")) }
      r.firstOfYear?.takeIf { it.id != r.firstEver.id }?.let { a -> add(Triple(a.date().format(Y_FMT), "${r.year} 年的第一颗星：「${a.name}」", null)) }
      r.lastOfYear?.takeIf { it.id != r.firstOfYear?.id && it.id != r.firstEver.id }?.let { a -> add(Triple(a.date().format(Y_FMT), "最近一次，你添加了「${a.name}」", null)) }
    }
    items.forEachIndexed { k, (d, t, s) -> Rise(e, 0.15f + k * 0.15f) { TimelineRow(d, t, s, last = k == items.size - 1) } }
  }
  // 3. identity ranking
  if (r.topIdentities.isNotEmpty()) out += Page(hex("#1c0a2e"), hex("#a8401c")) { e ->
    Rise(e, 0f) { Kicker("年度主力身份") }
    Rise(e, 0.08f) { Headline(if (r.added > 0) "这一年\n最常出场的是它" else "撑起星图的\n是它") }
    Spacer(Modifier.height(22.dp))
    val top = r.topIdentities.first()
    Store.identity(top.id)?.let { i -> Rise(e, 0.2f) { TopIdentity(i, top) } }
    Spacer(Modifier.height(16.dp))
    r.topIdentities.drop(1).forEachIndexed { k, x ->
      Store.identity(x.id)?.let { i -> Rise(e, 0.3f + k * 0.07f) { RankRow(k + 2, i, x) } }
    }
  }
  // 4. months
  if (r.added > 0) out += Page(hex("#002b3d"), hex("#008f88")) { e ->
    Rise(e, 0f) { Kicker("最忙的时候") }
    Rise(e, 0.08f) { Headline("${r.busiestMonth} 月\n你最勤快") }
    Spacer(Modifier.height(24.dp))
    Rise(e, 0.2f) { MonthBars(r.months, r.busiestMonth ?: 0, e) }
    Spacer(Modifier.height(24.dp))
    r.busiestDay?.takeIf { it.count >= 2 }?.let { d ->
      Rise(e, 0.45f) {
        Body("${d.date.monthValue} 月 ${d.date.dayOfMonth} 日那天，你一口气加了 ${d.count} 个：" + d.names.joinToString("、") + if (d.count > d.names.size) " 等" else "")
      }
    }
  }
  // 5. streak / late night
  if (r.streak >= 2 || r.lateNight != null) out += Page(hex("#05051a"), hex("#232070")) { e ->
    Rise(e, 0f) { Kicker("一些小事") }
    if (r.lateNight != null) {
      Rise(e, 0.1f) { Headline("最晚的一次\n是 ${r.lateNight.time()}") }
      Rise(e, 0.22f) { Body("${r.lateNight.date().monthValue} 月 ${r.lateNight.date().dayOfMonth} 日深夜，你还在记「${r.lateNight.name}」。早点睡呀。") }
      Spacer(Modifier.height(30.dp))
    }
    if (r.streak >= 2) {
      Rise(e, 0.35f) { BigNumber("${r.streak}", "天连续添加") }
      Rise(e, 0.45f) { Body("这是你今年最长的一段连续记录。") }
    }
  }
  // 6. categories + keyword
  if (r.added > 0) out += Page(hex("#ff7a00"), hex("#e0245e")) { e ->
    Rise(e, 0f) { Kicker("年度关键词") }
    Rise(e, 0.1f) { Keyword(r.keyword) }
    Rise(e, 0.22f) { Body(r.keywordLine) }
    Spacer(Modifier.height(28.dp))
    r.cats.take(5).forEachIndexed { k, c -> Rise(e, 0.32f + k * 0.07f) { CatBar(c, r.added) } }
  }
  // 7. eggs in one basket
  if (r.heavy != null) Store.identity(r.heavy.id)?.let { i ->
    out += Page(hex("#062a20"), hex("#138a4a")) { e ->
      Rise(e, 0f) { Kicker("星图体检") }
      Rise(e, 0.1f) { Headline("${r.heavy.total} 个 App\n都靠这一个${kindName(i)}") }
      Rise(e, 0.25f) { Body("「${Store.title(i)}」是你的顶梁柱。记得给它开两步验证，换手机号或者忘记密码时，这一串都会受影响。") }
      Spacer(Modifier.height(20.dp))
      Rise(e, 0.38f) { Body(if (AppLock.enabled) "应用锁开着，做得好。" else "小建议：我的 › 应用锁，给星图本身也上把锁。") }
    }
  }
  // 8. summary (the share image)
  out += Page(hex("#0c0c14"), hex("#2a1a4a")) { e ->
    Rise(e, 0f) { Kicker("我的 ${r.year}") }
    Spacer(Modifier.height(10.dp))
    Rise(e, 0.12f) { Box(Modifier.fillMaxWidth(), contentAlignment = Alignment.Center) { SummaryCard(r) } }
    Rise(e, 0.24f) { T("点右下角分享这张卡片", 13f, FontWeight.Medium, Color.White.copy(alpha = 0.6f), Modifier.fillMaxWidth().padding(top = 14.dp), align = TextAlign.Center) }
  }
  return out
}

// MARK: - building blocks

@Composable
private fun Rise(e: Float, delayFrac: Float, content: @Composable () -> Unit) {
  val t = ((e - delayFrac) / (1f - delayFrac).coerceAtLeast(0.2f)).coerceIn(0f, 1f)
  val d = yrDir
  Box(Modifier.graphicsLayer { alpha = t; translationX = (1f - t) * 22.dp.toPx() * d; translationY = (1f - t) * 14.dp.toPx() }) { content() }
}

@Composable private fun Kicker(s: String) = T(s, 15f, FontWeight.SemiBold, Color.White.copy(alpha = 0.72f), Modifier.padding(bottom = 8.dp))
@Composable private fun Headline(s: String) = androidx.compose.material3.Text(s, color = Color.White,
  style = TextStyle(fontSize = 38.sp, lineHeight = 46.sp, fontWeight = FontWeight.Black))
@Composable private fun Body(s: String) = androidx.compose.material3.Text(s, color = Color.White.copy(alpha = 0.86f),
  style = TextStyle(fontSize = 17.sp, lineHeight = 26.sp, fontWeight = FontWeight.Medium), modifier = Modifier.padding(top = 10.dp))

@Composable
private fun BigNumber(n: String, unit: String) {
  Row(verticalAlignment = Alignment.Bottom, modifier = Modifier.padding(top = 14.dp)) {
    StickerText(n, 96f)
    Spacer(Modifier.width(10.dp))
    T(unit, 18f, FontWeight.Bold, Color.White, Modifier.padding(bottom = 18.dp))
  }
}

/** Big numerals with a thick outline and a hard offset shadow, like a sticker on the night sky (our own take:
 *  warm yellow fill, deep ink outline). */
@Composable
private fun StickerText(s: String, size: Float, fill: Color = Color(0xFFFFD60A), ink: Color = Color(0xFF241046)) {
  Box {
    val st = TextStyle(fontSize = size.sp, fontWeight = FontWeight.Black, lineHeight = (size * 1.05f).sp)
    androidx.compose.material3.Text(s, style = st.copy(color = ink, drawStyle = Stroke(width = size * 0.16f)),
      modifier = Modifier.graphicsLayer { translationX = size * 0.05f; translationY = size * 0.07f })
    androidx.compose.material3.Text(s, style = st.copy(color = ink, drawStyle = Stroke(width = size * 0.16f)))
    androidx.compose.material3.Text(s, style = st.copy(color = fill, shadow = Shadow(Color.White.copy(alpha = 0.35f), Offset(0f, -2f), 0f)))
  }
}

@Composable
private fun ColumnScope.Cover(year: Int, e: Float) {
  Rise(e, 0f) { T("回顾我的", 40f, FontWeight.Black, Color.White) }
  Rise(e, 0.12f) {
    Box(Modifier.graphicsLayer { rotationZ = -4f }) { StickerText("$year", 104f) }
  }
  Rise(e, 0.3f) { T("账号星图", 40f, FontWeight.Black, Color.White) }
  Spacer(Modifier.height(18.dp))
  Rise(e, 0.45f) { Body("这一年你在哪些地方留下了账号，用了哪些身份，都在这几页里。只用这台设备上的数据，不上传。") }
}

@Composable
private fun TimelineRow(date: String, text: String, sub: String?, last: Boolean) {
  Row(Modifier.height(IntrinsicSize.Min)) {
    Column(Modifier.fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally) {
      Box(Modifier.padding(top = 8.dp).size(12.dp).clip(CircleShape).background(Color(0xFFFFB3D9)))
      if (!last) Box(Modifier.width(2.dp).weight(1f).background(Color.White.copy(alpha = 0.28f)))
    }
    Spacer(Modifier.width(16.dp))
    Column(Modifier.padding(bottom = if (last) 0.dp else 22.dp)) {
      T(date, 22f, FontWeight.Black, Color(0xFFFFB3D9))
      T(text, 17f, FontWeight.SemiBold, Color.White, Modifier.padding(top = 4.dp))
      if (sub != null) T(sub, 15f, FontWeight.Medium, Color.White.copy(alpha = 0.7f), Modifier.padding(top = 2.dp))
    }
  }
}

@Composable
private fun TopIdentity(i: Identity, x: YRIdentity) {
  Row(Modifier.fillMaxWidth().clip(RoundedCornerShape(24.dp)).background(Color.White.copy(alpha = 0.1f))
    .border(1.dp, Color.White.copy(alpha = 0.18f), RoundedCornerShape(24.dp)).padding(16.dp), verticalAlignment = Alignment.CenterVertically) {
    Box(Modifier.graphicsLayer { rotationZ = -6f }) { SmallCard(i, kindIcon(i), 92.dp, 60.dp) }
    Spacer(Modifier.width(16.dp))
    Column(Modifier.weight(1f)) {
      Row(verticalAlignment = Alignment.CenterVertically) {
        T("#1", 26f, FontWeight.Black, Color(0xFFFFD60A))
        Spacer(Modifier.width(8.dp))
        T(kindName(i), 12f, FontWeight.Bold, Color.Black, Modifier.clip(RoundedCornerShape(6.dp)).background(Color(0xFFFFD60A)).padding(horizontal = 6.dp, vertical = 1.dp))
      }
      T(Store.title(i), 20f, FontWeight.Bold, Color.White, lines = 1)
      T(if (x.yearCount > 0) "今年 +${x.yearCount} · 一共 ${x.total} 个 App" else "一共 ${x.total} 个 App", 13f, FontWeight.Medium, Color.White.copy(alpha = 0.72f))
    }
  }
}

@Composable
private fun RankRow(n: Int, i: Identity, x: YRIdentity) {
  Row(Modifier.fillMaxWidth().padding(vertical = 7.dp, horizontal = 4.dp), verticalAlignment = Alignment.CenterVertically) {
    T("#$n", 18f, FontWeight.Black, Color.White.copy(alpha = 0.55f), Modifier.width(40.dp))
    SmallCard(i, kindIcon(i), 34.dp, 22.dp)
    Spacer(Modifier.width(10.dp))
    T(Store.title(i), 16f, FontWeight.SemiBold, Color.White, Modifier.weight(1f), lines = 1)
    T(if (x.yearCount > 0) "+${x.yearCount}" else "${x.total}", 15f, FontWeight.Bold, Color.White.copy(alpha = 0.85f))
  }
}

@Composable
private fun MonthBars(m: List<Int>, best: Int, e: Float) {
  val mx = (m.maxOrNull() ?: 1).coerceAtLeast(1)
  Row(Modifier.fillMaxWidth().height(170.dp), horizontalArrangement = Arrangement.spacedBy(5.dp), verticalAlignment = Alignment.Bottom) {
    m.forEachIndexed { k, v ->
      val grow = ((e - 0.2f - k * 0.025f) / 0.5f).coerceIn(0f, 1f)
      Column(Modifier.weight(1f).fillMaxHeight(), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Bottom) {
        if (v > 0 && k + 1 == best) T("$v", 12f, FontWeight.Bold, Color(0xFFFFD60A))
        Box(Modifier.fillMaxWidth().height((6 + 130f * v / mx * grow).dp).clip(RoundedCornerShape(5.dp))
          .background(if (k + 1 == best) Color(0xFFFFD60A) else Color.White.copy(alpha = if (v > 0) 0.55f else 0.18f)))
        T("${k + 1}", 11f, FontWeight.Medium, Color.White.copy(alpha = 0.6f), Modifier.padding(top = 4.dp))
      }
    }
  }
}

@Composable
private fun Keyword(s: String) {
  Box(Modifier.padding(vertical = 6.dp).graphicsLayer { rotationZ = -3f }) {
    T(s, 48f, FontWeight.Black, Color.White,
      Modifier.clip(RoundedCornerShape(14.dp)).background(Color.Black.copy(alpha = 0.82f)).padding(horizontal = 16.dp, vertical = 6.dp))
  }
}

@Composable
private fun CatBar(c: YRCat, total: Int) {
  val f = c.count.toFloat() / total.coerceAtLeast(1)
  Column(Modifier.padding(vertical = 5.dp)) {
    Row { T(c.name, 15f, FontWeight.SemiBold, Color.White, Modifier.weight(1f)); T("${c.count} 个 · ${(f * 100).toInt()}%", 13f, FontWeight.Medium, Color.White.copy(alpha = 0.8f)) }
    Box(Modifier.padding(top = 5.dp).fillMaxWidth().height(8.dp).clip(RoundedCornerShape(4.dp)).background(Color.White.copy(alpha = 0.2f))) {
      Box(Modifier.fillMaxWidth(f.coerceIn(0.03f, 1f)).fillMaxHeight().clip(RoundedCornerShape(4.dp)).background(Color.White))
    }
  }
}

/** The summary image: fixed width, plain fills, so it records cleanly for sharing. */
@Composable
private fun SummaryCard(r: YearReport, rounded: Boolean = true) {
  val top = r.topIdentities.firstOrNull()?.let { Store.identity(it.id) }
  Column(Modifier.width(320.dp).clip(RoundedCornerShape(if (rounded) 28.dp else 0.dp))
    .drawBehind {
      drawRect(Brush.verticalGradient(listOf(hex("#2a1260"), hex("#c0306a"), hex("#ff8a00"))))
      val rnd = Random(r.year)
      repeat(40) { drawCircle(Color.White.copy(alpha = 0.25f + rnd.nextFloat() * 0.5f), 0.6f + rnd.nextFloat() * 1.6f, Offset(rnd.nextFloat() * size.width, rnd.nextFloat() * size.height * 0.6f)) }
    }.padding(22.dp)) {
    Row(verticalAlignment = Alignment.CenterVertically) {
      Image(painterResource(R.mipmap.ic_launcher_flat), null, Modifier.size(30.dp).clip(RoundedCornerShape(8.dp)))
      Spacer(Modifier.width(8.dp))
      T("星图年报", 16f, FontWeight.Bold, Color.White)
      Spacer(Modifier.weight(1f))
      T("${r.year}", 16f, FontWeight.Black, Color(0xFFFFD60A))
    }
    Spacer(Modifier.height(18.dp))
    T("年度关键词", 12f, FontWeight.SemiBold, Color.White.copy(alpha = 0.75f))
    T(r.keyword, 34f, FontWeight.Black, Color.White)
    Spacer(Modifier.height(16.dp))
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
      listOf("${r.added}" to "今年新增", "${r.total}" to "星图总数", "${r.daysTogether}" to "相伴天数").forEach { (n, l) ->
        Column(Modifier.weight(1f).clip(RoundedCornerShape(14.dp)).background(Color.Black.copy(alpha = 0.22f)).padding(vertical = 10.dp), horizontalAlignment = Alignment.CenterHorizontally) {
          T(n, 22f, FontWeight.Black, Color.White); T(l, 11f, FontWeight.Medium, Color.White.copy(alpha = 0.75f))
        }
      }
    }
    Spacer(Modifier.height(14.dp))
    if (top != null) T("主力身份 · ${kindName(top)} ${Store.title(top)}", 13f, FontWeight.SemiBold, Color.White, lines = 1)
    r.busiestMonth?.let { T("最勤快的月份 · ${it} 月", 13f, FontWeight.SemiBold, Color.White, Modifier.padding(top = 4.dp)) }
    r.cats.firstOrNull()?.let { T("最常记的分类 · ${it.name}", 13f, FontWeight.SemiBold, Color.White, Modifier.padding(top = 4.dp)) }
    val lastAdds = Store.realData().accounts.filter { it.demo != true && it.date().year == r.year }.sortedByDescending { it.createdAt }.take(7)
    if (lastAdds.isNotEmpty()) Row(Modifier.padding(top = 14.dp), horizontalArrangement = Arrangement.spacedBy(6.dp)) { lastAdds.forEach { AppIcon(it, 32.dp) } }
    Spacer(Modifier.height(16.dp))
    T("账号星图 · huichen.dev/account-atlas", 11f, FontWeight.Medium, Color.White.copy(alpha = 0.7f))
  }
}

@Composable
private fun ShareSummaryButton(r: YearReport) {
  val ctx = LocalContext.current
  val scope = rememberCoroutineScope()
  val layer = rememberGraphicsLayer()
  var busy by remember { mutableStateOf(false) }
  // an off-screen copy of the summary card, recorded for the image and never drawn. 3.0.1: laid out at its own
  // size (unbounded): inside the 1 dp box it used to be squeezed to 1 dp, so the shared picture was a tiny dot.
  Box(Modifier.size(1.dp)) {
    Box(Modifier.wrapContentSize(Alignment.TopStart, unbounded = true).drawWithContent { layer.record { this@drawWithContent.drawContent() } }) {
      SummaryCard(r, rounded = false)   // 3.0: full bleed, no white corners once shared
    }
  }
  fun go(save: Boolean) {
    if (busy) return
    busy = true
    scope.launch {
      runCatching {
        delay(50)
        val bmp = ShareImage.soft(layer.toImageBitmap())
        val name = "星图年报-${r.year}"
        if (save) { if (ShareImage.save(ctx, bmp, name)) Store.show("已保存到相册") }
        else ShareImage.share(ctx, bmp, name, "分享星图年报")
      }.onFailure { Store.show("图片没生成成功") }
      busy = false
    }
  }
  Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
    Row(Modifier.clip(RoundedCornerShape(50)).background(Color.White.copy(alpha = 0.18f)).press { go(true) }
      .padding(horizontal = 18.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
      T(if (busy) "生成中…" else "保存图片", 15f, FontWeight.Bold, Color.White)
    }
    Row(Modifier.clip(RoundedCornerShape(50)).background(Color(0xFFFFD60A)).press { go(false) }
      .padding(horizontal = 18.dp, vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
      T("分享", 15f, FontWeight.Bold, Color.Black)
    }
  }
}

/** A slowly twinkling star field, the same stars for the same page. */
@Composable
private fun BoxScope.StarField(seed: Int) {
  val stars = remember(seed) { val r = Random(seed); List(70) { floatArrayOf(r.nextFloat(), r.nextFloat(), 0.5f + r.nextFloat() * 1.6f, r.nextFloat() * 6.28f) } }
  val ctx = LocalContext.current
  val still = remember { Splash.reduceMotion(ctx) }
  val t by rememberInfiniteTransition(label = "stars").animateFloat(0f, 6.28f, infiniteRepeatable(tween(6000, easing = LinearEasing), RepeatMode.Restart), label = "tw")
  Canvas(Modifier.matchParentSize()) {
    stars.forEach { s ->
      val a = if (still) 0.6f else 0.35f + 0.45f * (0.5f + 0.5f * sin(t + s[3]))
      drawCircle(Color.White.copy(alpha = a), s[2].dp.toPx(), Offset(s[0] * size.width, s[1] * size.height))
    }
  }
}
