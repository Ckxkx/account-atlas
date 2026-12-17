package dev.huichen.atlas

import org.junit.Assert.*
import org.junit.Test

/** 3.0: 支付宝 login cards (provider "alipay"): phone or email, dedup key z:, masked like a phone / email, auto-bound */
class AlipayTest {
  @Test fun validation() {
    assertTrue(validLogin("alipay", "138 0000 0000"))
    assertTrue(validLogin("alipay", "me@example.com"))
    assertFalse(validLogin("alipay", "zhangsan"))
    assertFalse(validLogin("alipay", "me@x"))
    assertNull(idValueError("alipay", "+86 13800000000"))
    assertEquals("支付宝账号是手机号或邮箱", idValueError("alipay", "abc"))
  }
  @Test fun keyMaskName() {
    assertEquals("z:13800000000", idKey("login", "alipay", "+86 138 0000 0000"))
    assertEquals("z:me@x.com", idKey("login", "alipay", "Me@X.com"))
    assertEquals("••• •••• 0000", maskValue(Identity("a", "login", "138 0000 0000", provider = "alipay")))
    assertEquals("支付宝", providerName("alipay")); assertEquals("#1677ff", providerColor("alipay"))
    assertTrue(Identity("a", "login", "1", provider = "alipay").isAlipay)
    assertFalse(Identity("a", "login", "1", provider = "alipay").isWechat)
  }
  @Test fun autoBindAndGroup() {
    val d = AtlasData(identities = listOf(Identity("p", "phone", "13800000000"), Identity("e", "email", "me@x.com"),
      Identity("a", "login", "138 0000 0000", provider = "alipay")), accounts = emptyList())
    assertEquals(listOf("p"), autoBinds(d, "alipay", "+86 138 0000 0000"))
    assertEquals(listOf("e"), autoBinds(d, "alipay", "ME@x.com"))
    assertEquals("社交账号", loginGroupName(d))
  }
}
