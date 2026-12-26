package dev.huichen.atlas

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class PasswordCSVTest {
  @Test fun keepassCsvKeepsQuotedAndMultilinePasswords() {
    val text = "\uFEFF\"Account\",\"Login Name\",\"Password\",\"Web Site\",\"Comments\"\r\n" +
      "\"Site, Inc.\",alice,\"  a\"\"b\r\nc  \",https://user:secret@www.example.com/path,private\r\n"
    val login = PasswordCSV.parse(text.toByteArray()).single()
    assertEquals("Site, Inc.", login.name)
    assertEquals("example.com", login.domain)
    assertEquals("alice", login.username)
    assertEquals("  a\"b\r\nc  ", login.password)
  }

  @Test fun bitwardenKeepsOnlyLoginsAndKeepsExistingAccounts() {
    val text = "type;name;login_uri;login_username;login_password\n" +
      "card;Example card;;1234;000\n" +
      "login;GitHub;https://github.com;atlas;abc\n" +
      "login;New;https://example.com;atlas;def\n" +
      "login;New;https://example.com/another;atlas;def\n"
    val logins = PasswordCSV.parse(text.toByteArray(Charsets.UTF_16))
    val existing = Account("old", "GitHub", "github.com", handle = "atlas")
    val plan = PasswordCSV.plan(logins, listOf(existing)) { "其他" }
    assertEquals(listOf("New"), plan.accounts.map { it.name })
    assertEquals("def", plan.passwords[plan.accounts.single().id])
    assertEquals(2, plan.skipped)
    assertTrue("old" !in plan.passwords)
  }

  @Test fun distinctCredentialsInOneFileAreKept() {
    val csv = "Title,Username,Password\nExample,alice,one\nExample,alice,two\n"
    val plan = PasswordCSV.plan(PasswordCSV.parse(csv.toByteArray()), emptyList()) { "其他" }
    assertEquals(setOf("one", "two"), plan.passwords.values.toSet())
    assertEquals(0, plan.skipped)
  }

  @Test(expected = PasswordCSV.Invalid::class)
  fun rejectsTruncatedQuotedRecord() {
    PasswordCSV.parse("Title,Username,Password\nSite,alice,\"unfinished".toByteArray())
  }

  @Test fun socialLoginsAreUniquePerPlatform() {
    assertNotEquals(idKey("login", "github", "atlas"), idKey("login", "instagram", "atlas"))
    assertEquals(idKey("login", "github", "atlas"), idKey("login", "github", "Atlas"))
    assertEquals(idKey("login", null, "atlas"), idKey("login", "wechat", "atlas"))
  }
}
