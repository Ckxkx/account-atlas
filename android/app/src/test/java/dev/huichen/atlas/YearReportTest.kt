package dev.huichen.atlas

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.ZoneId

class YearReportTest {
  private val z = ZoneId.of("Asia/Shanghai")
  private fun ms(y: Int, m: Int, d: Int, h: Int = 12, min: Int = 0) = LocalDateTime.of(y, m, d, h, min).atZone(z).toInstant().toEpochMilli().toDouble()
  private fun acc(id: String, t: Double, cat: String, vararg ids: String, demo: Boolean = false) =
    Account(id, name = "A$id", category = cat, identityIds = ids.toList(), createdAt = t, demo = if (demo) true else null)

  private val data = AtlasData(
    identities = listOf(Identity("e1", "email", "a@x.com"), Identity("p1", "phone", "13800000000"), Identity("d", "email", "demo@x.com", demo = true)),
    accounts = listOf(
      acc("1", ms(2024, 5, 1), "社交", "e1"),
      acc("2", ms(2026, 3, 14, 9), "游戏", "e1"),
      acc("3", ms(2026, 3, 14, 10), "游戏", "p1"),
      acc("4", ms(2026, 3, 15, 23, 50), "游戏", "e1"),
      acc("5", ms(2026, 3, 16, 1, 20), "社交", "e1", "p1"),
      acc("6", ms(2026, 7, 2), "购物", "p1"),
      acc("x", ms(2026, 7, 3), "游戏", "d", demo = true),
    ),
  )

  @Test fun numbers() {
    val r = YearReports.build(data, 2026, LocalDate.of(2026, 12, 17), z)
    assertEquals(5, r.added)
    assertEquals(6, r.total)
    assertEquals("1", r.firstEver?.id)
    assertEquals(LocalDate.of(2024, 5, 1).until(LocalDate.of(2026, 12, 17), java.time.temporal.ChronoUnit.DAYS), r.daysTogether)
    assertEquals("2", r.firstOfYear?.id)
    assertEquals("6", r.lastOfYear?.id)
    assertEquals(3, r.busiestMonth)
    assertEquals(LocalDate.of(2026, 3, 14), r.busiestDay?.date)
    assertEquals(2, r.busiestDay?.count)
    assertEquals(3, r.streak)
    // 01:20 is later at night than 23:50
    assertEquals("5", r.lateNight?.id)
    assertEquals(listOf("e1", "p1"), r.topIdentities.map { it.id })
    assertEquals(3, r.topIdentities[0].yearCount)
    assertEquals("游戏", r.cats.first().name)
    assertEquals("游戏宇宙", r.keyword)
    assertNull(r.heavy)
    assertEquals(2, r.identitiesUsed)
  }

  @Test fun pastYearEndsDec31AndEmptyYear() {
    val r = YearReports.build(data, 2025, LocalDate.of(2026, 1, 10), z)
    assertEquals(0, r.added)
    assertEquals("安静的一年", r.keyword)
    assertEquals(LocalDate.of(2024, 5, 1).until(LocalDate.of(2025, 12, 31), java.time.temporal.ChronoUnit.DAYS), r.daysTogether)
    assertTrue(r.topIdentities.isNotEmpty())
    assertEquals(2025, YearReports.defaultYear(LocalDate.of(2026, 1, 10)))
    assertEquals(2026, YearReports.defaultYear(LocalDate.of(2026, 12, 17)))
  }

  @Test fun customCategoryAndTie() {
    assertEquals("宠物星人", YearReports.keyword(listOf(YRCat("宠物", 3), YRCat("社交", 1)), 4).first)
    assertEquals("多面星图", YearReports.keyword(listOf(YRCat("社交", 2), YRCat("游戏", 2), YRCat("购物", 1)), 5).first)
    assertTrue(YearReports.build(AtlasData(), 2026, LocalDate.of(2026, 12, 1), z).empty)
  }
}
