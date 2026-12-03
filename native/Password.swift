import SwiftUI
import UIKit
import Security
import LocalAuthentication
import UniformTypeIdentifiers

/// 密码（仅本机）: an optional password per website / App, kept ONLY in this device's Keychain.
///
/// - Never in Account / AtlasData, so never in the data file, sync, backup export, widget, share card or logs.
///   Whether an account has one is a Keychain lookup by account id (attributes only, no secret, no prompt).
/// - kSecClassGenericPassword, service dev.huichen.atlas.pw, account = account id, not synchronizable,
///   kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly (never in iCloud Keychain, never in an iTunes / Finder or
///   iCloud backup, gone if the passcode is turned off) with SecAccessControl .userPresence: every read needs
///   Face ID / Touch ID or the device passcode. .userPresence rather than .biometryCurrentSet, so a phone without
///   Face ID, or a face that isn't recognised, still opens it with the passcode, and enrolling a new face or
///   finger doesn't silently destroy every saved password.
/// - Saving needs no authentication (the item is written, never read); reading always does.
enum PwKeychain {
  static let service = "dev.huichen.atlas.pw"

  private static func base(_ id: String) -> [String: Any] {
    [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service,
     kSecAttrAccount as String: id, kSecAttrSynchronizable as String: kCFBooleanFalse as Any]
  }

  /// is there a password for this account (no prompt: attributes only, interaction not allowed)
  static func has(_ id: String) -> Bool {
    let ctx = LAContext(); ctx.interactionNotAllowed = true
    var q = base(id)
    q[kSecReturnAttributes as String] = true
    q[kSecMatchLimit as String] = kSecMatchLimitOne
    q[kSecUseAuthenticationContext as String] = ctx
    let s = SecItemCopyMatching(q as CFDictionary, nil)
    return s == errSecSuccess || s == errSecInteractionNotAllowed
  }

  /// writes (or replaces) the password. nil = saved; otherwise what to tell the user.
  static func save(_ id: String, _ pw: String) -> String? {
    var err: Unmanaged<CFError>?
    guard let ac = SecAccessControlCreateWithFlags(nil, kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, &err) else {
      return "无法使用系统钥匙串"
    }
    SecItemDelete(base(id) as CFDictionary)
    var q = base(id)
    q[kSecAttrAccessControl as String] = ac
    q[kSecValueData as String] = Data(pw.utf8)
    switch SecItemAdd(q as CFDictionary, nil) {
    case errSecSuccess: return nil
    // WhenPasscodeSet items can't exist without a device passcode
    case errSecAuthFailed, errSecNotAvailable, errSecDecode: return "请先在系统设置中设置锁屏密码"
    default: return "保存失败"
    }
  }

  /// reads it after Face ID / Touch ID / passcode. nil when cancelled or missing.
  static func read(_ id: String, reason: String) async -> String? {
    let ctx = LAContext()
    ctx.localizedCancelTitle = "取消"
    ctx.touchIDAuthenticationAllowableReuseDuration = 0
    // through AppLock, so its own Face ID sheet doesn't count as leaving the app (no cover, no relock)
    guard await AppLock.shared.authenticate(reason, context: ctx) else { return nil }
    return await Task.detached { () -> String? in
      var q = base(id)
      q[kSecReturnData as String] = true
      q[kSecMatchLimit as String] = kSecMatchLimitOne
      q[kSecUseAuthenticationContext as String] = ctx
      var out: CFTypeRef?
      guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
      return String(data: d, encoding: .utf8)
    }.value
  }

  static func delete(_ id: String) { SecItemDelete(base(id) as CFDictionary) }

  /// 清空全部数据: every saved password
  static func deleteAll() {
    SecItemDelete([kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service] as CFDictionary)
  }

  /// local only (no Universal Clipboard), gone after 30 s, marked concealed for clipboard managers
  static func copy(_ pw: String) {
    UIPasteboard.general.setItems([[UTType.plainText.identifier: pw, "org.nspasteboard.ConcealedType": ""]],
                                  options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(30)])
  }
}

/// 密码 on the account detail: 添加密码 / •••••• with 显示, 复制, 修改, 删除.
struct PasswordSection: View {
  @Environment(Store.self) var store
  @Environment(\.scenePhase) private var phase
  let accountId: String
  @State private var has = false
  @State private var shown: String? = nil
  @State private var editing = false
  @State private var draft = ""
  @State private var askDelete = false
  @State private var copied = 0

  var body: some View {
    VStack(spacing: 0) {
      Text("密码").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 36).padding(.top, 26).padding(.bottom, 8)
      Group {
        if !has {
          Button { draft = ""; editing = true } label: {
            HStack(spacing: 10) {
              Image(systemName: "lock").font(.system(size: 16, weight: .medium))
              Text("添加密码").font(.system(size: 16, weight: .semibold))
              Spacer()
            }.foregroundStyle(Color.accentColor).padding(.horizontal, 14).padding(.vertical, 14).contentShape(Rectangle())
          }.buttonStyle(PressStyle(scale: 0.98))
        } else {
          HStack(spacing: 4) {
            Text(shown ?? "••••••••").font(shown == nil ? .system(size: 16) : .system(size: 16, design: .monospaced))
              .lineLimit(3).textSelection(.disabled).frame(maxWidth: .infinity, alignment: .leading)
            icon(shown == nil ? "eye" : "eye.slash", shown == nil ? "显示密码" : "隐藏密码") {
              if shown != nil { shown = nil } else { Task { shown = await PwKeychain.read(accountId, reason: "查看保存在本机的密码") } }
            }
            icon("doc.on.doc", "复制密码") {
              if let s = shown { copy(s) } else { Task { if let p = await PwKeychain.read(accountId, reason: "复制保存在本机的密码") { copy(p) } } }
            }
            icon("pencil", "修改密码") { shown = nil; draft = ""; editing = true }
            icon("trash", "删除密码", destructive: true) { askDelete = true }
          }.padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .liquidPanel(RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(.horizontal, 20)
      Text("只存在这台设备的钥匙串里，查看要验证\(AppLock.biometryName == "锁屏密码" ? "" : AppLock.biometryName + "或")锁屏密码；不同步、不备份、不导出。")
        .font(.system(size: 12)).foregroundStyle(.tertiary)
        .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 36).padding(.top, 6)
    }
    .onAppear {
      has = PwKeychain.has(accountId)
      // 「存密码」 right after adding this entry: open the field straight away
      if store.pwAutoEdit == accountId {
        store.pwAutoEdit = nil
        if !has { DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { draft = ""; editing = true } }
      }
    }
    // hidden as soon as the app is no longer in front (before the app-switcher snapshot) or the sheet goes
    .onChange(of: phase) { _, p in if p != .active { shown = nil } }
    .onDisappear { shown = nil }
    .sensoryFeedback(.success, trigger: copied)
    .alert(has ? "修改密码" : "添加密码", isPresented: $editing) {
      SecureField("密码", text: $draft)
      Button("保存") {
        let p = draft; draft = ""
        guard !p.isEmpty else { return }
        if let e = PwKeychain.save(accountId, p) { store.show(e) } else { store.show(has ? "已修改密码" : "已保存密码"); has = true }
      }
      Button("取消", role: .cancel) { draft = "" }
    } message: { Text("只存在这台设备的钥匙串里，不同步、不备份。") }
    .confirmationDialog("删除这个密码？", isPresented: $askDelete, titleVisibility: .visible) {
      Button("删除", role: .destructive) { PwKeychain.delete(accountId); shown = nil; has = PwKeychain.has(accountId); store.show("已删除密码") }
    } message: { Text("只删除保存在这台设备上的密码，不影响你在那个网站上的账号。") }
  }

  private func copy(_ p: String) {
    PwKeychain.copy(p); copied += 1
    store.show("已复制密码 · 30 秒后自动清除")
  }

  private func icon(_ name: String, _ label: String, destructive: Bool = false, _ fn: @escaping () -> Void) -> some View {
    Button(action: fn) {
      Image(systemName: name).font(.system(size: 17, weight: .medium))
        .foregroundStyle(destructive ? Color.red : Color.accentColor).frame(width: 38, height: 38).contentShape(Rectangle())
    }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel(label)
  }
}
