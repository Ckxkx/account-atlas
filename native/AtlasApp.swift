import SwiftUI

@main
struct AtlasApp: App {
  @State private var store = Store()
  @StateObject private var sync = Sync()

  init() {
    // 2.5 (item 9): the iOS 26 floating tab bar sizes itself to its items; a little more room between them
    // makes it about 10% wider. UITabBar's public item spacing is the only knob iOS offers for its width.
    if #available(iOS 26.0, *) {
      let bar = UITabBar.appearance()
      bar.itemPositioning = .centered
      bar.itemSpacing = 14
    }
  }
  @Environment(\.scenePhase) private var phase

  var body: some Scene {
    WindowGroup {
      RootView()
        .environment(store)
        .environmentObject(sync)
        .onAppear {
          ThemeFX.apply(store.theme)
          sync.store = store
          AppLock.shared.toast = { [weak store] t in store?.show(t) }
          LockWindow.sync()   // 2.6 应用锁: locked from the first frame when it is on
          let s = sync
          store.onSaved = { [weak s] in s?.schedule() }
          // 卡片背景: own pictures no card points at any more go now, at launch (not on delete, so 撤销 keeps them)
          let keep = Set(store.realData.identities.compactMap(\.pic))
          Task.detached(priority: .background) { CardPics.prune(keep: keep) }
          Task { await sync.run() }
          // 检查更新: once a day at most; the alert waits for the lock screen / 操作演示 (RootView)
          DispatchQueue.main.asyncAfter(deadline: .now() + 3) { Updater.shared.maybeCheck() }
        }
        .onChange(of: phase) { _, p in
          AppLock.shared.scenePhase(p)
          if p == .active { Task { await sync.run() }; Updater.shared.maybeCheck() }
          // 2.5: values shown with the eye are masked again whenever the app leaves the screen
          if p != .active { store.remask() }
        }
    }
  }
}

struct RootView: View {
  @Environment(Store.self) var store
  @State private var tab = 0
  @State private var dir: CGFloat = 1
  /// 启动画面 (Splash.swift): the logo, then it fades into the first screen (≈ 0.6 s); the alerts wait for it
  @State private var splashOn = LaunchSplash.wanted
  private var updateOK: Bool { store.route == nil && store.tourStep == nil && store.mergeAsk == 0 && !AppLock.shared.blocking && !splashOn }

  // body is split into steps: as one expression it is too much for the type checker (Xcode 26)
  var body: some View {
    layered
      // 2.4: duplicates (incl. a former Apple login card and its email) are merged only after a yes, asked once
      .alert("合并重复的身份", isPresented: mergeShown) {
        Button("合并") { store.mergeDuplicates() }
        Button("暂不", role: .cancel) { store.declineMerge() }
      } message: { Text("发现 \(store.mergeAsk) 个重复的身份，合并后关系图更清晰，数据不会丢。") }
      .alert("要存这个账号的密码吗？", isPresented: askPwShown) {
        Button("存密码") {
          guard let id = store.askPassword else { return }
          store.askPassword = nil
          store.pwAutoEdit = id
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { store.route = .account(id) }
        }
        Button("跳过", role: .cancel) { store.askPassword = nil }
      } message: { Text("密码存在这台设备上，开着加密同步时会加密同步到你的其他设备，不备份。") }
      .alert("要存这 \(store.askPasswords?.count ?? 0) 个账号的密码吗？", isPresented: askPwsShown) {
        Button("存密码") {
          guard let ids = store.askPasswords else { return }
          store.askPasswords = nil
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { store.route = .pwBatch(ids) }
        }
        Button("跳过", role: .cancel) { store.askPasswords = nil }
      } message: { Text("在一个列表里逐个填写。密码存在这台设备上，开着加密同步时会加密同步到你的其他设备，不备份。") }
      // 检查更新: never over the lock screen, the 操作演示, a sheet or the merge question
      .updateAlert(updateOK)
      .onAppear { appear() }
  }

  private var mergeShown: Binding<Bool> {
    Binding(get: { store.mergeAsk > 0 && store.tourStep == nil && store.route == nil && !splashOn },
            set: { if !$0 && store.mergeAsk > 0 { store.declineMerge() } })
  }

  private var askPwShown: Binding<Bool> {
    Binding(get: { store.askPassword != nil && store.route == nil && store.tourStep == nil && !splashOn },
            set: { if !$0 { store.askPassword = nil } })
  }

  private var askPwsShown: Binding<Bool> {
    Binding(get: { store.askPasswords != nil && store.route == nil && store.tourStep == nil && !splashOn },
            set: { if !$0 { store.askPasswords = nil } })
  }

  private var tabSelection: Binding<Int> { Binding(get: { tab }, set: { t in dir = t >= tab ? 1 : -1; TabEnter.switched = true; tab = t }) }

  private var tabs: some View {
    TabView(selection: tabSelection) {
      // 卡包 / 全部 App animate their scroll content themselves (tabContentEnter, inside their NavigationStack), so the
      // navigation bar and its system glass buttons are never under the fade
      WalletView().tag(0).tabItem { Label("卡包", systemImage: "rectangle.stack.fill") }
      SitesView().tag(1).tabItem { Label("全部 App", systemImage: "square.grid.2x2.fill") }
      MapView().tabEnter(2, tab: tab, dir: dir).tag(2).tabItem { Label("关系图", systemImage: "point.3.connected.trianglepath.dotted") }
      // 3.0: 设置 is a tab now (年报、分享、开关 up top, the rest grouped), not a sheet behind the ⋯ button
      SettingsSheet(inTab: true).tag(3).tabItem { Label("我的", systemImage: "person.crop.circle.fill") }
    }
    .environment(\.selectedTab, tab)
    .environment(\.tabDir, dir)
    // 3.0: one Glow behind the whole TabView. While the tab bar cross-fades two pages both are part
    // transparent for a few frames, and what showed through was the bare window (black): a dark flash on
    // every switch. Now the dip lands on the same page colour, so the switch is a clean cross-fade.
    .background(Glow().ignoresSafeArea())
    .sensoryFeedback(.selection, trigger: tab)
    .hidesTabBarWhileScrolling()
    .onChange(of: store.theme) { _, t in ThemeFX.apply(t) }
    // a full-screen cover (年报) can leave its own style on the window: put the user's theme back when it closes
    .onChange(of: store.yearReport == nil) { _, closed in if closed { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { ThemeFX.apply(store.theme) } } }
    .sheet(item: Binding(get: { store.route }, set: { r in store.route = r })) { r in sheet(r) }
    .fullScreenCover(isPresented: yearShown) { yearCover }
    // an old route to the 设置 sheet, or a tip asking for it, shows the 我的 tab instead
    .onChange(of: store.route) { _, r in if r == .settings { store.route = nil; go(3) } }
    .onChange(of: store.tabRequest) { _, t in if let t { store.route = nil; go(t); store.tabRequest = nil } }
  }

  // 星图年报 (YearReport.swift)
  private var yearShown: Binding<Bool> {
    Binding(get: { store.yearReport != nil && store.route == nil }, set: { if !$0 { store.closeYearReport() } })
  }
  @ViewBuilder private var yearCover: some View {
    if let y = store.yearReport {
      YearReportView(year: y) { store.closeYearReport() }.environment(store)
        .presentationBackground(.clear)
    }
  }

  private var layered: some View {
    tabs
    .overlay { TourLayer(inPicker: false).animation(Motion.smooth, value: store.tourStep) }
    .overlay(alignment: .top) { ToastView() }
    // 2.6: the same cover as the lock window, so nothing shows for a frame before that window is up
    .overlay { if AppLock.shared.blocking { Color(uiColor: .systemBackground).ignoresSafeArea() } }
    .overlay { if splashOn { LaunchSplashView { splashOn = false } } }
    // the 操作演示 starts on the wallet, ends its last step on the map, and goes back to the wallet when done
    .onChange(of: store.tourStep) { _, s in
      let t = s == "map" ? 2 : (s == nil || s == "add") ? 0 : tab
      if t != tab { dir = t >= tab ? 1 : -1; TabEnter.switched = true; tab = t }
    }
    // the picker was closed half way through the 操作演示: start again from the + button
    .onChange(of: store.route) { _, r in
      if r == nil, let s = store.tourStep, Store.pickerTourSteps.contains(s) { store.tourStep = "add" }
    }
  }

  private func appear() {
      // launch arguments used by the CI preview screenshots
      let d = UserDefaults.standard
      tab = d.integer(forKey: "atlasTab")
      switch d.string(forKey: "atlasRoute") {
      case "picker": store.route = .picker(store.active?.id)
      case "identity": if let i = store.active { store.route = .identity(i.id) }
      case "settings": tab = 3
      case "new": store.route = .newIdentity("email")
      default: break
      }
      if let demo = d.string(forKey: "atlasDemo") { Task { await runDemo(demo) } }
      // a fresh install starts empty and gets the tour (skippable); an update never shows it
      if store.firstRun && !d.bool(forKey: "atlas.tourDone") && !d.bool(forKey: "atlas.demoAsked") {
        d.set(true, forKey: "atlas.demoAsked")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { withAnimation(Motion.smooth) { store.startTour(firstRun: true) } }
      }
      if store.recovered {
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { store.show("数据文件读取出错，已恢复到上次能打开的版本") }
      }
      if !store.firstRun && !store.recovered {
        // 2.6: the one-time 应用锁 suggestion takes the place of the weekly 小提示 the time it shows
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { if !AppLock.shared.blocking && !AppLock.shared.maybeTip(store) && !YearReportInvite.maybe(store) { store.nudge() } }
      }
      DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { Task { await AppLock.shared.autoUnlock() } }
      Task { try? await Task.sleep(for: .seconds(4)); await store.backfillIcons() }
  }

  // Scripted walkthroughs used to record the promo clips in CI (-atlasDemo <name>).
  func go(_ t: Int) { dir = t >= tab ? 1 : -1; TabEnter.switched = true; tab = t }
  func wait(_ s: Double) async { try? await Task.sleep(for: .seconds(s)) }
  func swipe(_ id: String?) { withAnimation(.spring(duration: 0.55, bounce: 0)) { store.activeID = id } }
  @MainActor func runDemo(_ name: String) async {
    await wait(3.2)
    switch name {
    case "wallet":
      for id in store.deck.map(\.id).dropFirst() { swipe(id); await wait(1.5) }
      await wait(0.4); swipe(store.deck.first?.id)
    case "kind":
      withAnimation(Motion.smooth) { store.setKind("phone") }
      await wait(1.6)
      if store.deck.count > 1 { swipe(store.deck[1].id); await wait(1.5) }
      withAnimation(Motion.smooth) { store.setKind("email") }
    case "map":
      go(2); await wait(2.6)
      if let a = store.data.identities.first?.id { store.demoFocus = a; await wait(1.6) }
      if store.data.identities.count > 2 { store.demoFocus = store.data.identities[2].id; await wait(1.6) }
      store.demoFocus = "none"
    case "theme":
      ThemeFX.set("light", store: store); await wait(1.8)
      ThemeFX.set("dark", store: store); await wait(1.8)
      go(2); await wait(1.4)
      ThemeFX.set("light", store: store)
    case "tabs":
      go(1); await wait(1.4); go(2); await wait(2.2); go(0)
    case "picker":
      store.route = .picker(store.active?.id)
    default: break
    }
  }

  func sheet(_ r: Route) -> some View {
    SheetHost(route: r)
      .environment(store)
      .presentationDragIndicator(.visible)
      .presentationCornerRadius(34)
  }
}

struct SheetHost: View {
  @Environment(Store.self) var store
  let route: Route
  var body: some View {
    switch route {
    case .identity(let id): IdentityDetail(id: id)
    case .account(let id): AccountDetail(id: id)
    case .pwBatch(let ids): PwBatchSheet(ids: ids)
    case .newIdentity(let t): IdentityForm(existing: nil, type: t, defaultColor: COLORS[store.data.identities.count % COLORS.count])
    case .editIdentity(let id): IdentityForm(existing: store.identity(id), type: "email", defaultColor: COLORS[0])
    case .editAccount(let id): AccountFormHost(id: id)
    case .picker(let pre): PickerSheet(presetIdentity: pre)
    case .settings: SettingsSheet()
    case .newBound(let id): IdentityForm(existing: nil, type: "login", defaultColor: COLORS[0], presetVia: id)
    case .share: ShareSheet()
    }
  }
}

struct AccountFormHost: View {
  @Environment(Store.self) var store
  let id: String
  var body: some View {
    if let a = store.account(id) { AccountForm(existing: a) }
  }
}

struct ToastView: View {
  @Environment(Store.self) var store
  var body: some View {
    if let t = store.toast {
      HStack(spacing: 12) {
        Image(uiImage: UIImage(named: "LogoStar") ?? UIImage(systemName: "rectangle.stack.fill")!)
          .resizable().frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        VStack(alignment: .leading, spacing: 1) {
          Text("账号星图").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
          Text(t.text).font(.system(size: 15, weight: .semibold))
        }
        Spacer(minLength: 8)
        if let a = t.action {
          Button(a) { store.toastAction?(); withAnimation(Motion.snappy) { store.toast = nil } }.font(.system(size: 15, weight: .semibold))
        }
      }
      .padding(.horizontal, 14).padding(.vertical, 11)
      .surface(RoundedRectangle(cornerRadius: 24, style: .continuous), live: true)
      .bakedShadow(RoundedRectangle(cornerRadius: 24, style: .continuous), key: "toast", color: .black.opacity(0.25), radius: 20, y: 8)
      .padding(.horizontal, 14)
      .transition(.move(edge: .top).combined(with: .opacity))
      .id(t.id)
      .gesture(DragGesture().onEnded { v in if v.translation.height < -10 { withAnimation(Motion.snappy) { store.toast = nil } } })
      // 2.6: a tip (plain line, no button) does its thing when tapped
      .onTapGesture { if t.tap { store.toastAction?(); withAnimation(Motion.snappy) { store.toast = nil } } }
      .sensoryFeedback(.success, trigger: t.id)
    }
  }
}

// MARK: - Motion

extension View {
  /// On iOS 26 and later the system tab bar collapses into a small capsule when the user scrolls
  /// down a page and expands again when they scroll back up. Earlier iOS versions keep the normal bar.
  @ViewBuilder func hidesTabBarWhileScrolling() -> some View {
    if #unavailable(iOS 26.0) {
      self
    } else {
      self.tabBarMinimizeBehavior(.onScrollDown)
    }
  }
}

private struct SelectedTabKey: EnvironmentKey { static let defaultValue = 0 }
/// which way the last tab switch went: 1 = to a tab on the right, -1 = to the left
private struct TabDirKey: EnvironmentKey { static let defaultValue: CGFloat = 1 }
extension EnvironmentValues {
  var selectedTab: Int { get { self[SelectedTabKey.self] } set { self[SelectedTabKey.self] = newValue } }
  var tabDir: CGFloat { get { self[TabDirKey.self] } set { self[TabDirKey.self] = newValue } }
}

/// The page you switch to slides in a little from the side you came from and settles with a
/// critically-damped spring, like a navigation push but lighter. Hidden state is set while the
/// page is off screen, so it never flashes before animating.
///
/// `fade: true` (卡包 / 全部 App, 2.8.1): put on the page's scroll content only, inside its NavigationStack, which
/// holds no live Liquid Glass (see LiquidPanel / ChipChrome), so it can cross-fade on every iOS version: it comes
/// in from 0 opacity and 24 pt to the side in ~0.3 s while the tab bar fades the outgoing page out. Reduce Motion:
/// no slide and no fade, the page just appears as before.
struct TabEnter: ViewModifier {
  let index: Int, tab: Int, dir: CGFloat
  var fade = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var shown: Bool
  @State private var selected: Bool
  static let glass: Bool = { if #available(iOS 26.0, *) { return true } else { return false } }()
  /// set once the tab has been changed after launch. A page the TabView only builds when it is first chosen
  /// then starts hidden and comes in from onAppear, so the first visit to 全部 App animates too.
  static var switched = false
  init(index: Int, tab: Int, dir: CGFloat, fade: Bool = false) {
    self.index = index; self.tab = tab; self.dir = dir; self.fade = fade
    _shown = State(initialValue: index == tab && !(fade && Self.switched)); _selected = State(initialValue: index == tab)
  }
  private var opacity: Double {
    if shown { return 1 }
    // 减弱动态效果 keeps the cross-fade (Apple's own substitute for motion) and drops only the slide
    if fade || reduceMotion { return Self.glass && !fade ? 1 : 0 }
    // iOS 26: no fade around a whole page. Liquid Glass can't draw under a parent opacity below 1 — the
    // filter chips and toolbar buttons turned into white blobs for a few frames on every switch back.
    return Self.glass ? 1 : 0.35
  }
  func body(content: Content) -> some View {
    // Scoped animation: only the opacity/offset animate. The page's own layout (large title,
    // scroll insets) is never pulled into the spring, so the title doesn't slide around.
    content
      .animation(fade ? Motion.tabSwitch : Motion.tab) {
        $0.opacity(opacity).offset(x: shown || reduceMotion ? 0 : dir * (fade ? 24 : 28))
      }
      .onAppear { if !shown && index == tab { shown = true } }
      .onChange(of: tab) { old, t in
        selected = t == index
        if t == index { shown = true }
        else if old == index {
          // The tab bar cross-fades the outgoing page for a moment; dimming it right away showed
          // as a flicker. Re-arm the entrance only once it's fully off screen.
          DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
            guard !selected else { return }
            var tr = Transaction(); tr.disablesAnimations = true
            withTransaction(tr) { shown = false }
          }
        }
      }
  }
}
extension View {
  func tabEnter(_ index: Int, tab: Int, dir: CGFloat) -> some View { modifier(TabEnter(index: index, tab: tab, dir: dir)) }
  /// 卡包 / 全部 App: slide + cross-fade of the page's scroll content when its tab is chosen (TabEnter, fade: true)
  func tabContentEnter(_ index: Int) -> some View { modifier(TabContentEnter(index: index)) }
}
struct TabContentEnter: ViewModifier {
  let index: Int
  @Environment(\.selectedTab) private var tab
  @Environment(\.tabDir) private var dir
  func body(content: Content) -> some View { content.modifier(TabEnter(index: index, tab: tab, dir: dir, fade: true)) }
}

/// Theme switch, done outside SwiftUI so it can't stutter:
/// 1. A frozen bitmap of the window (drawHierarchy, afterScreenUpdates: false). snapshotView() was
///    cheaper but it's a live render-server replicant and flashed on the 关系图 page.
/// 2. It goes into an overlay window above the app, and in the same CA transaction the app windows'
///    interface style flips once (the store change runs with animations disabled; there's no
///    preferredColorScheme, so SwiftUI doesn't run a second implicit cross-fade).
/// 3. A circular hole opens in the overlay with a CAShapeLayer path animation. Path animations run
///    in the render server at the display's refresh rate (120 Hz on ProMotion), and because the
///    animation is committed in the same transaction as the re-rendered UI, the first revealed
///    pixels are already the new theme. The haptic fires from animationDidStart, i.e. on the frame
///    the circle starts moving.
@MainActor enum ThemeFX {
  static var origin: CGPoint? = nil
  static var overlay: UIWindow? = nil
  static func style(_ t: String) -> UIUserInterfaceStyle { t == "light" ? .light : t == "system" ? .unspecified : .dark }
  static func appWindows() -> [UIWindow] {
    UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows).filter { $0 !== overlay }
  }
  private static func commit(_ theme: String, store: Store, _ wins: [UIWindow]) {
    var tx = Transaction(); tx.disablesAnimations = true
    withTransaction(tx) { store.theme = theme }
    let st = style(theme)
    wins.forEach { if $0.overrideUserInterfaceStyle != st { $0.overrideUserInterfaceStyle = st } }
  }
  /// Entry point for user actions: snapshot BEFORE any state changes.
  static func set(_ theme: String, store: Store, from point: CGPoint? = nil) {
    guard store.theme != theme else { return }
    let wins = appWindows()
    let key = wins.first(where: \.isKeyWindow) ?? wins.first
    // A real bitmap of the window, not snapshotView(): that returns a render-server replicant, which on
    // the 关系图 page (CAShapeLayer threads + glass tiles) didn't hold the old frame — the overlay flashed
    // and showed the new theme straight away, so the circle had nothing to reveal. drawHierarchy is one
    // CPU render (a frame or so) but it is a frozen picture of exactly what was on screen.
    let snapOpt: UIView? = key.flatMap { w -> UIView? in
      let f = UIGraphicsImageRendererFormat(for: w.traitCollection); f.opaque = true
      var drew = false
      let img = UIGraphicsImageRenderer(bounds: w.bounds, format: f).image { _ in
        drew = w.drawHierarchy(in: w.bounds, afterScreenUpdates: false)
      }
      // 3.0.1: a failed draw leaves an all-black opaque picture; use the system snapshot instead of flashing black
      guard drew else { return nil }
      let v = UIImageView(image: img); v.contentMode = .scaleToFill
      return v
    } ?? key?.snapshotView(afterScreenUpdates: false)
    let haptic = UIImpactFeedbackGenerator(style: .light)
    haptic.prepare()
    guard let win = key, let scene = win.windowScene,
          let snap = snapOpt else {
      commit(theme, store: store, wins); haptic.impactOccurred(); return
    }
    // a reveal still on screen (a quick second tap): drop it, so this switch animates instead of snapping
    if let o = overlay { o.isHidden = true; o.subviews.forEach { $0.removeFromSuperview() }; overlay = nil }
    let b = scene.screen.bounds
    let ov = UIWindow(windowScene: scene)
    ov.frame = b; ov.windowLevel = .statusBar + 1; ov.isUserInteractionEnabled = false
    ov.backgroundColor = .clear
    let holder = UIView(frame: b)
    holder.isUserInteractionEnabled = false
    snap.frame = b
    holder.addSubview(snap)
    ov.addSubview(holder)

    let c = point ?? origin ?? CGPoint(x: b.maxX - 40, y: b.minY + 70)
    let r = hypot(max(c.x, b.width - c.x), max(c.y, b.height - c.y)) + 4
    func hole(_ rad: CGFloat) -> CGPath {
      let p = UIBezierPath(rect: b)
      p.append(UIBezierPath(arcCenter: c, radius: rad, startAngle: 0, endAngle: .pi * 2, clockwise: true))
      return p.cgPath
    }
    let mask = CAShapeLayer(); mask.fillRule = .evenOdd; mask.frame = b
    holder.layer.mask = mask

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    mask.path = hole(r)
    ov.isHidden = false; overlay = ov
    commit(theme, store: store, wins)

    let d = RevealDelegate()
    d.started = { haptic.impactOccurred() }
    d.finished = { ov.isHidden = true; ov.subviews.forEach { $0.removeFromSuperview() }; if overlay === ov { overlay = nil } }
    if UIAccessibility.isReduceMotionEnabled {
      // 减弱动态效果: the old theme cross-fades away in place, no expanding circle
      holder.layer.mask = nil
      let a = CABasicAnimation(keyPath: "opacity")
      a.fromValue = 1; a.toValue = 0; a.duration = 0.35
      a.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
      a.fillMode = .forwards; a.isRemovedOnCompletion = false
      a.delegate = d
      holder.layer.add(a, forKey: "reveal")
    } else {
      let a = CABasicAnimation(keyPath: "path")
      a.fromValue = hole(0.5); a.toValue = hole(r)
      a.duration = 0.52
      a.timingFunction = CAMediaTimingFunction(controlPoints: 0.32, 0.72, 0, 1)   // fast out, long settle
      a.fillMode = .backwards
      a.delegate = d
      mask.add(a, forKey: "reveal")
    }
    CATransaction.commit()
  }
  /// Keeps windows in sync with the stored theme (launch, external changes). No-op when equal.
  static func apply(_ theme: String) {
    let st = style(theme)
    appWindows().forEach { if $0.overrideUserInterfaceStyle != st { $0.overrideUserInterfaceStyle = st } }
    // the app's own window under everything: the page colour (Glow's base), never the default black.
    // 3.0.1: only that window. 3.0 painted every window in the scene, and that includes the system's full-screen
    // text-effects / keyboard windows that sit above the app and must stay clear: after a theme switch the whole
    // screen went black (深色) or grey (浅色).
    appWindows().filter(isPageWindow).forEach { if $0.backgroundColor != pageColor { $0.backgroundColor = pageColor } }
  }
  private static func isPageWindow(_ w: UIWindow) -> Bool {
    let n = NSStringFromClass(type(of: w))
    return w.windowLevel == .normal && w.rootViewController != nil && !n.contains("TextEffects") && !n.contains("Keyboard") && !n.contains("Remote")
  }
  /// the plain page colour (Glow's base): black in dark, #f2f2f7 in light
  static let pageColor = UIColor { $0.userInterfaceStyle == .dark ? .black : UIColor(red: 0xf2 / 255, green: 0xf2 / 255, blue: 0xf7 / 255, alpha: 1) }
}

final class RevealDelegate: NSObject, CAAnimationDelegate {
  var started: (() -> Void)?
  var finished: (() -> Void)?
  func animationDidStart(_ anim: CAAnimation) { started?(); started = nil }
  func animationDidStop(_ anim: CAAnimation, finished flag: Bool) { finished?(); finished = nil }
}

/// Records where a control sits on screen, so the theme reveal starts from it.
struct ThemeOrigin: View {
  var body: some View {
    GeometryReader { g in
      Color.clear.preference(key: OriginKey.self, value: CGPoint(x: g.frame(in: .global).midX, y: g.frame(in: .global).midY))
    }
    .onPreferenceChange(OriginKey.self) { p in Task { @MainActor in ThemeFX.origin = p } }
  }
}
struct OriginKey: PreferenceKey {
  static var defaultValue: CGPoint = .zero
  static func reduce(value: inout CGPoint, nextValue: () -> CGPoint) { value = nextValue() }
}
