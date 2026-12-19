import SwiftUI
import UIKit
import Photos

// MARK: - 2.5 分享我的星图: a card image of which apps the user has, grouped by identity. By default no
// email, number, QQ or 微信号 appears on it at all; the user picks which identities go in.

struct ShareSheet: View {
  @EnvironmentObject var store: Store
  @Environment(\.dismiss) var dismiss
  @Environment(\.colorScheme) var scheme
  @State private var hide = true
  @State private var showMe = true
  @AppStorage(Profile.photoKey) private var mePhoto = false
  @AppStorage(Profile.revKey) private var meRev = 0
  @State private var chosen: Set<String> = []
  @State private var ready = false
  @State private var image: UIImage? = nil

  var withApps: [Identity] {
    (store.index.emails + store.index.phones + store.index.logins).filter { !store.accounts(of: $0.id).isEmpty }
  }
  var picked: [Identity] { withApps.filter { chosen.contains($0.id) } }
  var renderKey: String { "\(hide)|\(showMe)|\(store.profile.nameText)|\(store.profile.avatarID)|\(mePhoto)|\(meRev)|\(scheme == .dark)|" + picked.map(\.id).joined(separator: ",") }

  var body: some View {
    NavigationStack {
      Form {
        Section {
          ShareCard(ids: picked, hideValues: hide, dark: scheme == .dark, showMe: showMe)
            .frame(maxWidth: .infinity)
            .shadow(color: .black.opacity(0.3), radius: 18, y: 8)
        }
        .listRowBackground(Color.clear)
        Section {
          Button { if let img = image { ImageShare.save(img, store: store) } } label: {
            Label("保存到相册", systemImage: "square.and.arrow.down")
          }.disabled(image == nil || picked.isEmpty)
        }
        Section {
          Toggle("隐藏所有账号", isOn: $hide.animation(Motion.smooth))
          Toggle("显示头像和昵称", isOn: $showMe.animation(Motion.smooth))
        } footer: { Text("打开时卡片上只有身份的种类和数量，不出现任何邮箱、手机号、QQ 号或微信号。") }
        Section {
          ForEach(withApps) { i in
            let on = chosen.contains(i.id)
            Button {
              withAnimation(Motion.snappy) { if on { chosen.remove(i.id) } else { chosen.insert(i.id) } }
            } label: {
              HStack(spacing: 12) {
                IdentityGlyph(identity: i, size: 12).foregroundStyle(.white).frame(width: 36, height: 24)
                  .background(skinGradient(cardTint(i)), in: CardShape(sim: i.isPhone))
                VStack(alignment: .leading, spacing: 1) {
                  Text(store.title(i)).foregroundStyle(.primary).lineLimit(1)
                  Text(i.kindName + " · \(store.accounts(of: i.id).count) 个 App").font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22))
                  .foregroundStyle(on ? Color(hex: cardTint(i)) : Color.secondary.opacity(0.5))
              }
            }
          }
          if withApps.isEmpty { Text("还没有关联了 App 的身份。").foregroundStyle(.secondary) }
        } header: { Text("包含哪些身份") }
      }
      .navigationTitle("分享我的星图").navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          // 3.0.1: the picture itself (UIImage) goes to the share sheet, so it offers 存储图像 and apps get an image,
          // not a PNG file that only 存储到文件 could take
          Button { if let img = image { ImageShare.present(img) } } label: { Text("分享").bold() }
            .disabled(image == nil || picked.isEmpty)
        }
      }
      .onAppear { if !ready { chosen = Set(withApps.map(\.id)); ready = true } }
      .task(id: renderKey) { await render() }
    }
  }

  /// rendered natively (ImageRenderer) at 3x, with the theme the user is looking at
  @MainActor func render() {
    // 3.0: exported square-cornered and opaque. A rounded card left transparent corners, which WeChat / Photos
    // flatten to white, so the shared picture had white corners round it.
    let card = ShareCard(ids: picked, hideValues: hide, dark: scheme == .dark, showMe: showMe, rounded: false)
      .environmentObject(store)
      .environment(\.colorScheme, scheme)
    let r = ImageRenderer(content: card)
    r.scale = 3
    r.isOpaque = true
    image = r.uiImage
  }
}

/// The image itself (3.0): a poster instead of a stack of coloured blocks. The apps orbit the logo on three
/// rings, each with a dot in the colour of the identity it uses; under it one quiet line per identity and the
/// top categories. Fixed width, plain fills (no glass, no live blur) so it renders the same off screen.
struct ShareCard: View {
  @EnvironmentObject var store: Store
  let ids: [Identity]
  let hideValues: Bool
  let dark: Bool
  var showMe = true
  /// on screen the card has rounded corners; the exported image is full bleed (no transparent corners)
  var rounded = true

  static let rings: [(r: CGFloat, n: Int, size: CGFloat)] = [(58, 6, 30), (100, 11, 30), (142, 16, 28)]
  static let side: CGFloat = 316

  var body: some View {
    let fg: Color = dark ? .white : Color(hex: "#15151a")
    let sub: Color = dark ? Color.white.opacity(0.58) : Color(hex: "#3c3c43").opacity(0.66)
    let line: Color = dark ? Color.white.opacity(0.1) : Color.black.opacity(0.08)
    let chosen = Set(ids.map(\.id))
    let accs = store.data.accounts.filter { a in a.identityIds.contains { chosen.contains($0) } }.sorted { $0.createdAt < $1.createdAt }
    let order = store.index.allCategories
    let cats = Dictionary(grouping: accs, by: \.category).map { ($0.key, $0.value.count) }
      .sorted { $0.1 != $1.1 ? $0.1 > $1.1 : (order.firstIndex(of: $0.0) ?? .max) < (order.firstIndex(of: $1.0) ?? .max) }
    let accent = Color(hex: ids.first.map { cardTint($0) } ?? "#5e5ce6")
    let emails = ids.filter { $0.type == "email" }.count, phones = ids.filter { $0.type == "phone" }.count
    let logins = ids.filter(\.isLogin).count
    let meName = store.profile.nameText
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 10) {
        if showMe { AvatarView(size: 38, still: true) }
        VStack(alignment: .leading, spacing: 1) {
          Text(showMe && !meName.isEmpty ? "\(meName) 的账号星图" : "我的账号星图").font(.system(size: 14, weight: .bold)).foregroundStyle(fg).lineLimit(1)
          Text(Date().formatted(.dateTime.year().month().day())).font(.system(size: 11)).foregroundStyle(sub)
        }
        Spacer(minLength: 0)
      }
      HStack(alignment: .firstTextBaseline, spacing: 6) {
        Text("\(accs.count)").font(.system(size: 46, weight: .heavy, design: .rounded)).foregroundStyle(fg)
        Text("个网站与 App").font(.system(size: 15, weight: .semibold)).foregroundStyle(fg)
      }.padding(.top, 12)
      HStack(spacing: 0) {
        stat(emails, "邮箱", fg: fg, sub: sub)
        stat(phones, "手机号", fg: fg, sub: sub)
        if logins > 0 { stat(logins, loginGroupName(store.data).replacingOccurrences(of: " ", with: ""), fg: fg, sub: sub) }
        stat(ids.count, "身份", fg: fg, sub: sub)
      }
      .padding(.vertical, 10)
      .background(fg.opacity(0.06), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      .padding(.top, 8)
      orbit(accs, line: line, fg: fg).frame(width: Self.side, height: Self.side).padding(.top, 10)
      if ids.isEmpty {
        Text("选几个身份放进卡片里。").font(.system(size: 14)).foregroundStyle(sub).frame(maxWidth: .infinity).padding(.vertical, 8)
      } else {
        VStack(spacing: 0) {
          ForEach(Array(ids.prefix(5).enumerated()), id: \.element.id) { k, i in
            if k > 0 { Rectangle().fill(line).frame(height: 0.6) }
            legend(i, fg: fg, sub: sub)
          }
          if ids.count > 5 {
            Rectangle().fill(line).frame(height: 0.6)
            Text("还有 \(ids.count - 5) 个身份").font(.system(size: 12, weight: .medium)).foregroundStyle(sub).frame(maxWidth: .infinity, alignment: .leading).padding(.vertical, 9)
          }
        }.padding(.top, 14)
      }
      if !cats.isEmpty {
        HStack(spacing: 6) {
          ForEach(Array(cats.prefix(4).enumerated()), id: \.offset) { _, c in
            Text("\(c.0) \(c.1)").font(.system(size: 11, weight: .semibold)).foregroundStyle(fg.opacity(0.85))
              .padding(.horizontal, 9).frame(height: 22).background(fg.opacity(0.07), in: Capsule())
          }
        }.padding(.top, 12)
      }
      HStack(spacing: 6) {
        Image(uiImage: UIImage(named: "LogoStar") ?? UIImage(systemName: "sparkles")!)
          .resizable().frame(width: 16, height: 16).clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        Text("账号星图").font(.system(size: 12, weight: .semibold)).foregroundStyle(fg)
        Spacer()
        Text("huichen.dev/account-atlas").font(.system(size: 11)).foregroundStyle(sub)
      }.padding(.top, 16)
    }
    .padding(22)
    .frame(width: 360)
    .background {
      ZStack {
        LinearGradient(colors: dark ? [Color(hex: "#0d0d1a"), Color(hex: "#06060b")] : [Color(hex: "#fbfbfd"), Color(hex: "#eceef5")], startPoint: .top, endPoint: .bottom)
        RadialGradient(colors: [accent.opacity(dark ? 0.42 : 0.2), .clear], center: UnitPoint(x: 0.5, y: 0.36), startRadius: 0, endRadius: 230)
        Canvas { ctx, size in
          var g = SplitMix(seed: 11)
          for _ in 0..<46 {
            let x = g.next() * size.width, y = g.next() * size.height, rr = 0.4 + g.next() * 1.2, a = 0.12 + g.next() * 0.4
            ctx.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)), with: .color((dark ? Color.white : accent).opacity(a)))
          }
        }
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: rounded ? 30 : 0, style: .continuous))
  }

  /// the logo in the middle, three faint rings, the apps placed evenly round them (inner ring first);
  /// what doesn't fit is a +n on the outer ring
  func orbit(_ accs: [Account], line: Color, fg: Color) -> some View {
    let c = Self.side / 2
    let cap = Self.rings.reduce(0) { $0 + $1.n }
    let shown = Array(accs.prefix(accs.count > cap ? cap - 1 : cap))
    var slots: [(Account?, CGPoint, CGFloat)] = []
    var left = shown[...]
    for (k, ring) in Self.rings.enumerated() {
      let take = Array(left.prefix(ring.n)); left = left.dropFirst(take.count)
      let n = (k == Self.rings.count - 1 && accs.count > cap) ? take.count + 1 : take.count
      guard n > 0 else { continue }
      let start = -Double.pi / 2 + Double(k) * 0.35
      for j in 0..<n {
        let t = start + Double(j) * 2 * .pi / Double(n)
        let p = CGPoint(x: c + ring.r * CGFloat(cos(t)), y: c + ring.r * CGFloat(sin(t)))
        slots.append((j < take.count ? take[j] : nil, p, ring.size))
      }
    }
    let used = Set(ids.map(\.id))
    return ZStack {
      ForEach(0..<Self.rings.count, id: \.self) { k in
        Circle().stroke(line, lineWidth: 1).frame(width: Self.rings[k].r * 2, height: Self.rings[k].r * 2).position(x: c, y: c)
      }
      Image(uiImage: UIImage(named: "LogoStar") ?? UIImage(systemName: "sparkles")!)
        .resizable().frame(width: 54, height: 54).clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .shadow(color: .black.opacity(0.3), radius: 10, y: 4).position(x: c, y: c)
      ForEach(Array(slots.enumerated()), id: \.offset) { _, sl in
        Group {
          if let a = sl.0 {
            AppIcon(name: a.name, domain: a.domain, icon: a.icon, size: sl.2)
              .overlay(alignment: .bottomTrailing) {
                if let iid = a.identityIds.first(where: { used.contains($0) }), let i = store.identity(iid) {
                  Circle().fill(Color(hex: cardTint(i))).frame(width: 9, height: 9)
                    .overlay(Circle().stroke(dark ? Color.black : Color.white, lineWidth: 1.5)).offset(x: 2, y: 2)
                }
              }
          } else {
            Text("+\(accs.count - shown.count)").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(fg)
              .frame(width: sl.2, height: sl.2).background(fg.opacity(0.1), in: Circle())
          }
        }.position(sl.1)
      }
    }
  }

  func stat(_ n: Int, _ l: String, fg: Color, sub: Color) -> some View {
    VStack(spacing: 1) {
      Text("\(n)").font(.system(size: 18, weight: .bold, design: .rounded)).foregroundStyle(fg)
      Text(l).font(.system(size: 10.5, weight: .medium)).foregroundStyle(sub).lineLimit(1)
    }.frame(maxWidth: .infinity)
  }

  func legend(_ i: Identity, fg: Color, sub: Color) -> some View {
    let n = store.accounts(of: i.id).count
    let name = hideValues ? (i.label.isEmpty || store.hideNames ? "" : store.labelText(i.label)) : maskValue(i)
    return HStack(spacing: 10) {
      IdentityGlyph(identity: i, size: 10).foregroundStyle(.white).frame(width: 30, height: 20)
        .background(skinGradient(cardTint(i)), in: CardShape(sim: i.isPhone))
      Text(i.kindName).font(.system(size: 14, weight: .semibold)).foregroundStyle(fg)
      if !name.isEmpty { Text(name).font(.system(size: 13)).foregroundStyle(sub).lineLimit(1) }
      Spacer(minLength: 6)
      Text("\(n)").font(.system(size: 15, weight: .bold, design: .rounded)).foregroundStyle(fg)
      Text("个").font(.system(size: 11, weight: .medium)).foregroundStyle(sub)
    }.padding(.vertical, 9)
  }
}


/// 3.0.1: sharing and saving a rendered picture. The share sheet gets the UIImage itself (存储图像, 微信 as a photo);
/// 保存到相册 adds it straight to Photos (add-only access, asked the first time).
@MainActor enum ImageShare {
  static func present(_ img: UIImage) {
    guard let top = topController() else { return }
    let vc = UIActivityViewController(activityItems: [img], applicationActivities: nil)
    if let pop = vc.popoverPresentationController {
      pop.sourceView = top.view
      pop.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.maxY - 40, width: 1, height: 1)
      pop.permittedArrowDirections = []
    }
    top.present(vc, animated: true)
  }
  static func save(_ img: UIImage, store: Store) {
    PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
      guard st == .authorized || st == .limited else {
        Task { @MainActor in store.show("没有相册权限：设置 › 账号星图 › 照片 里允许添加") }
        return
      }
      PHPhotoLibrary.shared().performChanges({ PHAssetChangeRequest.creationRequestForAsset(from: img) }) { ok, _ in
        Task { @MainActor in
          store.show(ok ? "已保存到相册" : "没保存成功，再试一次")
          if ok { UINotificationFeedbackGenerator().notificationOccurred(.success) }
        }
      }
    }
  }
  static func topController() -> UIViewController? {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    let win = scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? scenes.first?.windows.first
    var c = win?.rootViewController
    while let p = c?.presentedViewController, !p.isBeingDismissed { c = p }
    return c
  }
}
