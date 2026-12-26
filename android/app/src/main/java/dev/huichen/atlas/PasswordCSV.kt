package dev.huichen.atlas

import java.net.URI
import java.nio.ByteBuffer

internal class CSVLogin(val name: String, val domain: String, val username: String, val password: String)

internal object PasswordCSV {
  const val MAX_BYTES = 8 * 1024 * 1024
  private val loginTypes = setOf("login", "password", "account", "website", "登录")
  class Invalid(message: String) : IllegalArgumentException(message)

  private data class Columns(val title: Int, val url: Int, val username: Int, val password: Int, val type: Int)

  private fun columns(header: List<String>): Columns? {
    val keys = header.map { it.lowercase().filter(Char::isLetterOrDigit) }
    fun index(vararg variants: String) = keys.indexOfFirst { it in variants }
    val name = index("title", "name", "account", "entryname", "名称", "标题")
    val address = index("url", "website", "loginuri", "uri", "origin", "网址", "网站")
    val secret = index("password", "loginpassword", "pass", "密码")
    if ((name < 0 && address < 0) || secret < 0) return null
    return Columns(name, address, index("username", "loginname", "loginusername", "user", "login", "用户名", "账号"), secret, index("type", "categorytype", "itemtype", "类型"))
  }

  fun parse(bytes: ByteArray): List<CSVLogin> {
    if (bytes.size > MAX_BYTES) throw Invalid("请选择 8 MB 以内的 CSV 文件")
    val utf16 = bytes.size >= 2 && ((bytes[0] == 0xff.toByte() && bytes[1] == 0xfe.toByte()) || (bytes[0] == 0xfe.toByte() && bytes[1] == 0xff.toByte()))
    val text = runCatching { (if (utf16) Charsets.UTF_16 else Charsets.UTF_8).newDecoder().decode(ByteBuffer.wrap(bytes)).toString() }
      .getOrElse { throw Invalid("CSV 编码有误，请用 UTF-8 或 UTF-16 重新导出") }.removePrefix("\uFEFF")
    for (separator in listOf(',', ';', '\t')) {
      val c = runCatching { records(text, separator, headerOnly = true).firstOrNull()?.let(::columns) }.getOrNull() ?: continue
      val rows = records(text, separator)
      val result = rows.drop(1).mapNotNull { row ->
        fun value(index: Int) = row.getOrNull(index).orEmpty()
        val type = value(c.type).trim().lowercase()
        if (type.isNotEmpty() && type !in loginTypes) return@mapNotNull null
        val domain = host(value(c.url))
        val name = value(c.title).trim().ifEmpty { domain }
        val username = value(c.username).trim()
        val password = value(c.password)
        if (name.isEmpty() || (username.isEmpty() && password.isEmpty())) null else CSVLogin(name, domain, username, password)
      }
      if (result.isEmpty()) throw Invalid("文件里没有可导入的登录记录")
      return result
    }
    throw Invalid("找不到账号和密码列，请选择密码管理器导出的 CSV")
  }

  private fun host(value: String): String {
    val raw = value.trim()
    if (raw.isEmpty()) return ""
    val uri = runCatching { URI(if ("://" in raw) raw else "https://$raw") }.getOrNull() ?: return ""
    if (uri.scheme?.lowercase() !in listOf("http", "https")) return ""
    return cleanDomain(uri.host.orEmpty())
  }

  private fun records(text: String, separator: Char, headerOnly: Boolean = false): List<List<String>> {
    val result = mutableListOf<List<String>>()
    var row = mutableListOf<String>()
    val field = StringBuilder()
    var quoted = false
    var closedQuote = false
    var i = 0
    fun finishField() {
      if (row.size >= 512) throw Invalid("CSV 列数过多，请重新导出")
      row.add(field.toString()); field.clear(); closedQuote = false
    }
    while (i < text.length) {
      val c = text[i]
      when {
        quoted -> if (c == '"') {
          if (text.getOrNull(i + 1) == '"') { field.append(c); i++ }
          else { quoted = false; closedQuote = true }
        } else { field.append(c) }
        c == separator -> finishField()
        c == '\r' || c == '\n' -> {
          finishField()
          if (row.any { it.isNotEmpty() }) { result.add(row); if (headerOnly) return result }
          row = mutableListOf()
          if (c == '\r' && text.getOrNull(i + 1) == '\n') i++
        }
        c == '"' && field.isEmpty() && !closedQuote -> quoted = true
        closedQuote || c == '"' -> throw Invalid("CSV 格式有误，请重新导出后再试")
        else -> field.append(c)
      }
      i++
    }
    if (quoted) throw Invalid("CSV 格式有误，请重新导出后再试")
    finishField()
    if (row.any { it.isNotEmpty() }) result.add(row)
    return result
  }

  class Plan(val accounts: List<Account>, val passwords: Map<String, String>, val skipped: Int)
  private data class AccountKey(val name: String, val domain: String, val username: String)
  fun plan(rows: List<CSVLogin>, existing: List<Account>, category: (CSVLogin) -> String): Plan {
    fun key(name: String, domain: String, username: String) = AccountKey(name.trim().lowercase(), cleanDomain(domain), username.trim())
    val known = existing.mapTo(hashSetOf()) { key(it.name, it.domain, it.handle.orEmpty()) }
    val seen = mutableMapOf<AccountKey, MutableSet<String>>()
    val accounts = mutableListOf<Account>()
    val passwords = mutableMapOf<String, String>()
    var skipped = 0
    for (row in rows) {
      val identity = key(row.name, row.domain, row.username)
      if (identity in known || !seen.getOrPut(identity) { mutableSetOf() }.add(row.password)) { skipped++; continue }
      val account = Account(newID(), row.name, row.domain, category(row), handle = row.username.ifEmpty { null })
      accounts.add(account)
      if (row.password.isNotEmpty()) passwords[account.id] = row.password
    }
    return Plan(accounts, passwords, skipped)
  }
}
