import Foundation
import Security
import CryptoKit

// 密码同步 (2.9): the per-site / App passwords (PwKeychain) ride along with 加密同步 in their OWN encrypted file,
// never inside atlas.enc.json: the web app rebuilds the data file from known fields only and would drop them.
//   Gist providers: a second private gist holding atlas.pw.enc.json (the web app looks only for atlas.enc.json, so it
//   never finds, rewrites or deletes it). WebDAV: <server>/AccountAtlas/atlas.pw.enc.json.
// Same envelope as the data file ({"v":1,"salt","iv","ct","at"}, AES-GCM with the sync key): opens only with the
// 同步密码. Plaintext, identical on Android (PwSync.kt):
//   {"v":1,"pw":{"<account id or identity.<id>>":{"p":"secret","u":<ms>} | {"d":true,"u":<ms>}}}
// Per id the newer u wins (tie: deleted, then the larger text), so a change or a delete on any device spreads.
// On this device the merged book is one Keychain item (service dev.huichen.atlas.pwsync, AfterFirstUnlockThisDeviceOnly,
// no Face ID: sync runs unattended; never in iCloud Keychain or a backup). A password saved while sync is off is only
// marked as changed ({"u"} without "p": "held"); held entries are never uploaded and are added once sync is on.

struct PwItem: Codable, Equatable {
  var p: String? = nil
  var u: Int64 = 0
  var d: Bool? = nil
  var dead: Bool { d == true }
  var held: Bool { !dead && p == nil }
}

struct PwBook: Codable { var v: Int; var pw: [String: PwItem] }

enum PwMerge {
  private static func rank(_ x: PwItem) -> Int { x.dead ? 2 : x.p != nil ? 1 : 0 }
  /// compared as UTF-16 like Kotlin's String.compareTo, so both apps pick the same side of a tie
  private static func ge(_ a: String, _ b: String) -> Bool { !Array(a.utf16).lexicographicallyPrecedes(Array(b.utf16)) }
  static func pick(_ a: PwItem, _ b: PwItem) -> PwItem {
    if a.u != b.u { return a.u > b.u ? a : b }
    if rank(a) != rank(b) { return rank(a) > rank(b) ? a : b }
    return ge(a.p ?? "", b.p ?? "") ? a : b
  }
  static func merge(_ a: [String: PwItem], _ b: [String: PwItem]) -> [String: PwItem] {
    var out = a
    for (k, y) in b { out[k] = out[k].map { pick($0, y) } ?? y }
    return out
  }
  static func uploadable(_ m: [String: PwItem]) -> [String: PwItem] { m.filter { !$0.value.held } }
  static func changes(_ before: [String: PwItem], _ after: [String: PwItem]) -> [String: PwItem] {
    after.filter { !$0.value.held && before[$0.key] != $0.value }
  }
  static func encode(_ m: [String: PwItem]) -> Data {
    let e = JSONEncoder(); e.outputFormatting = .sortedKeys
    return (try? e.encode(PwBook(v: 1, pw: m))) ?? Data()
  }
  static func decode(_ d: Data) throws -> [String: PwItem] {
    let book = try JSONDecoder().decode(PwBook.self, from: d)
    guard book.v == 1 else { throw SyncError.msg("当前版本无法读取云端密码库，原文件已保留") }
    return book.pw
  }
  static func unsynced(_ vaultIds: [String], _ m: [String: PwItem]) -> [String] {
    vaultIds.filter { m[$0] == nil || m[$0]!.held }.sorted()
  }
}

/// device-only Keychain items without Face ID (the sync book, saved connections)
enum LocalKeychain {
  static func base(_ service: String, _ account: String? = nil) -> [String: Any] {
    var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
                            kSecAttrSynchronizable as String: kCFBooleanFalse as Any]
    if let account { q[kSecAttrAccount as String] = account }
    return q
  }
  static func get(_ service: String, _ account: String) -> Data? {
    var q = base(service, account)
    q[kSecReturnData as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: CFTypeRef?
    return SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess ? out as? Data : nil
  }
  @discardableResult static func put(_ service: String, _ account: String, _ data: Data) -> Bool {
    var q = base(service, account)
    let values = [kSecValueData as String: data] as CFDictionary
    let status = SecItemUpdate(q as CFDictionary, values)
    if status == errSecSuccess { return true }
    guard status == errSecItemNotFound else { return false }
    q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
    q[kSecValueData as String] = data
    let added = SecItemAdd(q as CFDictionary, nil)
    return added == errSecSuccess || (added == errSecDuplicateItem && SecItemUpdate(base(service, account) as CFDictionary, values) == errSecSuccess)
  }
  @discardableResult static func remove(_ service: String, _ account: String) -> Bool {
    let status = SecItemDelete(base(service, account) as CFDictionary)
    return status == errSecSuccess || status == errSecItemNotFound
  }
  static func all(_ service: String) -> [(String, Data)] {
    var q = base(service)
    q[kSecReturnData as String] = true; q[kSecReturnAttributes as String] = true; q[kSecMatchLimit as String] = kSecMatchLimitAll
    var out: CFTypeRef?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let rows = out as? [[String: Any]] else { return [] }
    return rows.compactMap { r in
      guard let a = r[kSecAttrAccount as String] as? String, let d = r[kSecValueData as String] as? Data else { return nil }
      return (a, d)
    }
  }
}

enum PwSync {
  static let FILE = "atlas.pw.enc.json"
  static let DESC = "账号星图 · 加密密码（只有同步密码能解开）"
  private static let service = "dev.huichen.atlas.pwsync"
  private static var cache: [String: PwItem]? = nil
  /// bumped on every change, so 「加入同步」 counts redraw
  static var version = 0

  static var syncOn: Bool { SyncStorage.hasConnection }
  private static func now() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
  private static func schedule() { Task { @MainActor in Sync.shared?.schedule() } }

  static func book() -> [String: PwItem] {
    if let c = cache { return c }
    let m = LocalKeychain.get(service, "ledger").flatMap { try? PwMerge.decode($0) } ?? [:]
    cache = m; return m
  }
  private static func put(_ m: [String: PwItem]) {
    cache = m
    LocalKeychain.put(service, "ledger", PwMerge.encode(m))
    version += 1
  }
  private static func set(_ id: String, _ x: PwItem) { var m = book(); m[id] = x; put(m) }

  /// a password was saved here: its value when sync is on, otherwise only the fact that it changed (held)
  static func noteSaved(_ id: String, _ pw: String) { noteSaved([id: pw]) }
  static func noteSaved(_ passwords: [String: String]) {
    guard !passwords.isEmpty else { return }
    let enabled = syncOn, time = now()
    var merged = book()
    for (id, password) in passwords { merged[id] = PwItem(p: enabled ? password : nil, u: time) }
    put(merged); schedule()
  }
  static func noteDeleted(_ id: String) { noteDeleted([id]) }
  static func noteDeleted(_ ids: [String]) {
    guard !ids.isEmpty else { return }
    var merged = book()
    let time = now()
    for id in ids { merged[id] = PwItem(p: nil, u: time, d: true) }
    put(merged); schedule()
  }
  /// 加入同步: an older password read after Face ID. Keeps its time when it was held.
  static func adopt(_ id: String, _ pw: String) {
    let old = book()[id]
    if let old, !old.held { return }
    set(id, PwItem(p: pw, u: old?.u ?? 1))
  }
  /// 清空全部数据: with sync on every saved password is deleted on the other devices too
  static func wipe(_ ids: [String], propagate: Bool) {
    guard propagate else { put([:]); return }
    let t = now()
    var m: [String: PwItem] = [:]
    for id in Set(Array(book().keys) + ids) { m[id] = PwItem(p: nil, u: t, d: true) }
    put(m); schedule()
  }
  /// the merged book from the cloud: stored, and every changed password written to / removed from the Keychain
  static func adoptMerged(_ m: [String: PwItem]) {
    let ch = PwMerge.changes(book(), m)
    put(m)
    for (id, x) in ch {
      if let p = x.p, !x.dead { _ = PwKeychain.store(id, p) } else { PwKeychain.remove(id) }
    }
  }
  static func unsynced(_ vaultIds: [String]) -> [String] { PwMerge.unsynced(vaultIds, book()) }

  /// where the pw gist is, per data gist
  static func gist(for dataGist: String?) -> String? { UserDefaults.standard.string(forKey: "atlas.pwGist." + (dataGist ?? "")) }
  static func setGist(_ id: String?, for dataGist: String?) {
    let k = "atlas.pwGist." + (dataGist ?? "")
    if let id { UserDefaults.standard.set(id, forKey: k) } else { UserDefaults.standard.removeObject(forKey: k) }
  }
}

// 已保存的连接 (2.9): turning sync off (or on) remembers the connection on this device, token / 应用密码 and 同步密码
// included, so the sync page offers 「GitHub · 已保存」 / 「坚果云 · user@x」 and one tap reconnects. One Keychain item
// per connection (service dev.huichen.atlas.syncsaved, AfterFirstUnlockThisDeviceOnly). Same rules as SavedSync.kt.
struct SavedConn: Codable, Equatable, Identifiable {
  var provider: String
  var token: String
  var pass: String? = nil
  var salt: String? = nil
  var key: String? = nil
  var url: String? = nil
  var user: String? = nil
  var gistId: String? = nil
  var at: Int64 = 0
  var id: String { SavedConns.idOf(provider, url, user, gistId, token) }
}

enum SavedConns {
  private static let service = "dev.huichen.atlas.syncsaved"
  static func idOf(_ provider: String, _ url: String?, _ user: String?, _ gistId: String?, _ token: String) -> String {
    if provider == "webdav" { return "webdav|\(url ?? "")|\(user ?? "")" }
    if let g = gistId { return provider + "|" + g }
    let h = SHA256.hash(data: Data(token.trimmingCharacters(in: .whitespacesAndNewlines).utf8)).map { String(format: "%02x", $0) }.joined()
    return provider + "|t" + String(h.prefix(16))
  }
  static func title(_ c: SavedConn) -> String {
    switch c.provider {
    case "gitee": return "Gitee"
    case "webdav": let h = URL(string: c.url ?? "")?.host ?? "WebDAV"; return h.contains("jianguoyun") ? "坚果云" : "WebDAV · " + h
    default: return "GitHub"
    }
  }
  static func label(_ c: SavedConn) -> String {
    title(c) + " · " + (c.provider == "webdav" && !(c.user ?? "").isEmpty ? c.user! : "已保存")
  }
  static func upsert(_ list: [SavedConn], _ c: SavedConn) -> [SavedConn] {
    var keep = c
    if let old = list.first(where: { $0.id == c.id }), c.pass == nil, old.pass != nil, c.salt == nil || old.salt == c.salt { keep.pass = old.pass }
    return (list.filter { $0.id != c.id } + [keep]).sorted { $0.at > $1.at }
  }
  static func all() -> [SavedConn] {
    LocalKeychain.all(service).compactMap { try? JSONDecoder().decode(SavedConn.self, from: $0.1) }.sorted { $0.at > $1.at }
  }
  static func remember(_ c: SavedConn) {
    guard let e = upsert(all(), c).first(where: { $0.id == c.id }), let d = try? JSONEncoder().encode(e) else { return }
    LocalKeychain.put(service, e.id, d)
  }
  static func forget(_ id: String) { LocalKeychain.remove(service, id) }
}
