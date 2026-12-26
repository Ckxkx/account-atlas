package dev.huichen.atlas

import okhttp3.HttpUrl.Companion.toHttpUrl
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Assert.assertNull
import org.junit.Assert.assertThrows
import org.junit.Test

/** WebDAV 同步: older gist configs still decode, and the server address is normalized */
class WebDavSyncTest {
  @Test fun oldGistConfDecodes() {
    val old = """{"provider":"gitee","token":"t","salt":"c2FsdA==","key":"a2V5","gistId":"abc","at":1.0}"""
    val c = JSON.decodeFromString(SyncConf.serializer(), old)
    assertEquals("abc", c.gistId)
    assertNull(c.url); assertNull(c.user)
  }

  @Test fun davConfRoundTrips() {
    val c = SyncConf("webdav", "app-pass", "c2FsdA==", "a2V5", null, 0.0, Sync.DAV_JIANGUOYUN, "me@example.com")
    val back = JSON.decodeFromString(SyncConf.serializer(), JSON.encodeToString(SyncConf.serializer(), c))
    assertEquals(c, back)
  }

  @Test fun davBase() {
    assertEquals("https://dav.jianguoyun.com/dav/", Sync.davBase(" https://dav.jianguoyun.com/dav "))
    assertEquals("https://dav.jianguoyun.com/dav/", Sync.davBase("dav.jianguoyun.com/dav/"))
    assertEquals("http://192.168.1.2:5005/", Sync.davBase("http://192.168.1.2:5005"))
    assertThrows(SyncError::class.java) { Sync.davBase("  ") }
    assertEquals("dav.jianguoyun.com", Sync.davHost(Sync.DAV_JIANGUOYUN))
    assertEquals("http://nas.local:5005/", Sync.davBase("http://nas.local:5005"))
    assertEquals("http://[fd00::2]:5005/", Sync.davBase("http://[fd00::2]:5005/"))
    assertEquals("https://app.koofr.net/dav/Koofr/", Sync.davBase("https://app.koofr.net/dav/Koofr"))
    assertThrows(SyncError::class.java) { Sync.davBase("http://dav.example.com/dav/") }   // cleartext to a public host
    assertThrows(SyncError::class.java) { Sync.davBase("https://NAS地址:5006/") }          // template left as is
  }

  @Test fun cleartextRejectsPublicAndAmbiguousAddresses() {
    listOf("http://203.0.113.10/dav/", "http://[2001:db8::1]/dav/", "http://010.1.2.3/dav/", "http://123456/dav/").forEach { url ->
      assertThrows(SyncError::class.java) { Sync.davBase(url) }
    }
    assertEquals("http://[::ffff:192.168.1.2]/", Sync.davBase("http://[::ffff:192.168.1.2]/"))
    assertEquals("http://172.31.1.1/", Sync.davBase("http://172.31.1.1/"))
    assertThrows(SyncError::class.java) { Sync.davBase("https://name:pass@dav.example.com/") }
    assertThrows(SyncError::class.java) { Sync.davBase("https://dav.example.com/?a=b") }
  }

  @Test fun authenticatedRedirectsKeepOriginAndMethod() {
    val from = "https://dav.example.com/a".toHttpUrl()
    val same = "https://dav.example.com/b".toHttpUrl()
    assertTrue(SyncTransport.canFollow(from, same, "GET", 302, authenticated = true))
    assertTrue(SyncTransport.canFollow(from, same, "PUT", 307, authenticated = true))
    assertFalse(SyncTransport.canFollow(from, same, "PUT", 302, authenticated = true))
    assertFalse(SyncTransport.canFollow(from, "http://dav.example.com/b".toHttpUrl(), "GET", 302, authenticated = true))
    assertFalse(SyncTransport.canFollow(from, "https://example.com/b".toHttpUrl(), "GET", 302, authenticated = true))
    assertFalse(SyncTransport.canFollow(from, "https://dav.example.com:8443/b".toHttpUrl(), "GET", 302, authenticated = true))
    assertTrue(SyncTransport.canFollow(from, "https://cdn.example.com/a".toHttpUrl(), "GET", 302, authenticated = false))
  }

  @Test fun davPresets() {
    assertEquals(listOf("坚果云", "群晖 NAS", "Nextcloud", "AList", "InfiniCLOUD", "Koofr", "pCloud", "自定义"), Sync.DAV_PRESETS.map { it.name })
    Sync.DAV_PRESETS.filter { !it.template && it.url.isNotEmpty() }.forEach { Sync.davBase(it.url) }
    Sync.DAV_PRESETS.filter { it.template }.forEach { p -> assertThrows(SyncError::class.java) { Sync.davBase(p.url) } }
  }
}
