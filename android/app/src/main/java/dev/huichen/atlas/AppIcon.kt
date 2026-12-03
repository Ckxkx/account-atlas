package dev.huichen.atlas

import android.content.ComponentName
import android.content.Context
import android.content.pm.PackageManager

// 2.7 可更换图标: two launcher activity-aliases (AndroidManifest), exactly one enabled.
// "" = 默认 (.LauncherDefault), "star" = 星轨 (.LauncherStar). The state lives in the package manager, not in Store,
// so it is never synced or backed up and survives clearing app data the same way the launcher does.
object AppIcon {
  val options = listOf("" to "默认", "star" to "星轨")
  private fun alias(ctx: Context, key: String) =
    ComponentName(ctx, "${ctx.packageName}.${if (key == "star") "LauncherStar" else "LauncherDefault"}")

  /** the launcher entry that is enabled now (the widget opens the app through it) */
  fun launcher(ctx: Context): ComponentName = alias(ctx, current(ctx))

  fun current(ctx: Context): String {
    val st = ctx.packageManager.getComponentEnabledSetting(alias(ctx, "star"))
    return if (st == PackageManager.COMPONENT_ENABLED_STATE_ENABLED) "star" else ""
  }

  fun set(ctx: Context, key: String) {
    if (key == current(ctx)) return
    val pm = ctx.packageManager
    // enable the new one first so there is never a moment with no launcher entry
    pm.setComponentEnabledSetting(alias(ctx, key), PackageManager.COMPONENT_ENABLED_STATE_ENABLED, PackageManager.DONT_KILL_APP)
    pm.setComponentEnabledSetting(alias(ctx, if (key == "star") "" else "star"), PackageManager.COMPONENT_ENABLED_STATE_DISABLED, PackageManager.DONT_KILL_APP)
    AtlasWidget.refreshAll(ctx)
  }
}
