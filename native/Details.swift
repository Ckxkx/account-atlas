import SwiftUI
import UIKit

struct IdentityDetail: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  let id: String
  @State private var askDelete = false
  @State private var copied = 0

  var body: some View {
    if let i = store.identity(id) {
      let accs = store.accounts(of: id)
      NavigationStack {
        ScrollView {
          VStack(spacing: 0) {
            WalletCard(identity: i).padding(.horizontal, 28).padding(.top, 8)
            HStack(spacing: 10) {
              action("复制", "doc.on.doc") { store.copySecret(i); copied += 1 }
              action("编辑", "pencil") { store.route = .editIdentity(i.id) }
              action("删除", "trash", role: .destructive) { askDelete = true }
            }
            .padding(.horizontal, 20).padding(.top, 26)
            .sensoryFeedback(.success, trigger: copied)
            if !i.notes.isEmpty {
              section("备注")
              Text(i.notes).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                .liquidPanel(RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(.horizontal, 20)
            }
            links(i)
            section((i.isLogin ? "用它登录的 " : "用它注册或绑定的 ") + "\(accs.count) 个网站与 App")
            VStack(spacing: 8) {
              ForEach(accs) { a in
                Button { store.route = .account(a.id) } label: { ReelRow(account: a) }.buttonStyle(PressStyle(scale: 0.98))
              }
              Button { store.route = .picker(i.id) } label: {
                Label("添加网站或 App", systemImage: "plus").font(.system(size: 16, weight: .semibold))
                  .frame(maxWidth: .infinity).frame(height: 52)
                  .liquidPanel(RoundedRectangle(cornerRadius: 18, style: .continuous))
              }.buttonStyle(PressStyle(scale: 0.98))
            }.padding(.horizontal, 20)
            viaSites(i, direct: accs)
            Color.clear.frame(height: 30)
          }
        }
        .background(alignment: .top) {
          skinGradient(i.color).frame(height: 420).blur(radius: 70).opacity(0.55).ignoresSafeArea()
        }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { dismiss() } label: { Image(systemName: "xmark") } } }
        .confirmationDialog("删除 \(store.title(i))？", isPresented: $askDelete, titleVisibility: .visible) {
          Button("删除", role: .destructive) {
            store.mutate("已删除") { s in
              s.identities.removeAll { $0.id == i.id }
              for k in s.accounts.indices { s.accounts[k].identityIds.removeAll { $0 == i.id } }
              // login cards bound to it just lose the binding
              for k in s.identities.indices where s.identities[k].bindIDs.contains(i.id) { s.identities[k].setBinds(s.identities[k].bindIDs.filter { $0 != i.id }) }
            }
            store.setKind(store.kind)
            dismiss()
          }
        } message: { Text(accs.isEmpty ? "删除后可以撤销。" : "它会从 \(accs.count) 个网站与 App 的记录里移除，这些网站本身会保留。") }
      }
    }
  }

  /// login card: the email / phone it is bound to. Email / phone: the login cards bound to it.
  @ViewBuilder func links(_ i: Identity) -> some View {
    if i.isLogin {
      // 2.5: can be bound to several (a phone and the QQ mailbox)
      let binds = store.binds(i)
      if !binds.isEmpty {
        section(binds.count > 1 ? "绑定的 \(binds.count) 个手机号 / 邮箱" : "绑定")
        VStack(spacing: 8) {
          ForEach(binds) { v in
            Button { store.route = .identity(v.id) } label: { identityRow(v, sub: v.kindName + (v.label.isEmpty ? "" : " · " + store.display(v))) }
              .buttonStyle(PressStyle(scale: 0.98))
          }
        }.padding(.horizontal, 20)
      }
    } else {
      let bound = store.boundLogins(i.id)
      section("绑定了这个号的" + loginGroupName(store.data))
      VStack(spacing: 8) {
        ForEach(bound) { l in
          Button { store.route = .identity(l.id) } label: { identityRow(l, sub: l.kindName + " " + store.display(l)) }
            .buttonStyle(PressStyle(scale: 0.98))
        }
        // 2.5: made from here, the QQ / 微信 is already bound to this number or address: nothing typed twice
        Button { store.route = .newBound(i.id) } label: {
          Label("添加绑定的 QQ / 微信 / Facebook", systemImage: "plus").font(.system(size: 15, weight: .semibold))
            .frame(maxWidth: .infinity).frame(height: 48)
            .liquidPanel(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }.buttonStyle(PressStyle(scale: 0.98))
      }.padding(.horizontal, 20)
    }
  }
  /// sites that log in with a 微信 / QQ / Apple card bound to this email / phone (affected when it changes)
  @ViewBuilder func viaSites(_ i: Identity, direct: [Account]) -> some View {
    if !i.isLogin {
      let seen = Set(direct.map(\.id))
      ForEach(store.boundLogins(i.id)) { l in
        let more = store.accounts(of: l.id).filter { !seen.contains($0.id) }
        if !more.isEmpty {
          section("通过\(l.isQQ ? " QQ " : l.isFacebook ? " Facebook " : "微信")登录的 \(more.count) 个网站与 App")
          VStack(spacing: 8) {
            ForEach(more) { a in
              Button { store.route = .account(a.id) } label: { ReelRow(account: a) }.buttonStyle(PressStyle(scale: 0.98))
            }
          }.padding(.horizontal, 20)
        }
      }
    }
  }
  func identityRow(_ i: Identity, sub: String) -> some View {
    HStack(spacing: 12) {
      IdentityGlyph(identity: i, size: 15).foregroundStyle(.white).frame(width: 40, height: 28)
        .background(skinGradient(i.color), in: CardShape(sim: i.isPhone))
      VStack(alignment: .leading, spacing: 2) {
        Text(store.title(i)).font(.system(size: 16, weight: .semibold)).lineLimit(1)
        Text(sub).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
      }
      Spacer()
      Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary)
    }
    .padding(12).liquidPanel(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .foregroundStyle(.primary)
  }

  func section(_ s: String) -> some View {
    Text(s).font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 36).padding(.top, 26).padding(.bottom, 8)
  }
  func action(_ t: String, _ icon: String, role: ButtonRole? = nil, _ fn: @escaping () -> Void) -> some View {
    Button(role: role, action: fn) {
      VStack(spacing: 6) {
        Image(systemName: icon).font(.system(size: 19, weight: .medium))
        Text(t).font(.system(size: 13, weight: .medium))
      }
      .foregroundStyle(role == .destructive ? Color.red : Color.primary)
      .frame(maxWidth: .infinity).frame(height: 66)
      .liquidPanel(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }.buttonStyle(PressStyle())
  }
}

struct AccountDetail: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @Environment(\.openURL) var openURL
  let id: String
  @State private var askDelete = false
  @State private var chooser = false
  @State private var copied = 0
  @State private var notInstalled: String? = nil   // 密码存在哪 › 打开: 「没装 XX」

  var body: some View {
    if let a = store.account(id) {
      let d = cleanDomain(a.domain), b = brandColor(name: a.name, domain: a.domain)
      NavigationStack {
        ScrollView {
          VStack(spacing: 0) {
            AppIcon(name: a.name, domain: a.domain, icon: a.icon, size: 96)
              .bakedShadow(RoundedRectangle(cornerRadius: 96 * 0.235, style: .continuous), key: "icon96" + a.name + a.domain, color: b.opacity(0.5), radius: 24, y: 10).padding(.top, 10)
            Text(a.name).font(.system(size: 26, weight: .bold)).padding(.top, 14)
            if let h = a.handle { Text(store.handleText(h)).font(.system(size: 15)).foregroundStyle(.secondary).padding(.top, 2) }
            let linked = a.identityIds.compactMap { store.identity($0) }
            HStack(spacing: 6) {
              tag(a.category)
              // the website opens from its domain chip
              if !d.isEmpty {
                Button { if let u = URL(string: "https://" + d) { openURL(u) } } label: {
                  HStack(spacing: 3) { Text(d); Image(systemName: "arrow.up.right").font(.system(size: 10, weight: .bold)) }
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(Color.accentColor)
                    .padding(.horizontal, 9).padding(.vertical, 4).liquidPanel(Capsule())
                }.buttonStyle(PressStyle(scale: 0.94)).accessibilityLabel("打开网站 " + d)
              }
            }.padding(.top, 10)
            HStack(spacing: 10) {
              // 2.5: copies the value of the identity this app logs in with (a chooser when there are several)
              act("复制账号", "doc.on.doc", disabled: linked.isEmpty, sub: linked.isEmpty ? "未关联身份" : nil) {
                if linked.count == 1 { store.copySecret(linked[0]); copied += 1 } else { chooser = true }
              }
              act("编辑", "pencil") { store.route = .editAccount(a.id) }
              act("删除", "trash", destructive: true) { askDelete = true }
            }.padding(.horizontal, 20).padding(.top, 24)
            Text(a.identityIds.contains { store.identity($0)?.isLogin == true } ? "怎么登录 / 用的身份" : "用的邮箱和手机号").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
              .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 36).padding(.top, 26).padding(.bottom, 8)
            VStack(spacing: 10) {
              let list = a.identityIds.compactMap { store.identity($0) }
              if list.isEmpty { Text("还没有关联，点编辑选一个。").foregroundStyle(.secondary).padding() }
              ForEach(list) { i in
                Button { store.route = .identity(i.id) } label: {
                  HStack(spacing: 12) {
                    IdentityGlyph(identity: i, size: 15).foregroundStyle(.white).frame(width: 40, height: 28)
                      .background(skinGradient(i.color), in: CardShape(sim: i.isPhone))
                    VStack(alignment: .leading, spacing: 2) {
                      Text(store.title(i)).font(.system(size: 16, weight: .semibold))
                      if !i.label.isEmpty { Text(store.display(i)).font(.system(size: 13)).foregroundStyle(.secondary) }
                    }
                    Spacer()
                    Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary)
                  }
                  .padding(12).liquidPanel(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }.buttonStyle(PressStyle(scale: 0.98)).foregroundStyle(.primary)
              }
            }.padding(.horizontal, 20)
            if let label = a.pwAtLabel { pwAtRow(a, label) }
            if !a.notes.isEmpty {
              Text("备注").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 36).padding(.top, 26).padding(.bottom, 8)
              Text(a.notes).frame(maxWidth: .infinity, alignment: .leading).padding(14)
                .liquidPanel(RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(.horizontal, 20)
            }
            Text("添加于 " + Date(timeIntervalSince1970: a.createdAt / 1000).formatted(date: .long, time: .omitted))
              .font(.system(size: 12)).foregroundStyle(.tertiary).padding(.top, 24).padding(.bottom, 30)
          }
        }
        .background(alignment: .top) { b.frame(height: 360).blur(radius: 90).opacity(0.45).ignoresSafeArea() }
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { dismiss() } label: { Image(systemName: "xmark") } } }
        .sensoryFeedback(.success, trigger: copied)
        .confirmationDialog("复制哪个账号？", isPresented: $chooser, titleVisibility: .visible) {
          ForEach(a.identityIds.compactMap { store.identity($0) }) { i in
            Button(i.kindName + " " + maskValue(i) + (i.label.isEmpty ? "" : " · " + store.labelText(i.label))) { store.copySecret(i); copied += 1 }
          }
          Button("取消", role: .cancel) {}
        } message: { Text("只显示打码后的账号，复制的是完整内容，60 秒后自动清除。") }
        .alert(notInstalled.map { "没装 " + $0 } ?? "", isPresented: Binding(get: { notInstalled != nil }, set: { if !$0 { notInstalled = nil } })) {
          Button("好", role: .cancel) {}
        }
        .confirmationDialog("删除 \(a.name)？", isPresented: $askDelete, titleVisibility: .visible) {
          Button("删除", role: .destructive) { store.mutate("已删除") { s in s.accounts.removeAll { $0.id == a.id } }; dismiss() }
        } message: { Text("只删除这条记录，不影响你在那个网站上的账号。") }
      }
    }
  }
  /// 密码存在哪: which password manager holds it (never the password); 打开 launches that app
  @ViewBuilder func pwAtRow(_ a: Account, _ label: String) -> some View {
    let m = PwManager.all.first { $0.id == a.pwAt }
    Text("密码存在哪").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 36).padding(.top, 26).padding(.bottom, 8)
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 2) {
        Text(label).font(.system(size: 16, weight: .semibold)).lineLimit(1)
        if let h = m?.hint { Text(h).font(.system(size: 13)).foregroundStyle(.secondary) }
      }
      Spacer(minLength: 0)
      if let m, !m.schemes.isEmpty {
        Button { openManager(m) } label: {
          Text("打开").font(.system(size: 15, weight: .semibold)).foregroundStyle(Color.accentColor)
            .padding(.horizontal, 14).padding(.vertical, 6).liquidPanel(Capsule())
        }.buttonStyle(PressStyle(scale: 0.94)).accessibilityLabel("打开 " + m.app)
      }
    }
    .padding(.horizontal, 14).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
    .liquidPanel(RoundedRectangle(cornerRadius: 16, style: .continuous)).padding(.horizontal, 20)
  }
  /// tries each scheme in turn; open() answers false when no app takes it (no canOpenURL, so no
  /// LSApplicationQueriesSchemes needed)
  func openManager(_ m: PwManager) {
    Task { @MainActor in
      for s in m.schemes { if let u = URL(string: s), await UIApplication.shared.open(u) { return } }
      notInstalled = m.app
    }
  }
  func tag(_ s: String) -> some View {
    Text(s).font(.system(size: 12, weight: .medium)).padding(.horizontal, 9).padding(.vertical, 4).liquidPanel(Capsule())
  }
  func act(_ t: String, _ icon: String, disabled: Bool = false, destructive: Bool = false, sub: String? = nil, _ fn: @escaping () -> Void) -> some View {
    Button(action: fn) {
      VStack(spacing: sub == nil ? 6 : 3) {
        Image(systemName: icon).font(.system(size: 19, weight: .medium))
        Text(t).font(.system(size: 13, weight: .medium))
        if let sub { Text(sub).font(.system(size: 10)).foregroundStyle(.secondary) }
      }
      .foregroundStyle(destructive ? Color.red : Color.primary)
      .frame(maxWidth: .infinity).frame(height: 66)
      .liquidPanel(RoundedRectangle(cornerRadius: 18, style: .continuous))
    }.buttonStyle(PressStyle()).disabled(disabled).opacity(disabled ? 0.35 : 1)
  }
}
