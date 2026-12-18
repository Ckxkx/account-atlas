package dev.huichen.atlas

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/** 3.0 头像与昵称 sync: "profile": {"name", "avatar"} + "profileAt", last writer wins, omitted when empty. */
class ProfileSyncTest {
  @Test fun encodesOnlyWhenThereIsSomething() {
    val empty = encodeAtlas(AtlasData())
    assertFalse(empty.contains("\"profile\""))
    assertFalse(empty.contains("profileAt"))
    val d = AtlasData(profile = MeProfile("小陈", "e:1f98a"), profileAt = 1700000000000.0)
    val text = encodeAtlas(d)
    assertTrue(text.contains("\"profile\":{\"name\":\"小陈\",\"avatar\":\"e:1f98a\"}"))
    assertTrue(text.contains("\"profileAt\":1700000000000"))
    val back = decodeAtlas(text)
    assertEquals("小陈", back.profile?.nameText)
    assertEquals("e:1f98a", back.profile?.avatarId)
    assertEquals(1700000000000.0, back.profileAt)
  }

  @Test fun nameOnlyOmitsAvatar() {
    val text = encodeAtlas(AtlasData(profile = MeProfile("阿chen", null), profileAt = 5.0))
    assertTrue(text.contains("\"profile\":{\"name\":\"阿chen\"}"))
  }

  @Test fun decodeNormalizes() {
    // a photo is never synced; blanks are dropped; an old file without the keys reads as no profile
    val d = decodeAtlas("""{"identities":[],"accounts":[],"profile":{"name":"  ","avatar":"photo"},"profileAt":9}""")
    assertNull(d.profile)
    assertEquals(9.0, d.profileAt)
    val e = decodeAtlas("""{"identities":[],"accounts":[],"profile":{"name":" 小陈 ","avatar":"e:1f60a","future":1}}""")
    assertEquals("小陈", e.profile?.name)
    assertEquals("e:1f60a", e.profile?.avatar)
    assertNull(decodeAtlas("""{"identities":[],"accounts":[]}""").profile)
    // a malformed profile doesn't lose the rest of the file
    val f = decodeAtlas("""{"identities":[{"id":"i1","type":"email","value":"a@b.c"}],"accounts":[],"profile":"oops","profileAt":"x"}""")
    assertNull(f.profile)
    assertEquals(1, f.identities.size)
  }

  @Test fun mergeTakesTheNewestAndIsSymmetric() {
    val a = AtlasData(profile = MeProfile("旧名字", "e:1f60a"), profileAt = 100.0)
    val b = AtlasData(profile = MeProfile("新名字", "e:1f680"), profileAt = 200.0)
    assertEquals("新名字", Merge.merge(a, b).profile?.name)
    assertEquals("新名字", Merge.merge(b, a).profile?.name)
    assertEquals(200.0, Merge.merge(a, b).profileAt)
    // a tie gives the same answer on both sides
    val x = AtlasData(profile = MeProfile("甲"), profileAt = 5.0)
    val y = AtlasData(profile = MeProfile("乙"), profileAt = 5.0)
    assertEquals(Merge.merge(x, y).profile, Merge.merge(y, x).profile)
  }

  @Test fun clearedProfileWinsWhenNewer() {
    val had = AtlasData(profile = MeProfile("小陈", "e:1f60a"), profileAt = 100.0)
    val cleared = AtlasData(profile = null, profileAt = 300.0)
    val m = Merge.merge(had, cleared)
    assertNull(m.profile)
    assertEquals(300.0, m.profileAt)
  }

  @Test fun aFileWithoutTheKeysNeverWins() {
    // the web client (which doesn't know the keys) may write the file without them: the stamped side stays
    val mine = AtlasData(profile = MeProfile("小陈", "e:1f60a"), profileAt = 100.0)
    val web = AtlasData()
    assertEquals("小陈", Merge.merge(web, mine).profile?.name)
    assertEquals("小陈", Merge.merge(mine, web).profile?.name)
    // and the signature differs, so the device writes it back to the remote
    assertNotEquals(Merge.sig(Merge.merge(mine, web)), Merge.sig(web))
    assertEquals(Merge.sig(Merge.merge(mine, web)), Merge.sig(mine))
  }

  @Test fun normalizedDropsPhotoAndTrims() {
    assertNull(MeProfile("", "photo").normalized())
    assertEquals(MeProfile("名", null), MeProfile(" 名 ", "photo").normalized())
    assertEquals(PROFILE_NAME_MAX, MeProfile("一二三四五六七八九十一二三四五六七八").normalized()!!.name!!.length)
  }
}
