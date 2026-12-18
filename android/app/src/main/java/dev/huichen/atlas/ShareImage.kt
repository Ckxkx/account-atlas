package dev.huichen.atlas

import android.Manifest
import android.content.ClipData
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/** 3.0.1: the share card / 年报 picture, saved straight to the gallery or handed to another app as an image.
 *  A GraphicsLayer gives a hardware bitmap on Android 13+; it is copied to a plain ARGB one before it is written. */
object ShareImage {
  fun soft(img: ImageBitmap): Bitmap {
    val b = img.asAndroidBitmap()
    return if (Build.VERSION.SDK_INT >= 26 && b.config == Bitmap.Config.HARDWARE) b.copy(Bitmap.Config.ARGB_8888, false) else b
  }

  /** 保存到相册: Pictures/账号星图. Android 10+ needs no permission; 8–9 ask for storage once. */
  suspend fun save(ctx: Context, bmp: Bitmap, name: String): Boolean {
    if (Build.VERSION.SDK_INT < 29 &&
      ContextCompat.checkSelfPermission(ctx, Manifest.permission.WRITE_EXTERNAL_STORAGE) != PackageManager.PERMISSION_GRANTED) {
      ctx.fragmentActivity()?.let { ActivityCompat.requestPermissions(it, arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 41) }
      Store.show("允许存储权限后再点一次保存")
      return false
    }
    return withContext(Dispatchers.IO) {
      runCatching {
        val file = "$name.png"
        if (Build.VERSION.SDK_INT >= 29) {
          val v = ContentValues().apply {
            put(MediaStore.Images.Media.DISPLAY_NAME, file)
            put(MediaStore.Images.Media.MIME_TYPE, "image/png")
            put(MediaStore.Images.Media.RELATIVE_PATH, Environment.DIRECTORY_PICTURES + "/账号星图")
            put(MediaStore.Images.Media.IS_PENDING, 1)
          }
          val r = ctx.contentResolver
          val uri = r.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, v) ?: return@runCatching false
          r.openOutputStream(uri)?.use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) } ?: return@runCatching false
          r.update(uri, ContentValues().apply { put(MediaStore.Images.Media.IS_PENDING, 0) }, null, null)
          true
        } else {
          @Suppress("DEPRECATION")
          val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_PICTURES), "账号星图").apply { mkdirs() }
          val f = File(dir, file)
          f.outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) }
          @Suppress("DEPRECATION")
          ctx.sendBroadcast(Intent(Intent.ACTION_MEDIA_SCANNER_SCAN_FILE, android.net.Uri.fromFile(f)))
          true
        }
      }.getOrDefault(false)
    }
  }

  /** the system share sheet with the picture itself (ClipData too, so the receiving app can read it) */
  suspend fun share(ctx: Context, bmp: Bitmap, name: String, title: String) {
    val file = withContext(Dispatchers.IO) {
      val dir = File(ctx.cacheDir, "share").apply { mkdirs() }
      File(dir, "$name.png").also { f -> f.outputStream().use { bmp.compress(Bitmap.CompressFormat.PNG, 100, it) } }
    }
    val uri = FileProvider.getUriForFile(ctx, ctx.packageName + ".share", file)
    val send = Intent(Intent.ACTION_SEND).setType("image/png").putExtra(Intent.EXTRA_STREAM, uri)
      .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
    send.clipData = ClipData.newRawUri(name, uri)
    AppLock.expectReturn()
    ctx.startActivity(Intent.createChooser(send, title).addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION))
  }
}
