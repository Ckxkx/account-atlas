import java.awt.AlphaComposite
import java.awt.RenderingHints
import java.awt.geom.RoundRectangle2D
import java.awt.image.BufferedImage
import javax.imageio.ImageIO

plugins {
  id("com.android.application")
  id("org.jetbrains.kotlin.android")
  id("org.jetbrains.kotlin.plugin.compose")
  id("org.jetbrains.kotlin.plugin.serialization")
}

// Release signing comes from CI secrets (see .github/workflows/android.yml). Without them the
// release build falls back to the debug key, so local builds still work.
val ksFile = System.getenv("ATLAS_KEYSTORE")?.let { file(it) }
val ksPass = System.getenv("ATLAS_KEYSTORE_PASSWORD")

android {
  namespace = "dev.huichen.atlas"
  compileSdk = 36

  defaultConfig {
    applicationId = "dev.huichen.atlas"
    minSdk = 26
    targetSdk = 36
    versionCode = (System.getenv("ATLAS_BUILD") ?: "1").toInt()
    versionName = System.getenv("ATLAS_VERSION") ?: "dev"
  }

  signingConfigs {
    if (ksFile != null && ksFile.exists() && ksPass != null) {
      create("release") {
        storeFile = ksFile
        storePassword = ksPass
        keyAlias = "atlas"
        keyPassword = ksPass
        enableV1Signing = true
        enableV2Signing = true
      }
    }
  }

  buildTypes {
    release {
      isMinifyEnabled = true
      isShrinkResources = true
      proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
      signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
    }
  }
  compileOptions {
    sourceCompatibility = JavaVersion.VERSION_17
    targetCompatibility = JavaVersion.VERSION_17
  }
  buildFeatures { compose = true }
  packaging { resources.excludes += "/META-INF/{AL2.0,LGPL2.1}" }
  // 2.6: the cross-platform backup test vector lives in the repo's tools/testvectors (shared with web + iOS)
  sourceSets["test"].resources.srcDir("../../tools/testvectors")
}

kotlin { jvmToolchain(17) }

dependencies {
  val bom = platform("androidx.compose:compose-bom:2025.06.00")
  implementation(bom)
  implementation("androidx.compose.ui:ui")
  implementation("androidx.compose.foundation:foundation")
  implementation("androidx.compose.material3:material3")
  implementation("androidx.compose.material:material-icons-extended")
  implementation("androidx.activity:activity-compose:1.10.1")
  implementation("androidx.core:core-ktx:1.16.0")
  // 2.6 应用锁 / export check: BiometricPrompt (fingerprint / face, or the screen-lock PIN / pattern / password)
  implementation("androidx.biometric:biometric:1.1.0")
  implementation("androidx.fragment:fragment-ktx:1.8.9")
  implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
  implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
  implementation("com.squareup.okhttp3:okhttp:4.12.0")
  // Installs the baseline profiles that Compose / Material3 ship inside their AARs at install time.
  // Without it a sideloaded APK (蓝奏云, no Play cloud profiles) runs Compose interpreted / JIT for days,
  // which is what made every sheet's slide-up stutter on its first frames.
  implementation("androidx.profileinstaller:profileinstaller:1.4.1")
  // launch screen: the system splash on every API level (static icon), then the Compose 「星轨划过」 overlay
  implementation("androidx.core:core-splashscreen:1.0.1")
  testImplementation("junit:junit:4.13.2")
}

// ---------------------------------------------------------------------------------------------
// Preset app icons: reuse the repo's /icons folder (shared with web + iOS) instead of a copy.
abstract class CopyIcons : DefaultTask() {
  @get:InputDirectory abstract val source: DirectoryProperty
  @get:OutputDirectory abstract val outputDir: DirectoryProperty
  @TaskAction fun run() {
    val out = outputDir.get().asFile.resolve("icons")
    out.deleteRecursively(); out.mkdirs()
    source.get().asFile.listFiles { f -> f.name.endsWith(".png") }?.forEach { it.copyTo(out.resolve(it.name), true) }
  }
}

// Official card backgrounds: the repo's /backgrounds folder (shared with web + iOS) → assets/backgrounds/<id>.jpg.
// Only the pictures are copied (the folder's README.md stays out of the APK).
abstract class CopyBackgrounds : DefaultTask() {
  @get:InputDirectory abstract val source: DirectoryProperty
  @get:OutputDirectory abstract val outputDir: DirectoryProperty
  @TaskAction fun run() {
    val out = outputDir.get().asFile.resolve("backgrounds")
    out.deleteRecursively(); out.mkdirs()
    source.get().asFile.listFiles { f -> f.name.endsWith(".jpg") }?.forEach { it.copyTo(out.resolve(it.name), true) }
  }
}

// 3.0 头像: the built-in animated avatars, the repo's /avatars folder (shared with iOS; Google Noto Emoji,
// CC BY 4.0) → assets/avatars/<codepoint>.webp. Only the pictures are copied (README.md stays out of the APK).
abstract class CopyAvatars : DefaultTask() {
  @get:InputDirectory abstract val source: DirectoryProperty
  @get:OutputDirectory abstract val outputDir: DirectoryProperty
  @TaskAction fun run() {
    val out = outputDir.get().asFile.resolve("avatars")
    out.deleteRecursively(); out.mkdirs()
    source.get().asFile.listFiles { f -> f.name.endsWith(".webp") }?.forEach { it.copyTo(out.resolve(it.name), true) }
  }
}

// Launcher icon: ONE source image, android/icon-src/icon-star-1024.png (square, full-bleed artwork, the 星轨 logo).
// Swap that file to change the logo; mipmaps are generated from it at build time.
abstract class GenLauncherIcons : DefaultTask() {
  @get:InputFile abstract val source: RegularFileProperty
  // 2.8 新 Logo: the old 星图 artwork stays selectable as 「经典」 (icon-src/icon-classic-1024.png), emitted as
  // @mipmap/ic_launcher_classic for its activity-alias plus its own launch-screen / splash-overlay drawables
  @get:InputFile abstract val classicSource: RegularFileProperty
  @get:OutputDirectory abstract val outputDir: DirectoryProperty
  @TaskAction fun run() {
    val src = ImageIO.read(source.get().asFile)
    val classic = ImageIO.read(classicSource.get().asFile)
    val root = outputDir.get().asFile
    root.deleteRecursively()
    fun scaled(img: BufferedImage, n: Int): BufferedImage {
      // step down for quality
      var cur = img
      while (cur.width / 2 >= n) {
        val h = BufferedImage(cur.width / 2, cur.height / 2, BufferedImage.TYPE_INT_ARGB)
        val g = h.createGraphics()
        g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BILINEAR)
        g.drawImage(cur, 0, 0, h.width, h.height, null); g.dispose(); cur = h
      }
      val o = BufferedImage(n, n, BufferedImage.TYPE_INT_ARGB)
      val g = o.createGraphics()
      g.setRenderingHint(RenderingHints.KEY_INTERPOLATION, RenderingHints.VALUE_INTERPOLATION_BICUBIC)
      g.setRenderingHint(RenderingHints.KEY_RENDERING, RenderingHints.VALUE_RENDER_QUALITY)
      g.drawImage(cur, 0, 0, n, n, null); g.dispose()
      return o
    }
    val dens = mapOf("mdpi" to 1.0, "hdpi" to 1.5, "xhdpi" to 2.0, "xxhdpi" to 3.0, "xxxhdpi" to 4.0)
    // adaptive background layer: 108dp, artwork drawn at 86dp in the middle and its edges
    // stretched outwards, so the launcher mask (~72dp) shows the whole glyph
    fun adaptive(img: BufferedImage, k: Double): BufferedImage {
      val full = (108 * k).toInt(); val inner = (86 * k).toInt(); val off = (full - inner) / 2
      val art = scaled(img, inner)
      val bg = BufferedImage(full, full, BufferedImage.TYPE_INT_ARGB)
      for (y in 0 until full) for (x in 0 until full) {
        val sx = (x - off).coerceIn(0, inner - 1); val sy = (y - off).coerceIn(0, inner - 1)
        bg.setRGB(x, y, art.getRGB(sx, sy) or (0xff shl 24))
      }
      return bg
    }
    for ((d, k) in dens) {
      val dir = root.resolve("mipmap-$d"); dir.mkdirs()
      ImageIO.write(adaptive(src, k), "png", dir.resolve("ic_launcher_art.png"))
      ImageIO.write(adaptive(classic, k), "png", dir.resolve("ic_launcher_classic_art.png"))
      // plain square for in-app use (toast, 应用锁, 关于, 分享图) and legacy launchers: always 星轨
      ImageIO.write(scaled(src, (48 * k).toInt()), "png", dir.resolve("ic_launcher_flat.png"))
    }
    // the icon as a rounded square (same artwork, launcher-like corners): home-screen widget + its preview,
    // and the launch screen (the system masks that one with a 192dp circle, so it sits at 128dp in a 288dp box)
    fun rounded(n: Int, img: BufferedImage = src): BufferedImage {
      val art = scaled(img, n)
      val o = BufferedImage(n, n, BufferedImage.TYPE_INT_ARGB)
      val g = o.createGraphics()
      g.setRenderingHint(RenderingHints.KEY_ANTIALIASING, RenderingHints.VALUE_ANTIALIAS_ON)
      g.fill(RoundRectangle2D.Float(0f, 0f, n.toFloat(), n.toFloat(), n * 0.45f, n * 0.45f))
      g.composite = AlphaComposite.SrcIn
      g.drawImage(art, 0, 0, null); g.dispose()
      return o
    }
    val nodpi = root.resolve("drawable-nodpi"); nodpi.mkdirs()
    ImageIO.write(rounded(512), "png", nodpi.resolve("atlas_rounded_icon.png"))
    // 经典 versions for its launch screen (ClassicActivity's theme) and the 「星图点亮」 overlay
    ImageIO.write(rounded(512, classic), "png", nodpi.resolve("atlas_rounded_icon_classic.png"))
    for ((img, name) in listOf(src to "atlas_splash_icon", classic to "atlas_splash_icon_classic")) {
      val box = 864; val n = 384   // 288dp : 128dp
      val o = BufferedImage(box, box, BufferedImage.TYPE_INT_ARGB)
      val g = o.createGraphics(); g.drawImage(rounded(n, img), (box - n) / 2, (box - n) / 2, null); g.dispose()
      ImageIO.write(o, "png", nodpi.resolve("$name.png"))
    }
    val any = root.resolve("mipmap-anydpi-v26"); any.mkdirs()
    val xml = """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
  <background android:drawable="@mipmap/ic_launcher_art"/>
  <foreground android:drawable="@android:color/transparent"/>
</adaptive-icon>
"""
    any.resolve("ic_launcher.xml").writeText(xml)
    any.resolve("ic_launcher_round.xml").writeText(xml)
    val classicXml = xml.replace("@mipmap/ic_launcher_art", "@mipmap/ic_launcher_classic_art")
    any.resolve("ic_launcher_classic.xml").writeText(classicXml)
    any.resolve("ic_launcher_classic_round.xml").writeText(classicXml)
  }
}

val copyIcons = tasks.register<CopyIcons>("copyPresetIcons") {
  source.set(rootProject.layout.projectDirectory.dir("../icons"))
}
val copyBackgrounds = tasks.register<CopyBackgrounds>("copyCardBackgrounds") {
  source.set(rootProject.layout.projectDirectory.dir("../backgrounds"))
}
val copyAvatars = tasks.register<CopyAvatars>("copyAvatars") {
  source.set(rootProject.layout.projectDirectory.dir("../avatars"))
}
val genLauncher = tasks.register<GenLauncherIcons>("genLauncherIcons") {
  source.set(rootProject.layout.projectDirectory.file("icon-src/icon-star-1024.png"))
  classicSource.set(rootProject.layout.projectDirectory.file("icon-src/icon-classic-1024.png"))
}

androidComponents {
  onVariants { v ->
    v.sources.assets?.addGeneratedSourceDirectory(copyIcons, CopyIcons::outputDir)
    v.sources.assets?.addGeneratedSourceDirectory(copyBackgrounds, CopyBackgrounds::outputDir)
    v.sources.assets?.addGeneratedSourceDirectory(copyAvatars, CopyAvatars::outputDir)
    v.sources.res?.addGeneratedSourceDirectory(genLauncher, GenLauncherIcons::outputDir)
  }
}
