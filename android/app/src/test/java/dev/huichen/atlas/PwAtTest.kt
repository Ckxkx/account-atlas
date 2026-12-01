package dev.huichen.atlas

import kotlinx.serialization.json.JsonPrimitive
import kotlinx.serialization.json.jsonArray
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 密码存在哪 (pwAt / pwAtName) and keys from newer clients on accounts: same JSON as app.js / Model.swift. */
class PwAtTest {
  private fun acc(json: String) = decodeAtlas("""{"identities":[],"accounts":[$json]}""").accounts.single()
  private fun out(a: Account) = JSON.parseToJsonElement(encodeAtlas(AtlasData(accounts = listOf(a)))).jsonObject["accounts"]!!.jsonArray[0].jsonObject

  @Test fun roundTripsPwAt() {
    val a = acc("""{"id":"a1","name":"GitHub","domain":"github.com","category":"开发","identityIds":[],"notes":"","createdAt":1,"pwAt":"bitwarden"}""")
    assertEquals("bitwarden", a.pwAt)
    assertNull(a.pwAtName)
    assertEquals("Bitwarden", pwAtLabel(a))
    val o = out(a)
    assertEquals("bitwarden", o["pwAt"]!!.jsonPrimitive.content)
    assertFalse("pwAtName only when set", o.containsKey("pwAtName"))
  }

  @Test fun customNameRoundTrips() {
    val a = acc("""{"id":"a2","name":"X","createdAt":1,"pwAt":"other","pwAtName":"Enpass"}""")
    assertEquals("Enpass", pwAtLabel(a))
    val o = out(a)
    assertEquals("other", o["pwAt"]!!.jsonPrimitive.content)
    assertEquals("Enpass", o["pwAtName"]!!.jsonPrimitive.content)
    assertEquals("其他", pwAtLabel(a.copy(pwAtName = null)))
  }

  @Test fun unsetWritesNoKeys() {
    val o = out(Account("a3", "X", createdAt = 1.0))
    assertFalse(o.containsKey("pwAt")); assertFalse(o.containsKey("pwAtName")); assertFalse(o.containsKey("extra"))
    assertNull(pwAtLabel(acc("""{"id":"a3","name":"X","createdAt":1,"pwAt":"","pwAtName":""}""")))
    val blank = acc("""{"id":"a3","name":"X","createdAt":1,"pwAt":" ","pwAtName":"Y"}""")
    assertNull(blank.pwAt); assertNull(blank.pwAtName)
  }

  @Test fun unknownManagerIdShowsItsName() {
    assertEquals("Proton Pass", pwAtLabel(acc("""{"id":"a4","name":"X","createdAt":1,"pwAt":"proton","pwAtName":"Proton Pass"}""")))
    assertEquals("proton", pwAtLabel(acc("""{"id":"a4","name":"X","createdAt":1,"pwAt":"proton"}""")))
  }

  @Test fun unknownKeysArePreserved() {
    val a = acc("""{"id":"a5","name":"X","createdAt":1,"futureFlag":true,"futureObj":{"k":[1,"二"]},"pwAt":"1password"}""")
    assertEquals(setOf("futureFlag", "futureObj"), a.extra.keys)
    // edited here (like AccountForm does with copy), the newer client's keys still go back out
    val o = out(a.copy(name = "Y", pwAt = "keepass", updatedAt = 5.0))
    assertEquals(JsonPrimitive(true), o["futureFlag"])
    assertEquals("""{"k":[1,"二"]}""", o["futureObj"].toString())
    assertEquals("keepass", o["pwAt"]!!.jsonPrimitive.content)
    assertEquals("Y", o["name"]!!.jsonPrimitive.content)
    // and survive a full round trip, the backup export and a sync merge
    val d = decodeAtlas(encodeAtlas(AtlasData(accounts = listOf(a))))
    assertEquals(a, d.accounts.single())
    val m = Merge.merge(AtlasData(accounts = listOf(a.copy(updatedAt = 1.0))), AtlasData(accounts = listOf(a.copy(updatedAt = 2.0, pwAt = "google"))), now = 10.0)
    assertEquals("google", m.accounts.single().pwAt)
    assertEquals(a.extra, m.accounts.single().extra)
  }

  @Test fun knownKeysNeverLandInExtra() {
    val a = acc("""{"id":"a6","name":"X","domain":"x.com","category":"工具","identityIds":["i"],"notes":"n","handle":"h","createdAt":1,"updatedAt":2,"demo":true,"pwAt":"apple"}""")
    assertTrue(a.extra.isEmpty())
  }

  @Test fun presetIdsAreStable() {
    // the ids are shared with Model.swift (PwManagers): changing one would orphan saved data
    assertEquals(listOf("apple", "google", "bitwarden", "1password", "keepass", "browser"), PW_MANAGERS.map { it.id })
    assertEquals("other", PW_OTHER)
  }
}
