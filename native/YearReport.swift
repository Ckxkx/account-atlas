import SwiftUI
import UIKit

// MARK: - 星图年报 (docs/year-report.md)
// What the year looked like in the user's own data, as a full-screen story: tap the right side / swipe left for
// the next page, the left side / swipe right to go back; the last page shares a summary image. Mirrors
// YearReportModel.kt / yearReport() in app.js (same rules, same numbers, same 年度关键词). Sample data never
// counts, nothing leaves the device, identities show their label or masked value (隐藏用户名 respected).

struct YRIdentity: Hashable { let id: String; let yearCount: Int; let total: Int }
struct YRCat: Hashable { let name: String; let count: Int }
struct YRDay { let date: Date; let count: Int; let names: [String] }

struct YearReport {
  let year: Int
  let added: Int
  let total: Int
  let identitiesUsed: Int
  let firstEver: Account?
  let daysTogether: Int
  let firstOfYear: Account?
  let lastOfYear: Account?
  let topIdentities: [YRIdentity]
  let months: [Int]
  let busiestMonth: Int?
  let busiestDay: YRDay?
  let streak: Int
  let lateNight: Account?
  let cats: [YRCat]
  let keyword: String
  let keywordLine: String
  let heavy: YRIdentity?
  var empty: Bool { total == 0 }

  static func defaultYear(_ today: Date = Date()) -> Int {
    let c = Calendar.current.dateComponents([.year, .month], from: today)
    return c.month == 1 ? c.year! - 1 : c.year!
  }
  static func inSeason(_ today: Date = Date()) -> Bool {
    let m = Calendar.current.component(.month, from: today)
    return m == 12 || m == 1
  }

  static let keywords: [String: (String, String)] = [
    "社交": ("社交恒星", "朋友在哪，你的账号就亮在哪"),
    "购物": ("剁手星云", "购物车是你的第二故乡"),
    "支付金融": ("理财星座", "每一笔都记得清清楚楚"),
    "开发": ("代码行星", "commit 之外，账号也井井有条"),
    "AI": ("AI 探路者", "新模型一出，你总是第一批"),
    "娱乐": ("追剧星球", "片单比账号还长"),
    "游戏": ("游戏宇宙", "每个区服都有你的名字"),
    "出行": ("漫游彗星", "车票机票酒店，一路都在"),
    "生活": ("生活家", "吃喝玩乐，一个不落"),
    "工具": ("效率卫星", "好用的工具，你都收着"),
    "加密": ("链上旅人", "钱包和交易所都有你的足迹"),
  ]

  static func keyword(_ cats: [YRCat], added: Int) -> (String, String) {
    let many = ("多面星图", "哪一类都有一点，哪一类都不偏")
    if added == 0 { return ("安静的一年", "星图没怎么变，也是一种从容") }
    guard let top = cats.first else { return many }
    if cats.count >= 3 && top.count == cats[1].count { return many }
    if top.name == "其他" { return many }
    return keywords[top.name] ?? ("\(top.name)星人", "这一年，「\(top.name)」最常出现在你的星图里")
  }

  static func build(_ d: AtlasData, year: Int, today: Date = Date(), catOrder: [String] = DEFAULT_CATS) -> YearReport {
    let cal = Calendar.current
    let accs = d.accounts.filter { $0.demo != true }
    let ids = d.identities.filter { !$0.isDemo }
    func date(_ a: Account) -> Date { Date(timeIntervalSince1970: a.createdAt / 1000) }
    func day(_ a: Account) -> Date { cal.startOfDay(for: date(a)) }
    let inYear = accs.filter { cal.component(.year, from: date($0)) == year }.sorted { $0.createdAt < $1.createdAt }
    let todayStart = cal.startOfDay(for: today)
    let end = cal.component(.year, from: today) > year ? cal.date(from: DateComponents(year: year, month: 12, day: 31))! : todayStart
    let firstEver = accs.min { $0.createdAt < $1.createdAt }
    let together = firstEver.map { max(0, cal.dateComponents([.day], from: day($0), to: end).day ?? 0) } ?? 0

    let known = Set(ids.map(\.id))
    let order = Dictionary(uniqueKeysWithValues: ids.enumerated().map { ($1.id, $0) })
    let ranked = ids.map { i in YRIdentity(id: i.id, yearCount: inYear.filter { $0.identityIds.contains(i.id) }.count, total: accs.filter { $0.identityIds.contains(i.id) }.count) }
      .filter { $0.total > 0 }
      .sorted { a, b in
        if a.yearCount != b.yearCount { return a.yearCount > b.yearCount }
        if a.total != b.total { return a.total > b.total }
        return (order[a.id] ?? 0) < (order[b.id] ?? 0)
      }
    let used = Set(inYear.flatMap(\.identityIds).filter { known.contains($0) }).count

    var months = Array(repeating: 0, count: 12)
    for a in inYear { months[cal.component(.month, from: date(a)) - 1] += 1 }
    let mx = months.max() ?? 0
    let bm: Int? = mx > 0 ? (months.firstIndex(of: mx)! + 1) : nil

    let byDay = Dictionary(grouping: inYear, by: { day($0) })
    let bdE = byDay.sorted { a, b in a.value.count != b.value.count ? a.value.count > b.value.count : a.key < b.key }.first
    let bd = bdE.map { YRDay(date: $0.key, count: $0.value.count, names: Array($0.value.map(\.name).prefix(3))) }

    var best = 0, run = 0
    var prev: Date? = nil
    for k in byDay.keys.sorted() {
      if let p = prev, cal.date(byAdding: .day, value: 1, to: p) == k { run += 1 } else { run = 1 }
      best = max(best, run); prev = k
    }

    func lateKey(_ a: Account) -> Int { let c = cal.dateComponents([.hour, .minute], from: date(a)); return ((c.hour! + 2) % 24) * 60 + c.minute! }
    let late = inYear.filter { let h = cal.component(.hour, from: date($0)); return h >= 22 || h < 5 }.max { lateKey($0) < lateKey($1) }

    let cats = Dictionary(grouping: inYear, by: \.category).map { YRCat(name: $0.key, count: $0.value.count) }
      .sorted { a, b in a.count != b.count ? a.count > b.count : (catOrder.firstIndex(of: a.name) ?? .max) < (catOrder.firstIndex(of: b.name) ?? .max) }
    let (kw, line) = keyword(cats, added: inYear.count)
    let heavy = ranked.max { $0.total < $1.total }.flatMap { $0.total >= 8 ? $0 : nil }

    return YearReport(year: year, added: inYear.count, total: accs.count, identitiesUsed: used, firstEver: firstEver, daysTogether: together,
                      firstOfYear: inYear.first, lastOfYear: inYear.last, topIdentities: Array(ranked.prefix(5)), months: months, busiestMonth: bm,
                      busiestDay: bd, streak: best, lateNight: late, cats: cats, keyword: kw, keywordLine: line, heavy: heavy)
  }
}

enum YearReportInvite {
  /// Dec / Jan, once per report year, with ≥ 3 real accounts: a toast offering the report (instead of the weekly 小提示)
  @MainActor static func maybe(_ store: Store) -> Bool {
    guard YearReport.inSeason(), !store.sandbox else { return false }
    let y = YearReport.defaultYear(), key = "atlas.year.invited.\(y)", d = UserDefaults.standard
    guard !d.bool(forKey: key), store.realData.accounts.filter({ $0.demo != true }).count >= 3 else { return false }
    d.set(true, forKey: key)
    store.show("你的 \(y) 星图年报生成好了", action: "去看看") { [weak store] in store?.openYearReport(y) }
    return true
  }
}

// MARK: - the story

private func ymd(_ a: Account) -> String {
  let c = Calendar.current.dateComponents([.year, .month, .day], from: Date(timeIntervalSince1970: a.createdAt / 1000))
  return "\(c.year!).\(c.month!).\(c.day!)"
}
private func md(_ d: Date) -> String { let c = Calendar.current.dateComponents([.month, .day], from: d); return "\(c.month!) 月 \(c.day!) 日" }
private func hm(_ a: Account) -> String {
  let c = Calendar.current.dateComponents([.hour, .minute], from: Date(timeIntervalSince1970: a.createdAt / 1000))
  return String(format: "%d:%02d", c.hour!, c.minute!)
}

enum YRPage: Hashable { case cover, empty, year, timeline, identities, months, small, keyword, health, summary }

struct YearReportView: View {
  @EnvironmentObject var store: Store
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  let year: Int
  let close: () -> Void
  @State private var at = 0
  @State private var dir: CGFloat = 1
  /// the report fades and settles in over the app, and fades back out before the cover goes (no slide up / down)
  @State private var appeared = false
  @State private var report: YearReport? = nil

  var body: some View {
    let r = report ?? YearReport.build(store.realData, year: year, catOrder: store.index.allCategories)
    let pages = Self.pages(r, store: store)
    let k = min(at, pages.count - 1)
    ZStack {
      Color.black.ignoresSafeArea()
      // the page background cross-fades a little slower than the words, so two pages never cut against each other
      YRPageBackground(page: pages[k], seed: k * 31 + r.year).id("bg\(k)")
        .transition(.opacity.animation(reduceMotion ? nil : .easeInOut(duration: 0.5)))
      YRPageView(page: pages[k], r: r, index: k, dir: dir).id(k)
        .transition(reduceMotion ? .opacity : .asymmetric(
          insertion: .opacity.animation(.easeOut(duration: 0.2)),
          removal: .opacity.combined(with: .offset(x: -28 * dir)).combined(with: .scale(scale: 0.97)).animation(.easeIn(duration: 0.22))))
      tapLayer(pages.count)
      chrome(k, pages.count, r)
    }
    .opacity(appeared ? 1 : 0)
    .scaleEffect(appeared || reduceMotion ? 1 : 1.04)
    // 3.0.1: not preferredColorScheme, which reaches up to the app's window and fought the 深色/浅色 switch
    .environment(\.colorScheme, .dark)
    .onAppear {
      if report == nil { report = YearReport.build(store.realData, year: year, catOrder: store.index.allCategories) }
      withAnimation(reduceMotion ? .easeOut(duration: 0.2) : .springC(duration: 0.45, bounce: 0)) { appeared = true }
    }
    .hapticC(.selection, trigger: at)
  }

  static func pages(_ r: YearReport, store: Store) -> [YRPage] {
    if r.empty { return [.cover, .empty] }
    var p: [YRPage] = [.cover, .year]
    if r.firstEver != nil { p.append(.timeline) }
    if !r.topIdentities.isEmpty { p.append(.identities) }
    if r.added > 0 { p.append(.months) }
    if r.streak >= 2 || r.lateNight != nil { p.append(.small) }
    if r.added > 0 { p.append(.keyword) }
    if let h = r.heavy, store.identity(h.id) != nil { p.append(.health) }
    p.append(.summary)
    return p
  }

  func go(_ d: Int, _ n: Int) {
    let to = max(0, min(n - 1, at + d))
    guard to != at else { return }
    dir = to > at ? 1 : -1
    withAnimation(reduceMotion ? .easeInOut(duration: 0.25) : .easeInOut(duration: 0.3)) { at = to }
  }

  func leave() {
    withAnimation(.easeIn(duration: 0.22)) { appeared = false }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.22) { close() }
  }

  func tapLayer(_ n: Int) -> some View {
    GeometryReader { g in
      Color.clear.contentShape(Rectangle())
        .onTapGesture(coordinateSpace: .local) { p in go(p.x > g.size.width * 0.33 ? 1 : -1, n) }
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
          if abs(v.translation.width) > 60 && abs(v.translation.width) > abs(v.translation.height) { go(v.translation.width < 0 ? 1 : -1, n) }
          else if v.translation.height > 120 { leave() }
        })
    }
  }

  func chrome(_ k: Int, _ n: Int, _ r: YearReport) -> some View {
    VStack(spacing: 0) {
      HStack(spacing: 4) {
        ForEach(0..<n, id: \.self) { i in
          Capsule().fill(Color.white.opacity(i <= k ? 0.92 : 0.25)).frame(height: 3)
            .animation(.easeOut(duration: 0.3), value: k)
        }
      }
      HStack(spacing: 8) {
        Image(uiImage: UIImage(named: "LogoStar") ?? UIImage(systemName: "sparkles")!)
          .resizable().frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        Text("星图年报").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
        Text("\(String(year))").font(.system(size: 14, weight: .bold)).foregroundStyle(Color(hex: "#ffd60a"))
        Spacer()
        Button(action: leave) {
          Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
            .frame(width: 34, height: 34).background(Color.white.opacity(0.16), in: Circle())
        }.accessibilityLabel("关闭")
      }.padding(.top, 10)
      Spacer()
      HStack {
        Text("\(k + 1) / \(n)").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6))
        Spacer()
        if k == n - 1 { YRShareButton(r: r) }
        else {
          Button { go(1, n) } label: {
            HStack(spacing: 6) {
              Text(k == 0 ? "开始" : "下一页").font(.system(size: 15, weight: .bold))
              Image(systemName: "arrow.right").font(.system(size: 13, weight: .bold))
            }
            .foregroundStyle(.black).padding(.horizontal, 18).padding(.vertical, 10).background(.white, in: Capsule())
          }
        }
      }.padding(.bottom, 8)
    }
    .padding(.horizontal, 16).padding(.top, 6)
  }
}

private struct YRPageView: View {
  @EnvironmentObject var store: Store
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  let page: YRPage
  let r: YearReport
  let index: Int
  var dir: CGFloat = 1
  @State private var shown = false


  var body: some View {
    GeometryReader { g in
      // content sits a little above the middle of the space between the top bar and the buttons: no page is
      // a short block stuck to the top with half the screen empty under it. Short screens scale the page down.
      let avail = g.size.height - 70 - 84
      let sc = min(1, max(0.78, avail / 640))
      VStack(alignment: .leading, spacing: 0) {
        Spacer(minLength: 0)
        VStack(alignment: .leading, spacing: 0) { content }
          .frame(maxWidth: .infinity, alignment: .leading)
          .scaleEffect(sc, anchor: .leading)
        Spacer(minLength: 0)
        Spacer(minLength: 0).frame(maxHeight: max(0, avail * 0.16))
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .padding(.horizontal, 28).padding(.top, 70).padding(.bottom, 84)
    }
    .onAppear { if reduceMotion { shown = true } else { withAnimation(.easeOut(duration: 0.6).delay(0.08)) { shown = true } } }
  }

  func rise<V: View>(_ step: Int, @ViewBuilder _ v: () -> V) -> some View {
    v().opacity(shown ? 1 : 0).offset(x: shown ? 0 : 22 * dir, y: shown ? 0 : 14)
      .animation(reduceMotion ? nil : .springC(duration: 0.55, bounce: 0.08).delay(0.08 + Double(step) * 0.07), value: shown)
  }

  @ViewBuilder var content: some View {
    switch page {
    case .cover: cover
    case .empty:
      rise(0) { YRHeadline("星图还空着") }
      rise(1) { YRBody("添加第一个邮箱或手机号，再记下它注册过的 App，明年这里就有你的故事了。") }
    case .year: yearPage
    case .timeline: timeline
    case .identities: identities
    case .months: months
    case .small: small
    case .keyword: keyword
    case .health: health
    case .summary:
      rise(0) { YRKicker("我的 \(String(r.year))") }
      rise(1) { YRSummaryCard(r: r).frame(maxWidth: .infinity).padding(.top, 10) }
      rise(2) { Text("点右下角分享这张卡片").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.6)).frame(maxWidth: .infinity).padding(.top, 14) }
    }
  }

  @ViewBuilder var cover: some View {
    rise(0) { Text("回顾我的").font(.system(size: 40, weight: .black)).foregroundStyle(.white) }
    rise(1) { YRSticker(text: String(r.year), size: 104).rotationEffect(.degrees(-4)) }
    rise(2) { Text("账号星图").font(.system(size: 40, weight: .black)).foregroundStyle(.white) }
    rise(3) { YRBody("这一年你在哪些地方留下了账号，用了哪些身份，都在这几页里。只用这台设备上的数据，不上传。").padding(.top, 8) }
  }

  @ViewBuilder var yearPage: some View {
    rise(0) { YRKicker("这一年") }
    rise(1) { YRHeadline("你在星图里\n新点亮了") }
    rise(2) { YRBig(n: "\(r.added)", unit: "个网站与 App") }
    rise(3) {
      YRBody(r.added == 0 ? "今年没有新账号，星图稳稳当当。现在一共记着 \(r.total) 个。"
             : "它们挂在 \(r.identitiesUsed) 个身份下面。到现在，你的星图一共有 \(r.total) 颗星。").padding(.top, 18)
    }
  }

  var timelineItems: [(String, String, String?)] {
    var out: [(String, String, String?)] = []
    guard let f = r.firstEver else { return out }
    out.append((ymd(f), "你记下了第一个账号「\(f.name)」", "至今已经 \(r.daysTogether) 天"))
    if let a = r.firstOfYear, a.id != f.id { out.append((ymd(a), "\(String(r.year)) 年的第一颗星：「\(a.name)」", nil)) }
    if let a = r.lastOfYear, a.id != r.firstOfYear?.id, a.id != f.id { out.append((ymd(a), "最近一次，你添加了「\(a.name)」", nil)) }
    return out
  }

  @ViewBuilder var timeline: some View {
    rise(0) { YRHeadline("你和星图的\n时间线") }
    let items = timelineItems
    VStack(alignment: .leading, spacing: 0) {
      ForEach(Array(items.enumerated()), id: \.offset) { k, it in
        rise(k + 1) { YRTimelineRow(date: it.0, text: it.1, sub: it.2, last: k == items.count - 1) }
      }
    }.padding(.top, 28)
  }

  @ViewBuilder var identities: some View {
    rise(0) { YRKicker("年度主力身份") }
    rise(1) { YRHeadline(r.added > 0 ? "这一年\n最常出场的是它" : "撑起星图的\n是它") }
    if let top = r.topIdentities.first, let i = store.identity(top.id) {
      rise(2) { YRTopIdentity(i: i, x: top).padding(.top, 22) }
    }
    VStack(spacing: 0) {
      ForEach(Array(r.topIdentities.dropFirst().enumerated()), id: \.offset) { k, x in
        if let i = store.identity(x.id) { rise(k + 3) { YRRankRow(n: k + 2, i: i, x: x) } }
      }
    }.padding(.top, 14)
  }

  @ViewBuilder var months: some View {
    rise(0) { YRKicker("最忙的时候") }
    rise(1) { YRHeadline("\(r.busiestMonth ?? 1) 月\n你最勤快") }
    rise(2) { YRMonthBars(months: r.months, best: r.busiestMonth ?? 0, shown: shown).padding(.top, 24) }
    if let d = r.busiestDay, d.count >= 2 {
      rise(4) { YRBody("\(md(d.date))那天，你一口气加了 \(d.count) 个：" + d.names.joined(separator: "、") + (d.count > d.names.count ? " 等" : "")).padding(.top, 24) }
    }
  }

  @ViewBuilder var small: some View {
    rise(0) { YRKicker("一些小事") }
    if let a = r.lateNight {
      rise(1) { YRHeadline("最晚的一次\n是 \(hm(a))") }
      rise(2) { YRBody("\(md(Date(timeIntervalSince1970: a.createdAt / 1000)))深夜，你还在记「\(a.name)」。早点睡呀。") }
      Color.clear.frame(height: 30)
    }
    if r.streak >= 2 {
      rise(3) { YRBig(n: "\(r.streak)", unit: "天连续添加") }
      rise(4) { YRBody("这是你今年最长的一段连续记录。") }
    }
  }

  @ViewBuilder var keyword: some View {
    rise(0) { YRKicker("年度关键词") }
    rise(1) {
      Text(r.keyword).font(.system(size: 48, weight: .black)).foregroundStyle(.white)
        .padding(.horizontal, 16).padding(.vertical, 6)
        .background(Color.black.opacity(0.82), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .rotationEffect(.degrees(-3)).padding(.vertical, 6)
    }
    rise(2) { YRBody(r.keywordLine) }
    VStack(spacing: 10) {
      ForEach(Array(r.cats.prefix(5).enumerated()), id: \.offset) { k, c in rise(k + 3) { YRCatBar(c: c, total: r.added) } }
    }.padding(.top, 28)
  }

  @ViewBuilder var health: some View {
    if let h = r.heavy, let i = store.identity(h.id) {
      rise(0) { YRKicker("星图体检") }
      rise(1) { YRHeadline("\(h.total) 个 App\n都靠这一个\(i.kindName)") }
      rise(2) { YRBody("「\(store.title(i))」是你的顶梁柱。记得给它开两步验证，换手机号或者忘记密码时，这一串都会受影响。") }
      rise(3) { YRBody(AppLock.shared.enabled ? "应用锁开着，做得好。" : "小建议：我的 › 应用锁，给星图本身也上把锁。").padding(.top, 20) }
    }
  }
}

/// The page's gradient and star field, its own view so it can cross-fade on its own timing
private struct YRPageBackground: View {
  let page: YRPage
  let seed: Int
  var colors: (String, String) {
    switch page {
    case .cover: return ("#07071c", "#2d1260")
    case .empty: return ("#0b1a3a", "#1f1b78")
    case .year: return ("#0a3cff", "#3b1fb8")
    case .timeline: return ("#1a1060", "#b0306a")
    case .identities: return ("#1c0a2e", "#a8401c")
    case .months: return ("#002b3d", "#008f88")
    case .small: return ("#05051a", "#232070")
    case .keyword: return ("#ff7a00", "#e0245e")
    case .health: return ("#062a20", "#138a4a")
    case .summary: return ("#0c0c14", "#2a1a4a")
    }
  }
  var body: some View {
    ZStack {
      LinearGradient(colors: [Color(hex: colors.0), Color(hex: colors.1)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
      YRStars(seed: seed)
    }
  }
}

// MARK: - building blocks

private struct YRKicker: View { let s: String; init(_ s: String) { self.s = s }
  var body: some View { Text(s).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.72)).padding(.bottom, 8) } }
private struct YRHeadline: View { let s: String; init(_ s: String) { self.s = s }
  var body: some View { Text(s).font(.system(size: 38, weight: .black)).foregroundStyle(.white).lineSpacing(4).fixedSize(horizontal: false, vertical: true) } }
private struct YRBody: View { let s: String; init(_ s: String) { self.s = s }
  var body: some View { Text(s).font(.system(size: 17, weight: .medium)).foregroundStyle(.white.opacity(0.86)).lineSpacing(6).padding(.top, 10).fixedSize(horizontal: false, vertical: true) } }

/// Big numerals with a thick ink outline and a hard offset shadow, like a sticker on the night sky.
struct YRSticker: View {
  let text: String
  let size: CGFloat
  var body: some View {
    let ink = Color(hex: "#241046")
    let t = Text(text).font(.system(size: size, weight: .black, design: .rounded))
    let w = size * 0.07
    ZStack {
      ZStack { ForEach(0..<8, id: \.self) { k in t.foregroundStyle(ink).offset(x: w * cos(Double(k) * .pi / 4), y: w * sin(Double(k) * .pi / 4)) } }
        .offset(x: size * 0.05, y: size * 0.07)
      ForEach(0..<8, id: \.self) { k in t.foregroundStyle(ink).offset(x: w * cos(Double(k) * .pi / 4), y: w * sin(Double(k) * .pi / 4)) }
      t.foregroundStyle(Color(hex: "#ffd60a"))
    }
  }
}

private struct YRBig: View {
  let n: String; let unit: String
  var body: some View {
    HStack(alignment: .lastTextBaseline, spacing: 10) {
      YRSticker(text: n, size: 96)
      Text(unit).font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
    }.padding(.top, 14)
  }
}

private struct YRTimelineRow: View {
  let date: String; let text: String; let sub: String?; let last: Bool
  var body: some View {
    HStack(alignment: .top, spacing: 16) {
      VStack(spacing: 0) {
        Circle().fill(Color(hex: "#ffb3d9")).frame(width: 12, height: 12).padding(.top, 8)
        if !last { Rectangle().fill(Color.white.opacity(0.28)).frame(width: 2).frame(maxHeight: .infinity) }
      }
      VStack(alignment: .leading, spacing: 4) {
        Text(date).font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(Color(hex: "#ffb3d9"))
        Text(text).font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
        if let s = sub { Text(s).font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(0.7)) }
      }.padding(.bottom, last ? 0 : 22)
    }.fixedSize(horizontal: false, vertical: true)
  }
}

private struct YRMiniCard: View {
  let i: Identity; let w: CGFloat; let h: CGFloat
  var body: some View {
    IdentityGlyph(identity: i, size: h * 0.42).foregroundStyle(.white).frame(width: w, height: h)
      .background(skinGradient(cardTint(i)), in: CardShape(sim: i.isPhone))
  }
}

private struct YRTopIdentity: View {
  @EnvironmentObject var store: Store
  let i: Identity; let x: YRIdentity
  var body: some View {
    HStack(spacing: 16) {
      YRMiniCard(i: i, w: 92, h: 60).rotationEffect(.degrees(-6))
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 8) {
          Text("#1").font(.system(size: 26, weight: .black, design: .rounded)).foregroundStyle(Color(hex: "#ffd60a"))
          Text(i.kindName).font(.system(size: 12, weight: .bold)).foregroundStyle(.black)
            .padding(.horizontal, 6).padding(.vertical, 1).background(Color(hex: "#ffd60a"), in: RoundedRectangle(cornerRadius: 6))
        }
        Text(store.title(i)).font(.system(size: 20, weight: .bold)).foregroundStyle(.white).lineLimit(1)
        Text(x.yearCount > 0 ? "今年 +\(x.yearCount) · 一共 \(x.total) 个 App" : "一共 \(x.total) 个 App")
          .font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.72))
      }
      Spacer(minLength: 0)
    }
    .padding(16)
    .background(Color.white.opacity(0.1), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).stroke(Color.white.opacity(0.18), lineWidth: 1))
  }
}

private struct YRRankRow: View {
  @EnvironmentObject var store: Store
  let n: Int; let i: Identity; let x: YRIdentity
  var body: some View {
    HStack(spacing: 10) {
      Text("#\(n)").font(.system(size: 18, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.55)).frame(width: 40, alignment: .leading)
      YRMiniCard(i: i, w: 34, h: 22)
      Text(store.title(i)).font(.system(size: 16, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
      Spacer()
      Text(x.yearCount > 0 ? "+\(x.yearCount)" : "\(x.total)").font(.system(size: 15, weight: .bold)).foregroundStyle(.white.opacity(0.85))
    }.padding(.vertical, 7).padding(.horizontal, 4)
  }
}

private struct YRMonthBars: View {
  let months: [Int]; let best: Int; let shown: Bool
  var body: some View {
    let mx = max(1, months.max() ?? 1)
    HStack(alignment: .bottom, spacing: 5) {
      ForEach(0..<12, id: \.self) { k in
        let v = months[k], hi = k + 1 == best
        VStack(spacing: 4) {
          if v > 0 && hi { Text("\(v)").font(.system(size: 12, weight: .bold)).foregroundStyle(Color(hex: "#ffd60a")) }
          RoundedRectangle(cornerRadius: 5, style: .continuous)
            .fill(hi ? Color(hex: "#ffd60a") : Color.white.opacity(v > 0 ? 0.55 : 0.18))
            .frame(height: 6 + (shown ? 130 * CGFloat(v) / CGFloat(mx) : 0))
            .animation(.springC(duration: 0.8, bounce: 0.15).delay(0.3 + Double(k) * 0.04), value: shown)
          Text("\(k + 1)").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.6))
        }.frame(maxWidth: .infinity)
      }
    }.frame(height: 170, alignment: .bottom)
  }
}

private struct YRCatBar: View {
  let c: YRCat; let total: Int
  var body: some View {
    let f = Double(c.count) / Double(max(1, total))
    VStack(alignment: .leading, spacing: 5) {
      HStack {
        Text(c.name).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
        Spacer()
        Text("\(c.count) 个 · \(Int(f * 100))%").font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.8))
      }
      GeometryReader { g in
        ZStack(alignment: .leading) {
          Capsule().fill(Color.white.opacity(0.2))
          Capsule().fill(Color.white).frame(width: g.size.width * max(0.03, min(1, f)))
        }
      }.frame(height: 8)
    }
  }
}

/// A slowly twinkling star field, the same stars for the same page.
private struct YRStars: View {
  let seed: Int
  @Environment(\.accessibilityReduceMotion) var reduceMotion
  var body: some View {
    TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { tl in
      Canvas { ctx, size in
        var g = SplitMix(seed: UInt64(seed))
        let t = tl.date.timeIntervalSinceReferenceDate
        for _ in 0..<70 {
          let x = g.next() * size.width, y = g.next() * size.height, r = 0.5 + g.next() * 1.6, ph = g.next() * 6.28
          let a = reduceMotion ? 0.6 : 0.35 + 0.45 * (0.5 + 0.5 * sin(t + ph))
          ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(a)))
        }
      }
    }
    .ignoresSafeArea().allowsHitTesting(false)
  }
}

struct SplitMix {
  var s: UInt64
  init(seed: UInt64) { s = seed &+ 0x9E3779B97F4A7C15 }
  mutating func next() -> Double {
    s = s &+ 0x9E3779B97F4A7C15
    var z = s
    z = (z ^ (z >> 30)) &* 0xBF58476D1CE4E5B9
    z = (z ^ (z >> 27)) &* 0x94D049BB133111EB
    z = z ^ (z >> 31)
    return Double(z >> 11) / Double(1 << 53)
  }
}

/// The summary image: fixed width, plain fills, so it renders the same off screen (ImageRenderer).
struct YRSummaryCard: View {
  @EnvironmentObject var store: Store
  let r: YearReport
  /// on screen rounded; the exported image is full bleed and opaque, so no white corners once shared
  var rounded = true
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 8) {
        Image(uiImage: UIImage(named: "LogoStar") ?? UIImage(systemName: "sparkles")!)
          .resizable().frame(width: 30, height: 30).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        Text("星图年报").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
        Spacer()
        Text(String(r.year)).font(.system(size: 16, weight: .black, design: .rounded)).foregroundStyle(Color(hex: "#ffd60a"))
      }
      Text("年度关键词").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.75)).padding(.top, 18)
      Text(r.keyword).font(.system(size: 34, weight: .black)).foregroundStyle(.white)
      HStack(spacing: 8) {
        stat("\(r.added)", "今年新增"); stat("\(r.total)", "星图总数"); stat("\(r.daysTogether)", "相伴天数")
      }.padding(.top, 16)
      lines.padding(.top, 14)
      icons.padding(.top, 14)
      Text("账号星图 · huichen.dev/account-atlas").font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.7)).padding(.top, 16)
    }
    .padding(22)
    .frame(width: 320)
    .background { bg }
    .clipShape(RoundedRectangle(cornerRadius: rounded ? 28 : 0, style: .continuous))
  }

  var bg: some View {
    ZStack {
      LinearGradient(colors: [Color(hex: "#2a1260"), Color(hex: "#c0306a"), Color(hex: "#ff8a00")], startPoint: .top, endPoint: .bottom)
      Canvas { ctx, size in
        var g = SplitMix(seed: UInt64(r.year))
        for _ in 0..<40 {
          let x = g.next() * size.width, y = g.next() * size.height * 0.6, rr = 0.6 + g.next() * 1.6, a = 0.25 + g.next() * 0.5
          ctx.fill(Path(ellipseIn: CGRect(x: x - rr, y: y - rr, width: rr * 2, height: rr * 2)), with: .color(.white.opacity(a)))
        }
      }
    }
  }

  @ViewBuilder var lines: some View {
    VStack(alignment: .leading, spacing: 4) {
      if let x = r.topIdentities.first, let i = store.identity(x.id) { line("主力身份 · \(i.kindName) \(store.title(i))") }
      if let m = r.busiestMonth { line("最勤快的月份 · \(m) 月") }
      if let c = r.cats.first { line("最常记的分类 · \(c.name)") }
    }
  }

  var recent: [Account] {
    let cal = Calendar.current
    return store.realData.accounts.filter { $0.demo != true && cal.component(.year, from: Date(timeIntervalSince1970: $0.createdAt / 1000)) == r.year }
      .sorted { $0.createdAt > $1.createdAt }.prefix(7).map { $0 }
  }

  @ViewBuilder var icons: some View {
    let list = recent
    if !list.isEmpty {
      HStack(spacing: 6) { ForEach(list) { a in AppIcon(name: a.name, domain: a.domain, icon: a.icon, size: 32) } }
    }
  }

  func line(_ s: String) -> some View { Text(s).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white).lineLimit(1) }
  func stat(_ n: String, _ l: String) -> some View {
    VStack(spacing: 2) {
      Text(n).font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(.white)
      Text(l).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.75))
    }
    .frame(maxWidth: .infinity).padding(.vertical, 10)
    .background(Color.black.opacity(0.22), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
  }
}

private struct YRShareButton: View {
  @EnvironmentObject var store: Store
  let r: YearReport
  @State private var image: UIImage? = nil
  var body: some View {
    Group {
      if let img = image {
        // 3.0.1: save straight to Photos, or share the picture itself (not a file)
        HStack(spacing: 10) {
          Button { ImageShare.save(img, store: store) } label: { label("保存图片", fill: false) }
          Button { ImageShare.present(img) } label: { label("分享") }
        }
      } else { label("生成中…") }
    }
    .task { render() }
  }
  func label(_ s: String, fill: Bool = true) -> some View {
    Text(s).font(.system(size: 15, weight: .bold)).foregroundStyle(fill ? Color.black : Color.white)
      .padding(.horizontal, 18).padding(.vertical, 10)
      .background(fill ? Color(hex: "#ffd60a") : Color.white.opacity(0.18), in: Capsule())
  }
  @MainActor func render() {
    let card = YRSummaryCard(r: r, rounded: false).environmentObject(store).environment(\.colorScheme, .dark)
    let rr = ImageRenderer(content: card)
    rr.scale = 3
    rr.isOpaque = true
    image = rr.uiImage
  }
}
