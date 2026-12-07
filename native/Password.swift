import SwiftUI
import UIKit
import Security
import LocalAuthentication
import UniformTypeIdentifiers

/// 密码: an optional password per website / App, kept in this device's Keychain.
///
/// - Never in Account / AtlasData, so never in the data file, backup export, widget, share card or logs.
/// - 2.9: with 加密同步 on they also sync, end-to-end encrypted with the sync key in their own file (PwSync.swift);
///   one pulled from another device is written into this Keychain with the same protection.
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
  /// 2.8: an email (or 微信 / QQ / Facebook) card's own password sits under "identity.<identity id>", so it can never
  /// share a Keychain item with an account id. Same rules: this device only, never in the data / sync / backup.
  static func identityKey(_ id: String) -> String { "identity." + id }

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

  /// writes (or replaces) the password. nil = saved; otherwise what to tell the user. The change syncs.
  static func save(_ id: String, _ pw: String) -> String? {
    let e = store(id, pw)
    if e == nil { PwSync.noteSaved(id, pw) }
    return e
  }
  /// writes it without telling sync (a password that came from sync)
  static func store(_ id: String, _ pw: String) -> String? {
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

  /// deleted by the user (or its entry is gone): the delete syncs to the other devices
  static func delete(_ id: String) { remove(id); PwSync.noteDeleted(id) }
  /// removes it without telling sync (a delete that came from sync)
  static func remove(_ id: String) { SecItemDelete(base(id) as CFDictionary) }

  /// 加入同步: one Face ID / passcode check, then every listed password is read with that same context
  static func readMany(_ ids: [String], reason: String) async -> [String: String] {
    let ctx = LAContext()
    ctx.localizedCancelTitle = "取消"
    guard await AppLock.shared.authenticate(reason, context: ctx) else { return [:] }
    return await Task.detached { () -> [String: String] in
      var out: [String: String] = [:]
      for id in ids {
        var q = base(id)
        q[kSecReturnData as String] = true
        q[kSecMatchLimit as String] = kSecMatchLimitOne
        q[kSecUseAuthenticationContext as String] = ctx
        var r: CFTypeRef?
        if SecItemCopyMatching(q as CFDictionary, &r) == errSecSuccess, let d = r as? Data, let s = String(data: d, encoding: .utf8) { out[id] = s }
      }
      return out
    }.value
  }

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
      Text("存本机钥匙串，用\(AppLock.biometryName == "锁屏密码" ? "" : AppLock.biometryName + "/")锁屏密码解锁查看；开着加密同步时会端到端加密同步到其他设备")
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
    .sheet(isPresented: $editing) {
      PwEntrySheet(title: has ? "修改密码" : "添加密码") { p in
        if let e = PwKeychain.save(accountId, p) { store.show(e); return false }
        store.show(has ? "已修改密码" : "已保存密码"); has = true; return true
      }
    }
    .confirmationDialog("删除这个密码？", isPresented: $askDelete, titleVisibility: .visible) {
      Button("删除", role: .destructive) { PwKeychain.delete(accountId); shown = nil; has = PwKeychain.has(accountId); store.show("已删除密码") }
    } message: { Text((PwSync.syncOn ? "开了同步的其他设备上也会一起删除，" : "只删除保存的密码，") + "不影响你在那个网站上的账号。") }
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

/// 添加 / 修改密码: a small sheet (an alert can't hold a show / hide toggle). The text lives in this view only.
struct PwEntrySheet: View {
  let title: String
  var subtitle: String? = nil
  /// true = saved (the sheet closes)
  let onSave: (String) -> Bool
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var phase
  @State private var text = ""
  @State private var visible = false
  @FocusState private var focus: Bool

  var body: some View {
    NavigationStack {
      VStack(alignment: .leading, spacing: 8) {
        if let subtitle { Text(subtitle).font(.system(size: 14)).foregroundStyle(.secondary).lineLimit(1) }
        HStack(spacing: 6) {
          Group {
            if visible { TextField("密码", text: $text) } else { SecureField("密码", text: $text) }
          }
          .font(visible ? .system(size: 17, design: .monospaced) : .system(size: 17))
          .textInputAutocapitalization(.never).autocorrectionDisabled()
          .focused($focus).submitLabel(.done).onSubmit(save)
          Button { visible.toggle(); focus = true } label: {
            Image(systemName: visible ? "eye.slash" : "eye").font(.system(size: 17, weight: .medium))
              .frame(width: 36, height: 36).contentShape(Rectangle())
          }.buttonStyle(PressStyle(scale: 0.9)).accessibilityLabel(visible ? "隐藏密码" : "显示密码")
        }
        .padding(.leading, 14).padding(.trailing, 6).padding(.vertical, 6)
        .liquidPanel(RoundedRectangle(cornerRadius: 16, style: .continuous))
        Text("存在这台设备的钥匙串里，开着加密同步时会加密同步到你的其他设备，不备份。").font(.system(size: 12)).foregroundStyle(.tertiary).padding(.horizontal, 4)
        Spacer(minLength: 0)
      }
      .padding(.horizontal, 20).padding(.top, 8)
      .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("取消") { text = ""; dismiss() } }
        ToolbarItem(placement: .confirmationAction) { Button("保存") { save() }.bold().disabled(text.isEmpty) }
      }
    }
    .presentationDetents([.height(subtitle == nil ? 210 : 236)])
    .presentationDragIndicator(.visible)
    .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { focus = true } }
    // shown text is hidden again before the app-switcher snapshot
    .onChange(of: phase) { _, p in if p != .active { visible = false } }
    .onDisappear { text = ""; visible = false }
  }

  private func save() {
    let p = text
    guard !p.isEmpty else { return }
    if onSave(p) { text = ""; dismiss() }
  }
}

/// 存密码 for several entries added at once: the new entries in a short list, each with 添加密码.
struct PwBatchSheet: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) private var dismiss
  let ids: [String]
  @State private var saved = Set<String>()
  @State private var editing: String? = nil

  var body: some View {
    let list = ids.compactMap { store.account($0) }
    NavigationStack {
      ScrollView {
        VStack(spacing: 8) {
          ForEach(list) { a in
            let done = saved.contains(a.id)
            Button { if !done { editing = a.id } } label: {
              HStack(spacing: 12) {
                AppIcon(name: a.name, domain: a.domain, icon: a.icon, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                  Text(a.name).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                  if let h = a.handle { Text(store.handleText(h)).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1) }
                }
                Spacer(minLength: 6)
                if done { Label("已保存", systemImage: "checkmark.circle.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(.green) }
                else { Label("添加密码", systemImage: "lock").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.accentColor) }
              }
              .padding(.horizontal, 12).padding(.vertical, 10)
              .liquidPanel(RoundedRectangle(cornerRadius: 18, style: .continuous))
              .contentShape(Rectangle())
            }.buttonStyle(PressStyle(scale: 0.98)).disabled(done)
          }
          Text("密码存在这台设备的钥匙串里，开着加密同步时会加密同步到你的其他设备，不备份。不想存的可以跳过。").font(.system(size: 12)).foregroundStyle(.tertiary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 4).padding(.top, 4)
        }.padding(.horizontal, 16).padding(.top, 8)
      }
      .navigationTitle("存密码").navigationBarTitleDisplayMode(.inline)
      .toolbar { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() }.bold() } }
    }
    .onAppear { saved = Set(ids.filter { PwKeychain.has($0) }) }
    .sheet(item: Binding(get: { editing.map(PwTarget.init) }, set: { editing = $0?.id })) { t in
      PwEntrySheet(title: "添加密码", subtitle: store.account(t.id)?.name) { p in
        if let e = PwKeychain.save(t.id, p) { store.show(e); return false }
        saved.insert(t.id); store.show("已保存密码")
        // walk on to the next entry without a password
        let next = list.first { !saved.contains($0.id) && $0.id != t.id }?.id
        if let next { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { editing = next } }
        return true
      }
    }
  }
}

private struct PwTarget: Identifiable { let id: String }
