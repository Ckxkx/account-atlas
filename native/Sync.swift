import Foundation
import CryptoKit
import CommonCrypto
import SwiftUI
import UIKit

// Same encrypted file as the web app: PBKDF2-SHA256 (310k) -> AES-GCM, stored in a private gist (Gitee or GitHub)
// or, apps only, on a WebDAV server (坚果云 etc.) as <server>/AccountAtlas/atlas.enc.json.
// WebDAV: provider "webdav", url = server folder (ends with /), user = account, token = 应用密码; gistId stays nil.
// url / user are optional so configs saved by older builds still decode.
struct SyncConf: Codable {
  var provider: String?
  var token: String
  var salt: String
  var key: String
  var gistId: String?
  var at: Double?
  var url: String? = nil
  var user: String? = nil
}

enum SyncStorage {
  private static let legacy = "atlas.sync"
  private static let enabled = "atlas.sync.active"
  private static let service = "dev.huichen.atlas.syncactive"
  private static let account = "connection"

  static var hasConnection: Bool {
    let defaults = UserDefaults.standard
    return defaults.string(forKey: legacy) != nil || (defaults.bool(forKey: enabled) && LocalKeychain.get(service, account) != nil)
  }

  static func load() -> SyncConf? {
    let defaults = UserDefaults.standard
    if defaults.bool(forKey: enabled), let data = LocalKeychain.get(service, account), let conf = try? JSONDecoder().decode(SyncConf.self, from: data) {
      defaults.removeObject(forKey: legacy)
      return conf
    }
    guard let json = defaults.string(forKey: legacy), let conf = try? JSONDecoder().decode(SyncConf.self, from: Data(json.utf8)) else { return nil }
    _ = save(conf)
    return conf
  }

  @discardableResult static func save(_ conf: SyncConf) -> Bool {
    guard let data = try? JSONEncoder().encode(conf), LocalKeychain.put(service, account, data) else { return false }
    let defaults = UserDefaults.standard
    defaults.set(true, forKey: enabled)
    defaults.removeObject(forKey: legacy)
    return true
  }

  static func remove() -> Bool {
    guard LocalKeychain.remove(service, account) else { return false }
    let defaults = UserDefaults.standard
    defaults.removeObject(forKey: enabled)
    defaults.removeObject(forKey: legacy)
    return true
  }
}

enum SyncError: LocalizedError {
  case msg(String)
  var errorDescription: String? { if case .msg(let s) = self { return s }; return nil }
}

@MainActor
final class Sync: ObservableObject {
  static let FILE = "atlas.enc.json"
  static let DESC = "账号星图 · 加密数据（只有同步密码能解开）"
  @Published var state = "off"     // off | idle | syncing | error
  @Published var err = ""
  @Published private(set) var passwordSyncWarning = ""
  @Published var at: Double = 0
  private(set) var conf: SyncConf?
  private var key: SymmetricKey?
  private var busy = false, again = false
  private var generation: UInt64 = 0
  private var timer: DispatchWorkItem?
  private var authenticatedHTTP = SyncRedirectPolicy.session(authenticated: true)
  private var rawHTTP = SyncRedirectPolicy.session(authenticated: false)
  weak var store: Store?
  /// the app's one Sync, so a password change (PwSync) can ask for a sync
  static weak var shared: Sync?

  var on: Bool { conf != nil }
  var usesLocalHTTP: Bool { conf?.provider == "webdav" && conf?.url?.lowercased().hasPrefix("http://") == true }
  var provider: String { conf?.provider ?? "github" }
  /// where the file lives, for the status line: 「存放在 …」
  var place: String {
    switch provider {
    case "gitee": return "Gitee 私有 Gist"
    case "webdav":
      let h = Sync.davHost(conf?.url)
      return h.contains("jianguoyun") ? "坚果云 WebDAV" : "WebDAV · " + h
    default: return "GitHub 私有 Gist"
    }
  }

  /// the saved sync provider without a Sync instance (the identity form's 卡片背景 hint); nil = sync off
  static var savedProvider: String? {
    guard let c = shared?.conf ?? SyncStorage.load() else { return nil }
    return c.provider ?? "github"
  }

  init() {
    defer { Sync.shared = self }
    restoreConnection()
  }
  private func restoreConnection() {
    guard conf == nil, let c = SyncStorage.load() else { return }
    conf = c; at = c.at ?? 0; state = "idle"
    if let k = Data(base64Encoded: c.key) { key = SymmetricKey(data: k) } else { state = "error"; err = "本机的同步信息损坏，请重新开启" }
  }

  // MARK: crypto
  nonisolated static func derive(_ pass: String, salt: Data) -> SymmetricKey {
    var out = [UInt8](repeating: 0, count: 32)
    let pw = Array(pass.utf8)
    let saltBytes = [UInt8](salt)
    pw.withUnsafeBufferPointer { p in
      p.baseAddress!.withMemoryRebound(to: Int8.self, capacity: max(pw.count, 1)) { cp in
        _ = CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2), cp, pw.count, saltBytes, saltBytes.count,
                                 CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256), 310_000, &out, 32)
      }
    }
    return SymmetricKey(data: out)
  }
  private func seal(_ d: AtlasData, key k: SymmetricKey, salt: String) throws -> String {
    let plain = try JSONEncoder().encode(d)
    let box = try AES.GCM.seal(plain, using: k)
    let iv = box.nonce.withUnsafeBytes { Data($0) }
    let ct = box.ciphertext + box.tag
    let env: [String: Any] = ["v": 1, "salt": salt, "iv": iv.base64EncodedString(), "ct": ct.base64EncodedString(), "at": nowMS()]
    return String(data: try JSONSerialization.data(withJSONObject: env), encoding: .utf8) ?? ""
  }
  private static func open(_ text: String, key k: SymmetricKey) throws -> AtlasData {
    guard let o = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
          let ivs = o["iv"] as? String, let cts = o["ct"] as? String,
          let iv = Data(base64Encoded: ivs), let ct = Data(base64Encoded: cts), ct.count > 16 else { throw SyncError.msg("同步文件格式不对") }
    let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: ct.prefix(ct.count - 16), tag: ct.suffix(16))
    return try JSONDecoder().decode(AtlasData.self, from: try AES.GCM.open(box, using: k))
  }

  // MARK: api
  private func api(_ path: String, method: String = "GET", body: [String: Any]? = nil, token: String, prov: String) async throws -> Any {
    let gitee = prov == "gitee"
    var s = (gitee ? "https://gitee.com/api/v5" : "https://api.github.com") + path
    if gitee && method == "GET" { s += (s.contains("?") ? "&" : "?") + "access_token=" + (token.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? token) }
    var r = URLRequest(url: URL(string: s)!)
    r.httpMethod = method; r.cachePolicy = .reloadIgnoringLocalCacheData; r.timeoutInterval = 20
    if gitee {
      if method != "GET" {
        var b = body ?? [:]; b["access_token"] = token
        r.httpBody = try JSONSerialization.data(withJSONObject: b); r.setValue("application/json", forHTTPHeaderField: "Content-Type")
      }
    } else {
      r.setValue("Bearer " + token, forHTTPHeaderField: "Authorization")
      r.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
      if let body { r.httpBody = try JSONSerialization.data(withJSONObject: body); r.setValue("application/json", forHTTPHeaderField: "Content-Type") }
    }
    let name = gitee ? "Gitee" : "GitHub"
    let (data, resp): (Data, URLResponse)
    do { (data, resp) = try await authenticatedHTTP.data(for: r) }
    catch { throw SyncError.msg("连不上 \(name)" + (gitee ? "" : "，国内网络建议改用 Gitee")) }
    let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
    if code == 401 { throw SyncError.msg("令牌无效或已过期") }
    if code == 403 || code == 404 { throw SyncError.msg(gitee ? "令牌没有 gists 权限" : "令牌没有 gist 权限") }
    if !(200..<300).contains(code) { throw SyncError.msg("\(name) 返回 \(code)") }
    return try JSONSerialization.jsonObject(with: data)
  }
  private func readGist(_ id: String, token: String, prov: String, file: String = "atlas.enc.json") async throws -> String? {
    guard let g = try await api("/gists/" + id, token: token, prov: prov) as? [String: Any],
          let files = g["files"] as? [String: Any] else { throw SyncError.msg("无法读取 Gist 文件列表") }
    guard g["public"] as? Bool == false else { throw SyncError.msg("无法确认同步 Gist 为私密，已暂停同步") }
    guard let f = files[file] as? [String: Any] else { return nil }
    if let c = f["content"] as? String, (f["truncated"] as? Bool) != true { return c }
    guard let raw = f["raw_url"] as? String, let url = URL(string: raw), url.scheme?.lowercased() == "https",
          url.host != nil, url.user == nil, url.password == nil else { throw SyncError.msg("Gist 文件下载地址无效") }
    let (data, response) = try await rawHTTP.data(from: url)
    guard let status = (response as? HTTPURLResponse)?.statusCode, (200..<300).contains(status),
          let text = String(data: data, encoding: .utf8) else { throw SyncError.msg("无法下载 Gist 同步文件") }
    return text
  }

  // MARK: WebDAV
  // GET / PUT with HTTP Basic auth; a strong ETag goes back as If-Match so two devices can't overwrite each other.
  static let DAV_DIR = "AccountAtlas/"
  static let DAV_JIANGUOYUN = "https://dav.jianguoyun.com/dav/"
  /// 服务器地址 shortcuts on the WebDAV form, same order and wording as Sync.kt. A template's placeholder
  /// (NAS地址 / 你的域名 / 用户名 / 节点名 / 地址) is for the user to replace; 账号 and 密码 are never prefilled.
  struct DavPreset: Hashable { let id: String; let name: String; let url: String; let template: Bool; let hint: String }
  static let DAV_PRESETS: [DavPreset] = [
    DavPreset(id: "jianguoyun", name: "坚果云", url: DAV_JIANGUOYUN, template: false, hint: ""),
    DavPreset(id: "synology", name: "群晖 NAS", url: "https://NAS地址:5006/", template: true, hint: "在群晖套件中心安装 WebDAV Server 并开启 HTTPS（默认 5006 端口），账号密码用 DSM 账号；局域网也可以用 http://NAS地址:5005/。"),
    DavPreset(id: "nextcloud", name: "Nextcloud", url: "https://你的域名/remote.php/dav/files/用户名/", template: true, hint: "把「你的域名」「用户名」换成自己的；密码建议用 Nextcloud 设置 › 安全 里生成的应用密码。"),
    DavPreset(id: "alist", name: "AList", url: "http://地址:5244/dav/", template: true, hint: "在 /dav/ 后面接上 AList 里挂载的存储路径；AList 用户权限里要打开 WebDAV 读取和 WebDAV 管理。"),
    DavPreset(id: "infinicloud", name: "InfiniCLOUD", url: "https://节点名.teracloud.jp/dav/", template: true, hint: "完整地址在 InfiniCLOUD 我的页面 › 外部应用连接 里查看；账号填连接 ID，密码填应用密码。"),
    DavPreset(id: "koofr", name: "Koofr", url: "https://app.koofr.net/dav/Koofr", template: false, hint: "账号填 Koofr 登录邮箱；密码要用 Koofr 网页版 偏好设置 › 密码 里生成的应用密码。"),
    DavPreset(id: "pcloud", name: "pCloud", url: "https://webdav.pcloud.com", template: false, hint: "账号密码就是 pCloud 登录邮箱和密码；欧洲区账号把地址改成 https://ewebdav.pcloud.com；开了两步验证的话，首次连接要在邮件里确认。"),
    DavPreset(id: "custom", name: "自定义", url: "", template: false, hint: ""),
  ]
  private static let DAV_PLACEHOLDERS = ["NAS地址", "你的域名", "用户名", "节点名", "地址"]
  static func davHost(_ url: String?) -> String { URL(string: url ?? "")?.host ?? "WebDAV" }
  private struct Remote { var text: String?; var etag: String? = nil }

  /// normalizes what the user typed: adds https:// when missing, always ends with /
  static func davBase(_ raw: String) throws -> String {
    var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.isEmpty { throw SyncError.msg("请填写 WebDAV 服务器地址") }
    if !s.lowercased().hasPrefix("http://") && !s.lowercased().hasPrefix("https://") {
      guard !s.contains("://") else { throw SyncError.msg("服务器地址须使用 https:// 或局域网 http://") }
      s = "https://" + s
    }
    if !s.hasSuffix("/") { s += "/" }
    if let ph = DAV_PLACEHOLDERS.first(where: { s.contains($0) }) { throw SyncError.msg("把服务器地址里的「\(ph)」换成你自己的") }
    _ = try davURL(s)
    return s
  }
  private static func davURL(_ raw: String) throws -> URL {
    guard let url = URL(string: raw), let host = url.host, !host.isEmpty,
          let scheme = url.scheme?.lowercased(), ["http", "https"].contains(scheme),
          url.user == nil, url.password == nil, url.query == nil, url.fragment == nil else {
      throw SyncError.msg("服务器地址请填目录 URL，账号和密码请单独填写")
    }
    if scheme == "http" && !DavHostPolicy.permitsHTTP(host) { throw SyncError.msg("外网 WebDAV 必须使用 HTTPS") }
    return url
  }
  private func checkGeneration(_ expected: UInt64?) throws {
    if let expected, generation != expected { throw CancellationError() }
  }

  private func dav(_ url: String, method: String = "GET", body: Data? = nil, user: String, pass: String, ifMatch: String? = nil, creating: Bool = false, type: String = "application/json; charset=utf-8", expected: UInt64? = nil) async throws -> (Data, HTTPURLResponse) {
    try checkGeneration(expected)
    var r = URLRequest(url: try Sync.davURL(url))
    r.httpMethod = method; r.cachePolicy = .reloadIgnoringLocalCacheData; r.timeoutInterval = 20
    r.setValue("Basic " + Data((user + ":" + pass).utf8).base64EncodedString(), forHTTPHeaderField: "Authorization")
    r.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
    if let body { r.httpBody = body; r.setValue(type, forHTTPHeaderField: "Content-Type") }
    // weak ETags (W/"…") never match If-Match, so only strong ones are sent back
    if let ifMatch, !ifMatch.hasPrefix("W/") { r.setValue(ifMatch, forHTTPHeaderField: "If-Match") }
    if creating { r.setValue("*", forHTTPHeaderField: "If-None-Match") }
    do {
      let (data, resp) = try await authenticatedHTTP.data(for: r)
      guard let h = resp as? HTTPURLResponse else { throw SyncError.msg("连不上 WebDAV 服务器，检查服务器地址和网络") }
      if (300..<400).contains(h.statusCode) { throw SyncError.msg("WebDAV 请求被重定向，请填写服务器的最终地址") }
      return (data, h)
    } catch let e as SyncError { throw e }
    catch let e as URLError where e.code == .appTransportSecurityRequiresSecureConnection {
      throw SyncError.msg("外网服务器请用 https://（http 只能用于局域网地址，如 192.168.x.x 或 nas.local）")
    }
    catch { throw SyncError.msg("连不上 WebDAV 服务器，检查服务器地址和网络") }
  }
  private static func davFail(_ code: Int, _ base: String) -> SyncError {
    switch code {
    case 401:
      let h = davHost(base)
      return .msg(h.contains("jianguoyun") ? "账号或应用密码不对（坚果云要用第三方应用密码，不是登录密码）" : "账号或密码不对（\(h)；有的服务要用应用密码，不是登录密码）")
    case 403: return .msg("WebDAV 拒绝访问（没有权限，或请求太频繁，稍后再试）")
    case 404, 409: return .msg("服务器地址不对，找不到这个目录")
    case 507: return .msg("WebDAV 空间已满")
    default: return .msg("WebDAV 返回 \(code)")
    }
  }
  /// nil text = no file yet
  private func davRead(_ base: String, user: String, pass: String, file: String = "atlas.enc.json") async throws -> Remote {
    let (data, h) = try await dav(base + Sync.DAV_DIR + file, user: user, pass: pass)
    // 坚果云 answers 409 (not 404) when the AccountAtlas folder itself doesn't exist yet
    if h.statusCode == 404 || h.statusCode == 409 { return Remote(text: nil) }
    if !(200..<300).contains(h.statusCode) { throw Sync.davFail(h.statusCode, base) }
    return Remote(text: String(decoding: data, as: UTF8.self), etag: h.value(forHTTPHeaderField: "ETag"))
  }
  /// MKCOL AccountAtlas/; 405 = it already exists
  private func davMkdir(_ base: String, user: String, pass: String, expected: UInt64? = nil) async throws {
    let (_, h) = try await dav(base + Sync.DAV_DIR, method: "MKCOL", user: user, pass: pass, expected: expected)
    if !(200..<300).contains(h.statusCode) && h.statusCode != 405 { throw Sync.davFail(h.statusCode, base) }
  }
  /// false = 412, someone else wrote in between (read, merge and try again)
  private func davWrite(_ base: String, user: String, pass: String, content: String, etag: String?, creating: Bool, mkdir: Bool = true, file: String = "atlas.enc.json", expected: UInt64? = nil) async throws -> Bool {
    let (_, h) = try await dav(base + Sync.DAV_DIR + file, method: "PUT", body: Data(content.utf8), user: user, pass: pass, ifMatch: etag, creating: creating, expected: expected)
    if h.statusCode == 412 { return false }
    // folder missing (deleted on the server, or first write): create it once and retry
    if (h.statusCode == 404 || h.statusCode == 409) && mkdir {
      try await davMkdir(base, user: user, pass: pass, expected: expected)
      return try await davWrite(base, user: user, pass: pass, content: content, etag: etag, creating: creating, mkdir: false, file: file, expected: expected)
    }
    if !(200..<300).contains(h.statusCode) { throw Sync.davFail(h.statusCode, base) }
    return true
  }

  private func readRemote(_ c: SyncConf) async throws -> Remote {
    if c.provider == "webdav" { return try await davRead(c.url ?? "", user: c.user ?? "", pass: c.token) }
    return Remote(text: try await readGist(c.gistId ?? "", token: c.token, prov: c.provider ?? "github"))
  }
  private func writeRemote(_ c: SyncConf, content: String, remote: Remote, expected: UInt64) async throws -> Bool {
    try checkGeneration(expected)
    if c.provider == "webdav" { return try await davWrite(c.url ?? "", user: c.user ?? "", pass: c.token, content: content, etag: remote.etag, creating: remote.text == nil, expected: expected) }
    _ = try await api("/gists/" + (c.gistId ?? ""), method: "PATCH", body: ["description": Sync.DESC, "files": [Sync.FILE: ["content": content]]], token: c.token, prov: c.provider ?? "github")
    return true
  }

  // MARK: merge (per item, newest wins, tombstones)
  static func merge(_ a: AtlasData, _ b: AtlasData) -> AtlasData {
    var del = a.deleted
    for (id, t) in b.deleted { del[id] = max(del[id] ?? 0, t) }
    func pick<T: Identifiable>(_ xs: [T], _ ys: [T], _ up: (T) -> Double) -> [T] where T.ID == String {
      var order: [String] = [], map: [String: T] = [:]
      for x in xs + ys {
        if let c = map[x.id] { if up(x) > up(c) { map[x.id] = x } } else { map[x.id] = x; order.append(x.id) }
      }
      return order.compactMap { map[$0] }.filter { !((del[$0.id] ?? -1) >= up($0)) }
    }
    var out = AtlasData()
    out.identities = pick(a.identities, b.identities) { $0.updatedAt ?? 0 }
    out.accounts = pick(a.accounts, b.accounts) { $0.updatedAt ?? 0 }
    for id in del.keys where out.identities.contains(where: { $0.id == id }) || out.accounts.contains(where: { $0.id == id }) { del[id] = nil }
    out.identities = out.identities.enumerated().sorted { ($0.element.order ?? 1e9, Double($0.offset)) < ($1.element.order ?? 1e9, Double($1.offset)) }.map(\.element)
    let ids = Set(out.identities.map(\.id))
    for k in out.accounts.indices { out.accounts[k].identityIds = out.accounts[k].identityIds.filter { ids.contains($0) } }
    let old = nowMS() - 90 * 86_400_000
    del = del.filter { $0.value >= old }
    out.deleted = del
    // the category list is one value: the side that changed it last wins (a tie takes the larger text, so
    // both sides agree). Categories still used by an account but missing from it are shown at the end.
    let ca = a.categoriesAt ?? 0, cb = b.categoriesAt ?? 0
    let w = ca > cb ? a : cb > ca ? b : (Sync.joined(a.categories).lexicographicallyPrecedes(Sync.joined(b.categories)) ? b : a)
    out.categories = w.categories; out.categoriesAt = w.categoriesAt
    // 3.0 头像与昵称: the same rule (a side with no stamp, e.g. a file the web client rewrote, never wins over one with a stamp)
    let pa = a.profileAt ?? 0, pb = b.profileAt ?? 0
    let pw = pa > pb ? a : pb > pa ? b : (Array(Sync.profileText(a.profile).utf16).lexicographicallyPrecedes(Array(Sync.profileText(b.profile).utf16)) ? b : a)
    out.profile = pw.profile?.normalized; out.profileAt = pw.profileAt
    return out
  }
  static func profileText(_ p: MeProfile?) -> String { (p?.nameText ?? "") + "\n" + (p?.avatarID ?? "") }
  /// compared as UTF-16, the way the web and Android clients compare strings
  private static func joined(_ c: [String]?) -> [UInt16] { Array((c ?? []).joined(separator: "\n").utf16) }
  private static func sig(_ d: AtlasData) -> String {
    let e = JSONEncoder(); e.outputFormatting = .sortedKeys
    let a = (try? e.encode(d.identities)) ?? Data(), b = (try? e.encode(d.accounts)) ?? Data(), c = (try? e.encode(d.deleted)) ?? Data()
    let k = (try? e.encode(d.categories ?? [])) ?? Data()
    return String(decoding: a + b + c + k, as: UTF8.self) + "|\(d.categoriesAt ?? 0)|" + Sync.profileText(d.profile?.normalized) + "|\(d.profileAt ?? 0)"
  }

  // MARK: run
  func schedule() {
    guard conf != nil else { return }
    timer?.cancel()
    let w = DispatchWorkItem { [weak self] in Task { await self?.run() } }
    timer = w
    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2, execute: w)
  }

  func run() async {
    restoreConnection()
    guard let c = conf, let k = key, let store else { return }
    if c.provider == "webdav" { guard c.url != nil, c.user != nil else { return } } else if c.gistId == nil { return }
    if busy { again = true; return }
    let expected = generation
    busy = true; state = "syncing"
    defer {
      busy = false
      if again { again = false; schedule() }
    }
    do {
      var conflicts = 0
      while true {
        let r = try await readRemote(c)
        try checkGeneration(expected)
        let text = r.text
        let remote = try text.map { try Sync.open($0, key: k) } ?? AtlasData()
        let local = store.realData
        let merged = Sync.merge(local, remote)
        if Sync.sig(merged) != Sync.sig(local) { store.adopt(merged) }
        if text == nil || Sync.sig(merged) != Sync.sig(remote) {
          let content = try seal(merged, key: k, salt: c.salt)
          let written = try await writeRemote(c, content: content, remote: r, expected: expected)
          if !written {
            conflicts += 1
            guard conflicts < 3 else { throw SyncError.msg("云端文件正在被其他设备更新，请稍后重试") }
            continue
          }
        }
        break
      }
      try checkGeneration(expected)
      at = nowMS(); conf?.at = at
      if let conf { SyncStorage.save(conf) }
      if c.provider == "webdav" { await syncPics(c, key: k, expected: expected) }
      try checkGeneration(expected)
      await syncPw(c, key: k, expected: expected)
      try checkGeneration(expected)
      state = "idle"; err = ""
    } catch {
      guard generation == expected else { return }
      state = "error"; err = (error as? SyncError)?.errorDescription ?? (error is CryptoKitError ? "同步密码不对" : "同步失败")
    }
  }

  /// returns true when existing data was found in the cloud
  /// WebDAV: `raw` is the 应用密码, `url` / `user` the server and account
  /// `known`: salt + key of a saved connection (reconnect without the 同步密码 when it is not stored)
  func enable(token raw: String, pass: String, prov: String, url: String? = nil, user: String? = nil, known: (String, SymmetricKey)? = nil) async throws -> Bool {
    guard let store else { return false }
    let token = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    let isDav = prov == "webdav"
    let base = try isDav ? Sync.davBase(url ?? "") : ""
    let u = (user ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    if isDav && u.isEmpty { throw SyncError.msg("请填写 WebDAV 账号") }
    var gid: String? = nil
    var existing: String? = nil
    if isDav {
      existing = try await davRead(base, user: u, pass: token).text
    } else {
      let list = (try await api("/gists?per_page=100", token: token, prov: prov) as? [[String: Any]]) ?? []
      if let g = list.first(where: { (($0["files"] as? [String: Any])?[Sync.FILE]) != nil }),
         let id = (g["id"] as? String) ?? (g["id"] as? Int).map({ String($0) }) {
        gid = id
        guard let t = try await readGist(id, token: token, prov: prov) else { throw SyncError.msg("云端的同步文件损坏") }
        existing = t
      }
    }
    var salt: String, k: SymmetricKey
    var foundRemote = false
    if let text = existing {
      guard let env = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any], let s = env["salt"] as? String,
            let sd = Data(base64Encoded: s) else { throw SyncError.msg("云端的同步文件损坏") }
      salt = s
      if let known, known.0 == s { k = known.1 }
      else if pass.isEmpty { throw SyncError.msg("请输入同步密码") }
      else { k = await Task.detached { Sync.derive(pass, salt: sd) }.value }
      do { _ = try Sync.open(text, key: k) } catch { throw SyncError.msg("同步密码不对（和第一次设置的不一样）") }
      foundRemote = true
    } else if pass.isEmpty, let known {
      salt = known.0; k = known.1
    } else {
      var b = [UInt8](repeating: 0, count: 16); _ = SecRandomCopyBytes(kSecRandomDefault, 16, &b)
      salt = Data(b).base64EncodedString()
      let sd = Data(b)
      k = await Task.detached { Sync.derive(pass, salt: sd) }.value
    }
    // sample data stays on this device: only the marked items are taken out (no tombstones) before the first merge
    var real = store.realData
    let demo = Set(real.identities.filter(\.isDemo).map(\.id) + real.accounts.filter { $0.demo == true }.map(\.id))
    if !demo.isEmpty { Store.strip(&real, demo); store.adopt(real) }
    if isDav {
      // first device on this server: create AccountAtlas/ and put the file there now, so a bad address shows up here
      if existing == nil {
        try await davMkdir(base, user: u, pass: token)
        let created = try await davWrite(base, user: u, pass: token, content: try seal(store.realData, key: k, salt: salt), etag: nil, creating: true)
        guard created else { throw SyncError.msg("另一台设备已创建同步文件，请重新连接") }
      }
    } else if gid == nil {
      let content = try seal(store.realData, key: k, salt: salt)
      let made = try await api("/gists", method: "POST", body: ["description": Sync.DESC, "public": false, "files": [Sync.FILE: ["content": content]]], token: token, prov: prov) as? [String: Any]
      gid = (made?["id"] as? String) ?? (made?["id"] as? Int).map({ String($0) })
    }
    let keyData = k.withUnsafeBytes { Data($0) }
    let connection = SyncConf(provider: prov, token: token, salt: salt, key: keyData.base64EncodedString(), gistId: gid, at: 0, url: isDav ? base : nil, user: isDav ? u : nil)
    guard SyncStorage.save(connection) else { throw SyncError.msg("无法把同步凭据保存到系统钥匙串，请解锁设备后重试") }
    generation &+= 1; passwordSyncWarning = ""; pwLooked = nil; pwHinted = false
    conf = connection; key = k; state = "idle"
    UserDefaults.standard.removeObject(forKey: Sync.PICS_UP)   // a new sync config: every picture is uploaded to it again
    if let c = conf { SavedConns.remember(Sync.saved(c, pass: pass.isEmpty ? nil : pass)) }
    await run()
    return foundRemote
  }

  private static func saved(_ c: SyncConf, pass: String?) -> SavedConn {
    SavedConn(provider: c.provider ?? "github", token: c.token, pass: pass, salt: c.salt, key: c.key, url: c.url, user: c.user, gistId: c.gistId, at: Int64(nowMS()))
  }

  /// 3.0.1 查看同步密码: the 同步密码 this device keeps for the connection in use (saved with it in the Keychain when
  /// sync was turned on here); nil when it was set up before 2.9 or reconnected without it.
  func storedPass() -> String? {
    guard let c = conf else { return nil }
    let id = SavedConns.idOf(c.provider ?? "github", c.url, c.user, c.gistId, c.token)
    guard let s = SavedConns.all().first(where: { $0.id == id }), let p = s.pass, !p.isEmpty, s.salt == nil || s.salt == c.salt else { return nil }
    return p
  }

  /// 关闭同步: this device stops syncing, the connection is remembered (已保存的连接)
  func disable() {
    guard SyncStorage.remove() else { store?.show("暂时无法删除同步凭据，请解锁设备后重试"); return }
    if let c = conf { SavedConns.remember(Sync.saved(c, pass: nil)) }
    generation &+= 1; timer?.cancel(); again = false
    authenticatedHTTP.invalidateAndCancel(); rawHTTP.invalidateAndCancel()
    authenticatedHTTP = SyncRedirectPolicy.session(authenticated: true)
    rawHTTP = SyncRedirectPolicy.session(authenticated: false)
    conf = nil; key = nil; state = "off"; err = ""; passwordSyncWarning = ""
    UserDefaults.standard.removeObject(forKey: Sync.PICS_UP)
  }

  /// one tap on a saved connection: the normal enable path with the saved values
  func reconnect(_ s: SavedConn) async throws -> Bool {
    var known: (String, SymmetricKey)? = nil
    if let salt = s.salt, let kd = s.key.flatMap({ Data(base64Encoded: $0) }) { known = (salt, SymmetricKey(data: kd)) }
    return try await enable(token: s.token, pass: s.pass ?? "", prov: s.provider, url: s.url, user: s.user, known: known)
  }

  // MARK: 密码同步 (PwSync.swift): the passwords' own encrypted file, never inside atlas.enc.json
  private var pwLooked: String? = nil
  private var pwHinted = false
  private static func sealText(_ plain: Data, key k: SymmetricKey, salt: String) throws -> String {
    let box = try AES.GCM.seal(plain, using: k)
    let iv = box.nonce.withUnsafeBytes { Data($0) }
    let env: [String: Any] = ["v": 1, "salt": salt, "iv": iv.base64EncodedString(), "ct": (box.ciphertext + box.tag).base64EncodedString(), "at": nowMS()]
    return String(data: try JSONSerialization.data(withJSONObject: env), encoding: .utf8) ?? ""
  }
  private static func openText(_ text: String, key k: SymmetricKey) throws -> Data {
    guard let o = try JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any],
          let ivs = o["iv"] as? String, let cts = o["ct"] as? String,
          let iv = Data(base64Encoded: ivs), let ct = Data(base64Encoded: cts), ct.count > 16 else { throw SyncError.msg("同步文件格式不对") }
    let box = try AES.GCM.SealedBox(nonce: AES.GCM.Nonce(data: iv), ciphertext: ct.prefix(ct.count - 16), tag: ct.suffix(16))
    return try AES.GCM.open(box, using: k)
  }
  private static func passwordBook(_ text: String?, salt: String, key: SymmetricKey) throws -> [String: PwItem] {
    guard let text else { return [:] }
    guard let envelope = (try? JSONSerialization.jsonObject(with: Data(text.utf8))) as? [String: Any], envelope["v"] as? Int == 1 else {
      throw SyncError.msg("无法读取云端密码库的格式，原文件已保留")
    }
    guard envelope["salt"] as? String == salt else { throw SyncError.msg("云端密码库的加密信息与当前连接不一致，原文件已保留") }
    return try PwMerge.decode(openText(text, key: key))
  }
  /// A separate failure here does not stop the account data from syncing.
  private func syncPw(_ c: SyncConf, key k: SymmetricKey, expected: UInt64) async {
    do {
      var conflicts = 0
      while true {
        let r = try await readPw(c, expected: expected)
        try checkGeneration(expected)
        let remote = try Sync.passwordBook(r.text, salt: c.salt, key: k)
        let local = PwSync.book()
        let merged = PwMerge.merge(local, remote)
        if merged != local { PwSync.adoptMerged(merged) }
        let up = PwMerge.uploadable(merged)
        if up != PwMerge.uploadable(remote) {
          let content = try Sync.sealText(PwMerge.encode(up), key: k, salt: c.salt)
          let written = try await writePw(c, content: content, remote: r, expected: expected)
          if !written {
            conflicts += 1
            guard conflicts < 3 else { throw SyncError.msg("其他设备正在更新云端密码库，请稍后重试") }
            continue
          }
        }
        break
      }
      try checkGeneration(expected)
      passwordSyncWarning = ""
    } catch {
      guard generation == expected else { return }
      passwordSyncWarning = (error as? SyncError)?.errorDescription ?? "网站密码暂未同步，原有密码已保留"
      return
    }
    // an older build's passwords are not in the book yet: they need one Face ID to be added
    if !pwHinted, let store {
      pwHinted = true   // checked once per launch
      let n = PwSync.unsynced(Sync.vaultIds(store)).count
      if n > 0 { store.show("本机有 \(n) 个密码还没加入同步，去 我的 › 加密同步 里加入") }
    }
  }
  /// the ids that can have a password here: every account and every identity's own key
  static func vaultIds(_ store: Store) -> [String] {
    let d = store.realData
    return (d.accounts.map(\.id) + d.identities.map { PwKeychain.identityKey($0.id) }).filter { PwKeychain.has($0) }
  }
  private func readPw(_ c: SyncConf, expected: UInt64) async throws -> Remote {
    if c.provider == "webdav" { return try await davRead(c.url ?? "", user: c.user ?? "", pass: c.token, file: PwSync.FILE) }
    let prov = c.provider ?? "github"
    var id = PwSync.gist(for: c.gistId)
    if id == nil && pwLooked != c.gistId {
      // once per run of the app: is there a pw gist from another device?
      let list = (try await api("/gists?per_page=100", token: c.token, prov: prov) as? [[String: Any]]) ?? []
      try checkGeneration(expected)
      if let g = list.first(where: { (($0["files"] as? [String: Any])?[PwSync.FILE]) != nil }) {
        id = (g["id"] as? String) ?? (g["id"] as? Int).map { String($0) }
      }
      pwLooked = c.gistId
      if let id { PwSync.setGist(id, for: c.gistId) }
    }
    guard let id else { return Remote(text: nil) }
    do { return Remote(text: try await readGist(id, token: c.token, prov: prov, file: PwSync.FILE)) }
    catch {
      try checkGeneration(expected)
      PwSync.setGist(nil, for: c.gistId); pwLooked = nil; throw error
    }
  }
  private func writePw(_ c: SyncConf, content: String, remote: Remote, expected: UInt64) async throws -> Bool {
    try checkGeneration(expected)
    if c.provider == "webdav" { return try await davWrite(c.url ?? "", user: c.user ?? "", pass: c.token, content: content, etag: remote.etag, creating: remote.text == nil, file: PwSync.FILE, expected: expected) }
    let prov = c.provider ?? "github"
    if let id = PwSync.gist(for: c.gistId) {
      _ = try await api("/gists/" + id, method: "PATCH", body: ["description": PwSync.DESC, "files": [PwSync.FILE: ["content": content]]], token: c.token, prov: prov)
      return true
    }
    let made = try await api("/gists", method: "POST", body: ["description": PwSync.DESC, "public": false, "files": [PwSync.FILE: ["content": content]]], token: c.token, prov: prov) as? [String: Any]
    try checkGeneration(expected)
    if let id = (made?["id"] as? String) ?? (made?["id"] as? Int).map({ String($0) }) { PwSync.setGist(id, for: c.gistId) }
    return true
  }

  // MARK: 卡片背景 pictures (WebDAV only, docs/card-backgrounds.md)
  // <server>/AccountAtlas/pics/<id>.bin = nonce(12) || ciphertext || tag(16), AES-GCM with the data file's key.
  // Content-addressed: a picture is never overwritten, so each id is uploaded once per server (the "uploaded" set).
  static let PICS_UP = "atlas.picsUp"
  /// the uploaded set belongs to one sync config; another server, account or password starts it over
  private func picsUpKey(_ c: SyncConf) -> String { [c.url ?? "", c.user ?? "", c.salt].joined(separator: "\n") }
  private func picsUploaded(_ c: SyncConf) -> Set<String> {
    guard let o = UserDefaults.standard.dictionary(forKey: Sync.PICS_UP), o["for"] as? String == picsUpKey(c) else { return [] }
    return Set(o["ids"] as? [String] ?? [])
  }
  private func savePicsUploaded(_ ids: Set<String>, _ c: SyncConf) {
    UserDefaults.standard.set(["for": picsUpKey(c), "ids": Array(ids)] as [String: Any], forKey: Sync.PICS_UP)
  }
  private func syncPics(_ c: SyncConf, key k: SymmetricKey, expected: UInt64) async {
    guard let store else { return }
    let base = c.url ?? "", user = c.user ?? "", pass = c.token
    let dir = base + Sync.DAV_DIR + "pics/"
    let wanted = Set(store.realData.identities.compactMap(\.pic)).filter(CardPics.validID)
    var up = picsUploaded(c)
    var madeDir = false
    for id in wanted.sorted() {
      guard generation == expected else { return }
      // any failure (network, server, a bad file) skips this picture only; the next sync tries again
      do {
        if CardPics.exists(id) {
          if up.contains(id) { continue }
          let plain = try Data(contentsOf: CardPics.file(id))
          guard let body = try AES.GCM.seal(plain, using: k).combined else { continue }   // 12-byte nonce || ct || tag
          var h = try await dav(dir + id + ".bin", method: "PUT", body: body, user: user, pass: pass, type: "application/octet-stream", expected: expected).1
          if (h.statusCode == 404 || h.statusCode == 409) && !madeDir {
            madeDir = true
            _ = try? await dav(base + Sync.DAV_DIR, method: "MKCOL", user: user, pass: pass, expected: expected)
            _ = try await dav(dir, method: "MKCOL", user: user, pass: pass, expected: expected)
            h = try await dav(dir + id + ".bin", method: "PUT", body: body, user: user, pass: pass, type: "application/octet-stream", expected: expected).1
          }
          try checkGeneration(expected)
          if (200..<300).contains(h.statusCode) { up.insert(id); savePicsUploaded(up, c) }
        } else {
          let (data, h) = try await dav(dir + id + ".bin", user: user, pass: pass, expected: expected)
          try checkGeneration(expected)
          // 404 (409 on 坚果云 while pics/ doesn't exist): the other device hasn't uploaded it yet
          guard (200..<300).contains(h.statusCode), data.count > 28 else { continue }
          let plain = try AES.GCM.open(try AES.GCM.SealedBox(combined: data), using: k)
          guard UIImage(data: plain) != nil, CardPics.shared.store(plain) != nil else { continue }
          // store() bumped CardPics.rev, so every card wearing it draws it now. It came from this server: no upload.
          up.insert(CardPics.id(of: plain)); savePicsUploaded(up, c)
        }
      } catch { continue }
    }
  }
}
