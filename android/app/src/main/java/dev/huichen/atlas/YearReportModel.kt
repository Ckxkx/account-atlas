package dev.huichen.atlas

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

// 星图年报 (docs/year-report.md): what the year looked like in the user's own data. Pure Kotlin, no Android
// imports, so it is unit tested on the JVM (YearReportTest). Mirrors yearReport() in app.js and YearReport in
// YearReport.swift: same rules, same numbers, same 年度关键词 table.
// Sample data (demo: true) never counts. Nothing leaves the device.

data class YRIdentity(val id: String, val yearCount: Int, val total: Int)
data class YRDay(val date: LocalDate, val count: Int, val names: List<String>)
data class YRCat(val name: String, val count: Int)

data class YearReport(
  val year: Int,
  /** accounts added in [year] */
  val added: Int,
  /** every account (real data) */
  val total: Int,
  val identitiesUsed: Int,
  /** the first account ever kept in the app (any year) */
  val firstEver: Account?,
  /** days from firstEver to the report's end day (today, or Dec 31 for a past year) */
  val daysTogether: Long,
  val firstOfYear: Account?,
  val lastOfYear: Account?,
  /** identities ranked by accounts added this year, then by total; at most 5, only ones with any account */
  val topIdentities: List<YRIdentity>,
  /** 12 month counts */
  val months: List<Int>,
  val busiestMonth: Int?,          // 1..12
  val busiestDay: YRDay?,
  /** longest run of consecutive days with at least one account added */
  val streak: Int,
  /** the latest-at-night addition (22:00 – 04:59), if any */
  val lateNight: Account?,
  val cats: List<YRCat>,
  val keyword: String,
  val keywordLine: String,
  /** the identity carrying the most accounts overall, when it carries ≥ 8 (the 「别把鸡蛋放一个篮子」 page) */
  val heavy: YRIdentity?,
) {
  val empty get() = total == 0
}

object YearReports {
  /** which year to show: last year during January, else this year */
  fun defaultYear(today: LocalDate): Int = if (today.monthValue == 1) today.year - 1 else today.year

  /** Dec 1 – Jan 31: the season the one-time 「年报来了」 invitation is shown in */
  fun inSeason(today: LocalDate) = today.monthValue == 12 || today.monthValue == 1

  private val KEYWORDS = mapOf(
    "社交" to ("社交恒星" to "朋友在哪，你的账号就亮在哪"),
    "购物" to ("剁手星云" to "购物车是你的第二故乡"),
    "支付金融" to ("理财星座" to "每一笔都记得清清楚楚"),
    "开发" to ("代码行星" to "commit 之外，账号也井井有条"),
    "AI" to ("AI 探路者" to "新模型一出，你总是第一批"),
    "娱乐" to ("追剧星球" to "片单比账号还长"),
    "游戏" to ("游戏宇宙" to "每个区服都有你的名字"),
    "出行" to ("漫游彗星" to "车票机票酒店，一路都在"),
    "生活" to ("生活家" to "吃喝玩乐，一个不落"),
    "工具" to ("效率卫星" to "好用的工具，你都收着"),
    "加密" to ("链上旅人" to "钱包和交易所都有你的足迹"),
  )

  fun keyword(cats: List<YRCat>, added: Int): Pair<String, String> {
    if (added == 0) return "安静的一年" to "星图没怎么变，也是一种从容"
    val top = cats.firstOrNull() ?: return "多面星图" to "哪一类都有一点，哪一类都不偏"
    // a tie at the top with 3+ categories used: no single theme
    if (cats.size >= 3 && top.count == cats[1].count) return "多面星图" to "哪一类都有一点，哪一类都不偏"
    if (top.name == OTHER_CAT) return "多面星图" to "哪一类都有一点，哪一类都不偏"
    return KEYWORDS[top.name] ?: ("${top.name}星人" to "这一年，「${top.name}」最常出现在你的星图里")
  }

  fun build(d: AtlasData, year: Int, today: LocalDate, zone: ZoneId = ZoneId.systemDefault(), catOrder: List<String> = DEFAULT_CATS): YearReport {
    val accs = d.accounts.filter { it.demo != true }
    val ids = d.identities.filter { it.demo != true }
    fun day(a: Account): LocalDate = Instant.ofEpochMilli(a.createdAt.toLong()).atZone(zone).toLocalDate()
    fun hour(a: Account): Int = Instant.ofEpochMilli(a.createdAt.toLong()).atZone(zone).hour
    val inYear = accs.filter { day(it).year == year }.sortedBy { it.createdAt }
    val end = if (today.year > year) LocalDate.of(year, 12, 31) else today
    val firstEver = accs.minByOrNull { it.createdAt }
    val together = firstEver?.let { ChronoUnit.DAYS.between(day(it), end).coerceAtLeast(0) } ?: 0

    val known = ids.map { it.id }.toSet()
    val ranked = ids.map { i ->
      YRIdentity(i.id, inYear.count { i.id in it.identityIds }, accs.count { i.id in it.identityIds })
    }.filter { it.total > 0 }
      .sortedWith(compareByDescending<YRIdentity> { it.yearCount }.thenByDescending { it.total }.thenBy { ids.indexOfFirst { x -> x.id == it.id } })
    val used = inYear.flatMap { it.identityIds }.filter { it in known }.toSet().size

    val months = MutableList(12) { 0 }
    inYear.forEach { months[day(it).monthValue - 1]++ }
    val bm = months.indices.maxByOrNull { months[it] }?.takeIf { months[it] > 0 }?.plus(1)

    val byDay = inYear.groupBy { day(it) }
    val bd = byDay.entries.sortedWith(compareByDescending<Map.Entry<LocalDate, List<Account>>> { it.value.size }.thenBy { it.key }).firstOrNull()
      ?.let { YRDay(it.key, it.value.size, it.value.map { a -> a.name }.take(3)) }

    var best = 0; var run = 0; var prev: LocalDate? = null
    byDay.keys.sorted().forEach { k -> run = if (prev != null && prev!!.plusDays(1) == k) run + 1 else 1; best = maxOf(best, run); prev = k }

    // the latest at night: 22:00 → 04:59, ordered as minutes after 22:00
    val late = inYear.filter { hour(it) >= 22 || hour(it) < 5 }.maxByOrNull {
      val t = Instant.ofEpochMilli(it.createdAt.toLong()).atZone(zone); ((t.hour + 2) % 24) * 60 + t.minute
    }

    val cats = inYear.groupingBy { it.category }.eachCount().map { YRCat(it.key, it.value) }
      .sortedWith(compareByDescending<YRCat> { it.count }.thenBy { catOrder.indexOf(it.name).let { k -> if (k < 0) Int.MAX_VALUE else k } })
    val (kw, line) = keyword(cats, inYear.size)
    val heavy = ranked.maxByOrNull { it.total }?.takeIf { it.total >= 8 }

    return YearReport(year, inYear.size, accs.size, used, firstEver, together, inYear.firstOrNull(), inYear.lastOrNull(),
      ranked.take(5), months, bm, bd, best, late, cats, kw, line, heavy)
  }
}
