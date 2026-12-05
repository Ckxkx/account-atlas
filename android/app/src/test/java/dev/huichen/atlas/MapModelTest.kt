package dev.huichen.atlas

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 关系图: deleting from the map leaves nothing pointing at the deleted id, and the focus never outlives its node */
class MapModelTest {
  private val data = AtlasData(
    identities = listOf(
      Identity("e1", "email", "me@gmail.com"),
      Identity("e2", "email", "Me@Gmail.com"),                  // duplicate of e1 (same node)
      Identity("p1", "phone", "+86 138 0000 1234"),
      Identity("p2", "phone", "+86 170 0000 5678"),
      Identity("w1", "login", "atlas_wx", provider = "wechat", via = "p1"),
      Identity("q1", "login", "12345", provider = "qq", via = "p1", vias = listOf("p1", "e1")),
      Identity("f1", "login", "atlas.fb", provider = "facebook", via = "e1"),
    ),
    accounts = listOf(
      Account("a1", "12306", "12306.cn", "出行", listOf("e1", "p1"), createdAt = 1.0),
      Account("a2", "美团", "meituan.com", "生活", listOf("w1"), createdAt = 1.0),
      Account("a3", "GitHub", "github.com", "工具", listOf("e2"), createdAt = 1.0),
      Account("a4", "银行", "bank.cn", "金融", listOf("p1"), createdAt = 1.0),
    ),
  )

  private fun refs(d: AtlasData): Set<String> =
    d.identities.flatMap { it.bindIds }.toSet() + d.accounts.flatMap { it.identityIds }

  @Test fun layoutBeforeDelete() {
    val m = MapModel(data)
    assertEquals(listOf("e1", "p1", "p2", "w1", "q1", "f1"), m.ids.map { it.id })
    assertEquals(listOf("e1", "e2"), m.members["e1"])
    assertTrue("e1" to "a3" in m.threads)                       // through the duplicate
    assertTrue("p1" to "a4" in m.threads)
  }

  @Test fun deletingABoundPhoneFromTheMap() {
    val m0 = MapModel(data)
    val focus = "p1"                                             // tapped once on the map, then opened and deleted
    val d = data.withoutIdentity("p1")
    val m = MapModel(d)
    assertFalse(d.identities.any { it.id == "p1" })
    assertFalse("p1" in refs(d))                                 // no App, no 微信 / QQ binding left on it
    assertNull(d.identities.first { it.id == "w1" }.via)
    assertEquals(listOf("e1"), d.identities.first { it.id == "q1" }.bindIds)
    assertNull(d.identities.first { it.id == "q1" }.vias)        // vias only when there are two or more
    assertFalse(m.ids.any { it.id == "p1" })
    assertFalse(m.threads.any { it.first == "p1" })
    assertEquals(m0.apps.size, m.apps.size)                     // the Apps stay (a4 just has no thread now)
    assertFalse(m.threads.any { it.second == "a4" })
    assertNull(m.resolve(focus))                                 // focus dropped: nothing stays dimmed
    assertEquals("e1", m.resolve("e1"))
    assertNull(m.resolve(null))
  }

  @Test fun deletingTheNodeCardOfADuplicate() {
    val d = data.withoutIdentity("e1")
    val m = MapModel(d)
    assertEquals(listOf("e2"), m.members["e2"])                  // the duplicate becomes the node
    assertTrue("e2" to "a3" in m.threads)
    assertFalse(m.threads.any { it.second == "a1" && it.first == "e1" })
    assertFalse("e1" in refs(d))
    assertNull(m.resolve("e1"))
    // a focus on an identity that is now inside another node moves to that node
    val dup = MapModel(data)
    assertEquals("e1", dup.resolve("e2"))
  }

  @Test fun deletingALoginAndAnApp() {
    val d = data.withoutIdentity("w1").withoutAccount("a1")
    val m = MapModel(d)
    assertFalse(m.ids.any { it.id == "w1" })
    assertFalse(m.apps.any { it.id == "a1" })
    assertFalse(m.threads.any { it.second == "a1" || it.first == "w1" })
    assertFalse("w1" in refs(d))
    assertEquals(emptyList<String>(), d.accounts.first { it.id == "a2" }.identityIds)
    assertFalse(m.inNode(d.accounts.first { it.id == "a2" }, "w1"))   // a stale node id matches nothing
  }

  @Test fun focusingAnApp() {
    val m = MapModel(data)
    val f = MapModel.APP + "a3"
    assertEquals(f, m.resolve(f))                                // an App focus is kept while the App is there
    assertEquals("a3", m.focusedApp(f)?.id)
    assertNull(m.focusedApp("e1"))                               // an identity focus is not an App
    // the cards it is threaded to, through the duplicate e2 -> node e1
    assertEquals(listOf("e1"), m.ids.filter { m.inNode(m.focusedApp(f)!!, it.id) }.map { it.id })
    assertEquals(setOf("e1", "p1"), m.ids.filter { m.inNode(m.focusedApp(MapModel.APP + "a1")!!, it.id) }.map { it.id }.toSet())
    // deleting the focused App drops the focus: nothing stays dimmed
    val gone = MapModel(data.withoutAccount("a3"))
    assertNull(gone.resolve(f))
    assertNull(gone.focusedApp(f))
    assertNull(m.resolve(MapModel.APP + "nope"))
  }

  /** 关系图 one tap: the card's Apps move together next to it, the others keep their order around them */
  @Test fun arrangePullsLinkedAppsNextToTheCard() {
    val m = MapModel(data)
    val linked = listOf(false, true, false, false, true, false)
    // a card at the top: the linked Apps go first
    assertEquals(listOf(1, 4, 0, 2, 3, 5), m.arrange(linked, 22f + 32f, 46f, 8f))
    // a card lower down: the block sits by it (rows 2–3), never past the end
    assertEquals(listOf(0, 2, 1, 4, 3, 5), m.arrange(linked, 22f + 2 * 54f + 50f, 46f, 8f))
    assertEquals(listOf(0, 2, 3, 5, 1, 4), m.arrange(linked, 5000f, 46f, 8f))
    // nothing linked: unchanged
    assertEquals((0 until 6).toList(), m.arrange(List(6) { false }, 300f, 46f, 8f))
  }
}
