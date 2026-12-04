import SwiftUI

struct WalletView: View {
  @Environment(Store.self) var store
  @Namespace private var seg

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: 0) {
          header
          DemoBanner().padding(.horizontal, 20).padding(.top, 12)
          KindSwitch().padding(.horizontal, 20).padding(.top, 14)
          deck.padding(.top, 14)
          dots.padding(.top, 2)
          AppGrid().padding(.horizontal, 20).padding(.top, 26)
          Timeline().padding(.horizontal, 20).padding(.top, 34)
          Color.clear.frame(height: 40)
        }
      }
      .scrollIndicators(.hidden)
      .tabContentEnter(0)
      .background(Glow().ignoresSafeArea())
      .toolbar { TopButtons() }
    }
  }

  var header: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("账号").font(.system(size: 34, weight: .bold))
      Text(summary).font(.system(size: 15)).foregroundStyle(.secondary)
    }
    .padding(.horizontal, 20)
  }
  var summary: String {
    let e = store.index.emails.count, p = store.index.phones.count, l = store.index.logins.count, a = store.data.accounts.count
    if store.data.identities.isEmpty && a == 0 { return "先添加一个邮箱或手机号" }
    return "\(e) 个邮箱、\(p) 个手机号" + (l > 0 ? "、\(l) 个" + loginGroupName(store.data) : "") + "，关联着 \(a) 个网站与 App"
  }

  // coverflow of identity cards
  var deck: some View {
    ScrollView(.horizontal) {
      LazyHStack(spacing: 14) {
        ForEach(store.deck) { i in
          Button { store.route = .identity(i.id) } label: { WalletCard(identity: i) }
            .buttonStyle(PressStyle(scale: 0.97))
            .containerRelativeFrame(.horizontal)
            .scrollTransition(.interactive, axis: .horizontal) { c, phase in
              c.rotation3DEffect(.degrees(phase.value * -18), axis: (x: 0, y: 1, z: 0), perspective: 0.6)
                .scaleEffect(1 - abs(phase.value) * 0.1)
                .opacity(1 - abs(phase.value) * 0.35)
            }
            .id(i.id)
        }
        AddCard(kind: store.kind)
          .containerRelativeFrame(.horizontal)
          .scrollTransition(.interactive, axis: .horizontal) { c, phase in
            c.scaleEffect(1 - abs(phase.value) * 0.1).opacity(1 - abs(phase.value) * 0.35)
          }
          .id("add")
      }
      .scrollTargetLayout()
      .padding(.vertical, 26)
    }
    .scrollIndicators(.hidden)
    .scrollClipDisabled()
    .scrollTargetBehavior(.viewAligned)
    .scrollPosition(id: Binding(get: { store.activeID }, set: { v in if let v { store.activeID = v } }))
    .safeAreaPadding(.horizontal, 34)
    .sensoryFeedback(.selection, trigger: store.activeID)
    .id(store.kind)
    .transition(.asymmetric(insertion: .move(edge: store.kind == "email" ? .leading : .trailing).combined(with: .opacity), removal: .opacity))
  }
  var dots: some View {
    HStack(spacing: 6) {
      ForEach(store.deck.map(\.id) + ["add"], id: \.self) { id in
        Capsule().fill(id == (store.activeID ?? store.deck.first?.id ?? "add") ? Color.primary : Color.secondary.opacity(0.35))
          .frame(width: id == store.activeID ? 16 : 6, height: 6)
      }
    }
    .frame(maxWidth: .infinity)
    .animation(Motion.snappy, value: store.activeID)
  }
}

struct Glow: View {
  @Environment(Store.self) var store
  @Environment(\.colorScheme) var scheme
  var body: some View {
    let c = Color(hex: store.active.map { cardTint($0) } ?? "#3a3a3c")
    ZStack {
      (scheme == .dark ? Color.black : Color(hex: "#f2f2f7"))
      RadialGradient(colors: [c.opacity(scheme == .dark ? 0.55 : 0.32), .clear], center: UnitPoint(x: 0.5, y: 0.18), startRadius: 0, endRadius: 420)
        .animation(Motion.gentle, value: store.activeID)
    }
  }
}

struct TopButtons: ToolbarContent {
  @Environment(Store.self) var store
  var body: some ToolbarContent {
    ToolbarItemGroup(placement: .topBarTrailing) {
      Button {
        ThemeFX.set(store.theme == "light" ? "dark" : "light", store: store)
      } label: {
        Image(systemName: store.theme == "light" ? "moon.fill" : "sun.max.fill")
          .contentTransition(.symbolEffect(.replace.downUp))
          .background(ThemeOrigin())
      }
      // + asks what to add: an identity (email / phone / Apple ID…) or a site / App. The 操作演示 still goes straight to the picker.
      if store.tourStep == "add" {
        Button { store.route = .picker(store.active?.id) } label: { Image(systemName: "plus").background(TourAnchor(id: "add")) }
      } else {
        Menu {
          Button { store.route = .newIdentity(store.kind) } label: { Label("添加身份", systemImage: "person.crop.rectangle") }
          Button { store.route = .picker(store.active?.id) } label: { Label("添加网站或 App", systemImage: "square.grid.2x2") }
        } label: { Image(systemName: "plus").background(TourAnchor(id: "add")) }
      }
      Button { store.route = .settings } label: { Image(systemName: "ellipsis") }
    }
  }
}

struct KindSwitch: View {
  @Environment(Store.self) var store
  @Namespace private var ns
  var body: some View {
    // iOS 26: a glass track with a plain tinted thumb. 2.8.1: the old interactive glass thumb, nested in the
    // glass track inside a GlassEffectContainer and moved with matchedGeometryEffect, made the system glass
    // renderer loop and crash (flicker, black screen) on iOS 27 betas when switching 邮箱 / 手机号.
    // 2.8.1: no live glass on the track either (see LiquidPanel)
    bar(glass: false)
  }

  func bar(glass: Bool) -> some View {
    HStack(spacing: 0) {
      ForEach([("email", "邮箱", "envelope"), ("phone", "手机号", "simcard"), ("login", loginGroupName(store.data).replacingOccurrences(of: " ", with: ""), "bubble.left.and.bubble.right")], id: \.0) { t in
        let k = t.0, name = t.1, icon = t.2
        let on = store.kind == k
        Button {
          withAnimation(Motion.smooth) { store.setKind(k) }
        } label: {
          HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 14, weight: .semibold))
            Text(name).font(.system(size: 15, weight: .semibold)).lineLimit(1)
            Text("\(k == "phone" ? store.index.phones.count : k == "login" ? store.index.logins.count : store.index.emails.count)").font(.system(size: 13, weight: .medium)).foregroundStyle(.secondary)
          }
          .frame(maxWidth: .infinity).frame(height: 36)
          .foregroundStyle(on ? .primary : .secondary)
          .background { if on { thumb(glass: glass) } }
          .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
      }
    }
    .padding(3)
    .modifier(KindSwitchChrome(glass: glass))
    .sensoryFeedback(.selection, trigger: store.kind)
  }

  @ViewBuilder func thumb(glass: Bool) -> some View {
    if #available(iOS 26.0, *), glass {
      Capsule().fill(Color.white.opacity(0.42))
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.5), lineWidth: 0.5))
        .shadow(color: .black.opacity(0.12), radius: 4, y: 1)
        .matchedGeometryEffect(id: "thumb", in: ns)
    } else {
      Capsule().fill(.background.opacity(0.9)).shadow(color: .black.opacity(0.18), radius: 6, y: 2)
        .matchedGeometryEffect(id: "thumb", in: ns)
    }
  }
}

private struct KindSwitchChrome: ViewModifier {
  let glass: Bool
  @ViewBuilder func body(content: Content) -> some View {
    if #available(iOS 26.0, *), glass { content.glassEffect(.regular, in: Capsule()) }
    else { content.background(.glass, in: Capsule()) }
  }
}

struct AddCard: View {
  @Environment(Store.self) var store
  let kind: String
  var body: some View {
    Button { store.route = .newIdentity(kind) } label: {
      VStack(spacing: 10) {
        Image(systemName: "plus").font(.system(size: 26, weight: .medium))
        Text(kind == "login" ? (store.data.identities.contains(where: { $0.isFacebook }) ? "添加微信、QQ 或 Facebook" : "添加微信或 QQ") : store.data.identities.isEmpty ? "从一个邮箱或手机号开始" : (kind == "phone" ? "添加手机号" : "添加邮箱")).font(.system(size: 16, weight: .semibold))
      }
      .foregroundStyle(.secondary)
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .aspectRatio(1.586, contentMode: .fit)
      .liquidPanel(CardShape(sim: kind == "phone"))
      .overlay(CardShape(sim: kind == "phone").stroke(style: StrokeStyle(lineWidth: 1.2, dash: [6, 5])).foregroundStyle(.secondary.opacity(0.5)))
    }
    .buttonStyle(PressStyle())
  }
}

// icons of what the front card unlocks
struct AppGrid: View {
  @Environment(Store.self) var store
  var body: some View {
    // on the dashed 「添加…」 card (with cards of this kind before it) there is no card to show Apps for: a quiet
    // line instead of jumping to every App. The empty wallet (only the start card) keeps the full grid.
    let ghost = store.activeID == "add" && !store.deck.isEmpty
    ZStack(alignment: .topLeading) {
      if ghost {
        Text("添加后，它注册过的网站会出现在这里").font(.system(size: 14)).foregroundStyle(.secondary)
          .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
          .transition(.opacity)
      } else {
        grid.transition(.opacity)
      }
    }
    .animation(Motion.smooth, value: ghost)
  }
  @ViewBuilder var grid: some View {
    let i = store.active
    let list = i.map { store.accounts(of: $0.id) } ?? store.index.byName
    // at most two rows of 4: past 8, seven Apps and a 「+N 全部」 tile
    let more = list.count > 8 ? list.count - 7 : 0
    let shown = more > 0 ? Array(list.prefix(7)) : list
    VStack(alignment: .leading, spacing: 14) {
      HStack(alignment: .firstTextBaseline) {
        VStack(alignment: .leading, spacing: 2) {
          Text(i.map { store.title($0) } ?? "全部网站与 App").font(.system(size: 22, weight: .bold)).lineLimit(1)
          if let i { Text((i.isLogin ? "用它登录的 " : "用它注册或绑定的 ") + "\(list.count) 个网站与 App").font(.system(size: 13)).foregroundStyle(.secondary) }
        }
        Spacer()
        Button { store.route = .picker(i?.id) } label: { Label("添加", systemImage: "plus").font(.system(size: 14, weight: .semibold)) }
          .buttonStyle(.bordered).buttonBorderShape(.capsule).tint(Color(hex: i.map { cardTint($0) } ?? "#0a84ff"))
      }
      LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: 4), spacing: 16) {
        ForEach(shown) { a in
          Button { store.route = .account(a.id) } label: {
            VStack(spacing: 6) {
              AppIcon(name: a.name, domain: a.domain, icon: a.icon, size: 58)
                .bakedShadow(RoundedRectangle(cornerRadius: 58 * 0.235, style: .continuous), key: "icon58" + a.name + a.domain,
                             color: brandColor(name: a.name, domain: a.domain).opacity(0.35), radius: 8, y: 4)
              Text(a.handle.map { store.handleText($0) } ?? a.name).font(.system(size: 12)).lineLimit(1).foregroundStyle(.primary)
            }
          }
          .buttonStyle(PressStyle(scale: 0.9))
          .transition(.scale(scale: 0.4).combined(with: .opacity))
        }
        if more > 0, let i {
          Button { store.route = .identity(i.id) } label: {
            VStack(spacing: 6) {
              Text("+\(more)").font(.system(size: 18, weight: .bold, design: .rounded)).frame(width: 58, height: 58)
                .liquidPanel(RoundedRectangle(cornerRadius: 58 * 0.235, style: .continuous))
              Text("全部").font(.system(size: 12)).foregroundStyle(.secondary)
            }
          }.buttonStyle(PressStyle(scale: 0.9))
        } else if let i, list.count < 8 {   // a full second row has no room for the 添加 tile (the header has one)
          Button { store.route = .picker(i.id) } label: {
            VStack(spacing: 6) {
              Image(systemName: "plus").font(.system(size: 20, weight: .medium)).frame(width: 58, height: 58)
                .liquidPanel(RoundedRectangle(cornerRadius: 58 * 0.235, style: .continuous))
              Text("添加").font(.system(size: 12)).foregroundStyle(.secondary)
            }
          }.buttonStyle(PressStyle(scale: 0.9))
        }
      }
      .animation(Motion.smooth, value: store.activeID)
      .padding(16)
      .liquidPanel(RoundedRectangle(cornerRadius: 26, style: .continuous))
      if list.isEmpty && i == nil { Text("还没有网站，从右上角的 + 开始。").font(.system(size: 14)).foregroundStyle(.secondary) }
    }
  }
}

struct Timeline: View {
  @Environment(Store.self) var store
  var body: some View {
    let list = store.index.recent
    let cal = Calendar.current
    let groups: [(Date, [Account])] = list.reduce(into: []) { g, a in
      let d = cal.startOfDay(for: Date(timeIntervalSince1970: a.createdAt / 1000))
      if let k = g.firstIndex(where: { $0.0 == d }) { g[k].1.append(a) } else { g.append((d, [a])) }
    }
    VStack(alignment: .leading, spacing: 14) {
      Text("最近添加").font(.system(size: 22, weight: .bold))
      if list.isEmpty { Text("添加的网站会按时间出现在这里。").font(.system(size: 14)).foregroundStyle(.secondary) }
      ForEach(groups, id: \.0) { g in
        let day = g.0, items = g.1
        HStack(alignment: .top, spacing: 12) {
          dateLabel(day).frame(width: 44)
          VStack(spacing: 8) {
            ForEach(items) { a in
              Button { store.route = .account(a.id) } label: { ReelRow(account: a, meta: a.category) }.buttonStyle(PressStyle(scale: 0.98))
            }
          }
        }
      }
    }
  }
  @ViewBuilder func dateLabel(_ d: Date) -> some View {
    let cal = Calendar.current
    if cal.isDateInToday(d) || cal.isDateInYesterday(d) {
      Text(cal.isDateInToday(d) ? "今天" : "昨天").font(.system(size: 15, weight: .bold)).foregroundStyle(cal.isDateInToday(d) ? Color.accentColor : .primary).padding(.top, 14)
    } else {
      VStack(spacing: 0) {
        Text("\(cal.component(.month, from: d))月").font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
        Text("\(cal.component(.day, from: d))").font(.system(size: 24, weight: .bold, design: .rounded))
      }.padding(.top, 6)
    }
  }
}
