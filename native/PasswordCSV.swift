import Foundation

struct CSVLogin: Sendable {
  let name: String
  let domain: String
  let username: String
  let password: String
}

enum PasswordCSV {
  static let maxBytes = 8 * 1024 * 1024
  private static let loginTypes: Set<String> = ["login", "password", "account", "website", "登录"]
  enum Failure: LocalizedError {
    case tooLarge, unsupported, malformed, empty
    var errorDescription: String? {
      switch self {
      case .tooLarge: return "请选择 8 MB 以内的 CSV 文件"
      case .unsupported: return "找不到账号和密码列，请选择密码管理器导出的 CSV"
      case .malformed: return "CSV 格式有误，请重新导出后再试"
      case .empty: return "文件里没有可导入的登录记录"
      }
    }
  }

  private struct Columns {
    let title: Int?, url: Int?, username: Int?, password: Int, type: Int?
    init?(_ header: [String]) {
      let keys = header.map { $0.lowercased().filter { $0.isLetter || $0.isNumber } }
      func index(_ variants: Set<String>) -> Int? { keys.firstIndex { variants.contains($0) } }
      let name = index(["title", "name", "account", "entryname", "名称", "标题"])
      let address = index(["url", "website", "loginuri", "uri", "origin", "网址", "网站"])
      guard name != nil || address != nil, let secret = index(["password", "loginpassword", "pass", "密码"]) else { return nil }
      title = name; url = address; password = secret
      username = index(["username", "loginname", "loginusername", "user", "login", "用户名", "账号"])
      type = index(["type", "categorytype", "itemtype", "类型"])
    }
  }

  static func parse(_ data: Data) throws -> [CSVLogin] {
    guard data.count <= maxBytes else { throw Failure.tooLarge }
    let utf16 = data.starts(with: [0xff, 0xfe]) || data.starts(with: [0xfe, 0xff])
    guard let decoded = String(data: data, encoding: utf16 ? .utf16 : .utf8) else { throw Failure.malformed }
    let text = decoded.hasPrefix("\u{feff}") ? String(decoded.dropFirst()) : decoded
    let bytes = Array(text.utf8)
    let separators: [UInt8] = [0x2c, 0x3b, 0x09]
    for separator in separators {
      guard let header = try? records(bytes, separator, headerOnly: true).first, let columns = Columns(header) else { continue }
      let rows = try records(bytes, separator)
      let result = rows.dropFirst().compactMap { row -> CSVLogin? in
        func value(_ index: Int?) -> String {
          guard let index, row.indices.contains(index) else { return "" }
          return row[index]
        }
        let type = value(columns.type).trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard type.isEmpty || loginTypes.contains(type) else { return nil }
        let domain = host(value(columns.url))
        let title = value(columns.title).trimmingCharacters(in: .whitespacesAndNewlines)
        let name = title.isEmpty ? domain : title
        let username = value(columns.username).trimmingCharacters(in: .whitespacesAndNewlines)
        let password = value(columns.password)
        guard !name.isEmpty, !username.isEmpty || !password.isEmpty else { return nil }
        return CSVLogin(name: name, domain: domain, username: username, password: password)
      }
      guard !result.isEmpty else { throw Failure.empty }
      return result
    }
    throw Failure.unsupported
  }

  private static func host(_ value: String) -> String {
    let raw = value.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !raw.isEmpty else { return "" }
    let url = URLComponents(string: raw.contains("://") ? raw : "https://" + raw)
    guard let url, ["http", "https"].contains(url.scheme?.lowercased() ?? ""), let host = url.host else { return "" }
    return cleanDomain(host)
  }

  private static func records(_ bytes: [UInt8], _ separator: UInt8, headerOnly: Bool = false) throws -> [[String]] {
    var result: [[String]] = [], row: [String] = [], field: [UInt8] = []
    var quoted = false, closedQuote = false, i = 0
    func finishField() throws {
      guard row.count < 512 else { throw Failure.malformed }
      row.append(String(decoding: field, as: UTF8.self))
      field.removeAll(keepingCapacity: true)
      closedQuote = false
    }
    while i < bytes.count {
      let c = bytes[i]
      if quoted {
        if c == 0x22 {
          if i + 1 < bytes.count && bytes[i + 1] == 0x22 { field.append(c); i += 1 }
          else { quoted = false; closedQuote = true }
        } else { field.append(c) }
      } else if c == separator {
        try finishField()
      } else if c == 0x0a || c == 0x0d {
        try finishField()
        if row.contains(where: { !$0.isEmpty }) { result.append(row); if headerOnly { return result } }
        row = []
        if c == 0x0d && i + 1 < bytes.count && bytes[i + 1] == 0x0a { i += 1 }
      } else if c == 0x22 && field.isEmpty && !closedQuote {
        quoted = true
      } else {
        guard !closedQuote, c != 0x22 else { throw Failure.malformed }
        field.append(c)
      }
      i += 1
    }
    guard !quoted else { throw Failure.malformed }
    try finishField()
    if row.contains(where: { !$0.isEmpty }) { result.append(row) }
    return result
  }

  struct Plan {
    var accounts: [Account] = []
    var passwords: [String: String] = [:]
    var skipped = 0
  }
  private struct AccountKey: Hashable {
    let name: String, domain: String, username: String
    init(_ name: String, _ domain: String, _ username: String) {
      self.name = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
      self.domain = cleanDomain(domain)
      self.username = username.trimmingCharacters(in: .whitespacesAndNewlines)
    }
  }
  static func plan(_ rows: [CSVLogin], existing: [Account], category: (CSVLogin) -> String) -> Plan {
    let known = Set(existing.map { AccountKey($0.name, $0.domain, $0.handle ?? "") })
    var seen: [AccountKey: Set<String>] = [:]
    var plan = Plan()
    for row in rows {
      let key = AccountKey(row.name, row.domain, row.username)
      guard !known.contains(key), seen[key, default: []].insert(row.password).inserted else { plan.skipped += 1; continue }
      let account = Account(name: row.name, domain: row.domain, category: category(row), identityIds: [], handle: row.username.isEmpty ? nil : row.username)
      plan.accounts.append(account)
      if !row.password.isEmpty { plan.passwords[account.id] = row.password }
    }
    return plan
  }
}
