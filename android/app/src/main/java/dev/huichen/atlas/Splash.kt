package dev.huichen.atlas

import android.content.Context
import android.provider.Settings
import androidx.compose.animation.core.Animatable
import androidx.compose.animation.core.FastOutSlowInEasing
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.size
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.unit.dp
import kotlinx.coroutines.delay
import kotlin.math.cos
import kotlin.math.sin

/** 启动画面 (经典 icon: 「星图点亮」): the system splash (icon on the page colour) hands over to this overlay at the same
 *  size and place; thin constellation lines and small stars draw outward from the icon while it settles
 *  (0.92 → 1, soft glow), then everything fades into the first screen. ≤ 1.2 s, a tap skips it.
 *  Not shown with the 应用锁 on (the lock screen comes first), with animations turned off, or for the CI
 *  screenshot launches; dialogs (更新, 合并, 上次意外退出) wait until it is gone.
 *  星轨 icon (the default since 2.8): 「星轨划过」 instead — three orbits tilted like the icon's sweep around it, comet heads with fading
 *  tails that leave their small stars lit, same timing and rules. */
object Splash {
  var on by mutableStateOf(false)
  /** 星轨 (2.8 default) unless the App 图标 is 「经典」 (AppIcon): the 「星轨划过」 variant, else 「星图点亮」. The system
   *  launch screen already shows the matching icon (ClassicActivity's theme for 经典), so both overlays start with
   *  the icon in place. */
  var star = true

  /** animations off in 开发者选项 / 无障碍 (remove animations) */
  fun reduceMotion(ctx: Context): Boolean =
    runCatching { Settings.Global.getFloat(ctx.contentResolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }.getOrDefault(false)

  /** the icon's visible size on the system splash: 128dp inside its 288dp box (atlas_splash_icon) */
  const val ICON_DP = 128

  /** constellation chains, in icon sizes from the centre; each starts just outside the icon */
  val chains: List<List<Offset>> = listOf(
    listOf(Offset(0.62f, -0.55f), Offset(1.0f, -0.95f), Offset(0.9f, -1.45f)),
    listOf(Offset(-0.62f, 0.58f), Offset(-1.05f, 0.95f), Offset(-0.92f, 1.5f)),
    listOf(Offset(-0.6f, -0.62f), Offset(-1.1f, -0.85f)),
    listOf(Offset(0.6f, 0.62f), Offset(1.15f, 0.55f), Offset(1.05f, 1.15f)),
  )
  /** a few loose stars that just fade in */
  val loose: List<Offset> = listOf(Offset(0.25f, -1.25f), Offset(-0.3f, 1.2f), Offset(1.25f, -0.2f), Offset(-1.25f, 0.2f))
  /** 星轨: orbits around the icon (icon sizes, start / star angles in degrees), tilted -30° like the orbit on
   *  the icon; each sweeps 220° as a comet head with a fading tail and lights its stars (same as Splash.swift) */
  class Orbit(val rx: Float, val start: Float, val stars: List<Float>)
  val orbits = listOf(Orbit(0.80f, 200f, listOf(80f, 170f)), Orbit(1.10f, 20f, listOf(60f, 140f, 215f)), Orbit(1.42f, 120f, listOf(100f, 190f)))
  const val ORBIT_RATIO = 0.36f; const val ORBIT_TILT = -30f; const val SWEEP = 220f; const val TAIL = 130f
  fun orbitProgress(k: Int, t: Float): Float { val q = ((t - k * 0.08f) / 0.8f).coerceIn(0f, 1f); return 1 - (1 - q) * (1 - q) }
  fun orbitPoint(o: Orbit, a: Float, c: Offset, u: Float): Offset {
    val r = Math.toRadians(a.toDouble()); val tl = Math.toRadians(ORBIT_TILT.toDouble())
    val x = cos(r) * o.rx * u; val y = sin(r) * o.rx * ORBIT_RATIO * u
    return Offset(c.x + (x * cos(tl) - y * sin(tl)).toFloat(), c.y + (x * sin(tl) + y * cos(tl)).toFloat())
  }
  /** star colours taken from the icon */
  val tints = listOf(Color(0xFFFF6B7A), Color(0xFF4A5BFF), Color(0xFFFF9A3C), Color(0xFF5AA2FF))
}

@Composable
fun LaunchSplash() {
  if (!Splash.on) return
  val dark = isSystemInDarkTheme()   // the system splash follows the system, not the app's own theme
  val bg = if (dark) Color.Black else Color(0xFFF2F2F7)
  val ink = if (dark) Color.White.copy(alpha = 0.55f) else Color(0xFF3C3C43).copy(alpha = 0.42f)
  val draw = remember { Animatable(0f) }
  val fade = remember { Animatable(1f) }
  var skip by remember { mutableStateOf(false) }
  LaunchedEffect(skip) {
    if (!skip) { draw.animateTo(1f, tween(800, easing = FastOutSlowInEasing)); delay(100) }
    fade.animateTo(0f, tween(if (skip) 180 else 300))
    Splash.on = false
  }
  Box(Modifier.fillMaxSize().graphicsLayer { alpha = fade.value }
    .clickable(remember { MutableInteractionSource() }, null) { skip = true }, contentAlignment = Alignment.Center) {
    Canvas(Modifier.fillMaxSize()) {
      drawRect(bg)
      val c = Offset(size.width / 2, size.height / 2)
      val u = Splash.ICON_DP.dp.toPx()
      val t = draw.value
      // soft glow behind the icon (星轨: the icon's black and white with a faint cool glow)
      if (Splash.star) drawCircle(Brush.radialGradient(listOf(Color(0xFF9EB3FF).copy(alpha = (if (dark) 0.22f else 0.30f) * t), Color(0xFF9EB3FF).copy(alpha = 0.08f * t), Color.Transparent),
        center = c, radius = u * 1.15f), radius = u * 1.15f, center = c)
      else drawCircle(Brush.radialGradient(listOf(Color(0xFFFF8A5C).copy(alpha = 0.30f * t), Color(0xFF5A6BFF).copy(alpha = 0.12f * t), Color.Transparent),
        center = c, radius = u * 1.15f), radius = u * 1.15f, center = c)
      if (Splash.star) {
        val trail = if (dark) Color.White.copy(alpha = 0.8f) else Color(0xFF1C1C1E).copy(alpha = 0.7f)
        val head = if (dark) Color.White else Color(0xFF1C1C1E)
        Splash.orbits.forEachIndexed { k, o ->
          val q = Splash.orbitProgress(k, t)
          if (q <= 0f) return@forEachIndexed
          val done = Splash.SWEEP * q; val h = o.start + done; val len = minOf(Splash.TAIL, done)
          val n = 32
          for (i in 0 until n) {
            val f0 = i.toFloat() / n; val f1 = (i + 1f) / n
            drawLine(trail.copy(alpha = trail.alpha * f1 * f1 * 0.9f), Splash.orbitPoint(o, h - len * (1 - f0), c, u),
              Splash.orbitPoint(o, h - len * (1 - f1), c, u), (0.6f + 1.0f * f1).dp.toPx(), StrokeCap.Round)
          }
          o.stars.forEach { a ->
            if (done >= a) {
              val on = ((done - a) / 25f).coerceAtMost(1f); val p = Splash.orbitPoint(o, o.start + a, c, u); val r = 2.2.dp.toPx() * on
              drawCircle(head.copy(alpha = 0.18f), radius = r * 2.2f, center = p)
              drawCircle(head, radius = r, center = p)
            }
          }
          val hp = Splash.orbitPoint(o, h, c, u); val fh = 1f - (q - 0.85f).coerceAtLeast(0f) / 0.15f * 0.6f
          drawCircle(head.copy(alpha = 0.22f * fh), radius = 6.dp.toPx(), center = hp)
          drawCircle(head.copy(alpha = fh), radius = 2.6.dp.toPx(), center = hp)
        }
        Splash.loose.forEachIndexed { k, p ->
          val on = ((t - 0.4f - k * 0.08f) / 0.3f).coerceIn(0f, 1f)
          if (on > 0f) drawCircle(trail.copy(alpha = trail.alpha * on), radius = 1.6.dp.toPx() * on, center = c + p * (u * 1.05f))
        }
        return@Canvas
      }
      val line = 1.dp.toPx(); val dot = 2.4.dp.toPx()
      Splash.chains.forEachIndexed { k, pts ->
        // each chain starts a little after the one before and draws its segments in turn
        val q = ((t - k * 0.07f) / 0.75f).coerceIn(0f, 1f)
        if (q <= 0f) return@forEachIndexed
        val segs = pts.size - 1
        val tint = Splash.tints[k % Splash.tints.size]
        for (j in 0 until segs) {
          val sq = (q * segs - j).coerceIn(0f, 1f)
          if (sq <= 0f) break
          val a = c + pts[j] * u; val b = c + pts[j + 1] * u
          drawLine(ink.copy(alpha = ink.alpha * sq), a, a + (b - a) * sq, line, StrokeCap.Round)
        }
        pts.forEachIndexed { j, p ->
          val at = if (segs == 0) 0f else j.toFloat() / segs
          val on = ((q - at * 0.92f) / 0.15f).coerceIn(0f, 1f)
          if (on > 0f) {
            drawCircle(tint.copy(alpha = 0.35f * on), radius = dot * 2.2f * on, center = c + p * u)
            drawCircle(if (dark) Color.White.copy(alpha = on) else tint.copy(alpha = on), radius = dot * on, center = c + p * u)
          }
        }
      }
      Splash.loose.forEachIndexed { k, p ->
        val on = ((t - 0.35f - k * 0.08f) / 0.3f).coerceIn(0f, 1f)
        if (on > 0f) drawCircle(ink.copy(alpha = ink.alpha * on), radius = dot * 0.7f, center = c + p * u)
      }
    }
    val s = 0.92f + 0.08f * draw.value
    Image(painterResource(if (Splash.star) R.drawable.atlas_rounded_icon else R.drawable.atlas_rounded_icon_classic), null, Modifier.size(Splash.ICON_DP.dp).graphicsLayer { scaleX = s; scaleY = s })
  }
}
