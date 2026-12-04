import SwiftUI
import UIKit

/// Selected filter chip: solid accent. The rest are a flat glass tint (no live Liquid Glass, see below).
struct ChipChrome: ViewModifier {
  let on: Bool
  @ViewBuilder func body(content: Content) -> some View {
    // No live glassEffect here: on iOS 26 the unselected chips re-materialised a few hundred ms after
    // every switch back to this tab and flashed as grey / white blobs. A flat tint never does.
    if on { content.background(Color.accentColor, in: Capsule()) }
    else { content.background(.glass, in: Capsule()).overlay(Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)) }
  }
}

/// iOS 26: the chips' glass is drawn as one group (one pass, no per-chip re-materialising on appear).
struct ChipGlassGroup<C: View>: View {
  @ViewBuilder let content: C
  var body: some View {
    if #available(iOS 26.0, *) { GlassEffectContainer(spacing: 8) { content } } else { content }
  }
}

struct SitesView: View {
  @Environment(Store.self) var store
  @State private var cat = "全部"
  @State private var query = ""

  var body: some View {
    NavigationStack {
      // a List (not a ScrollView) so each row has the system swipe actions; it is styled to look like the plain stack
      List {
        if store.data.accounts.isEmpty { empty.plainRow() } else {
          chips.padding(.top, 4).plainRow(EdgeInsets())
          ForEach(sections, id: \.self) { c in
            let list = sectionItems(c)
            if !list.isEmpty {
              HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(c).font(.system(size: 20, weight: .bold))
                Text("\(list.count)").font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
              }.padding(.top, 14).padding(.leading, 4).plainRow()
              ForEach(list) { a in
                Button { store.route = .account(a.id) } label: { ReelRow(account: a) }.buttonStyle(PressStyle(scale: 0.98))
                  .plainRow()
                  .contextMenu { rowActions(a) }
                  .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                    Button(role: .destructive) { store.deleteAccounts([a.id]) } label: { Label("删除", systemImage: "trash") }
                    Button { store.route = .editAccount(a.id) } label: { Label("编辑", systemImage: "pencil") }.tint(.orange)
                    if a.handle != nil { Button { copyHandle(a) } label: { Label("复制账号名", systemImage: "doc.on.doc") }.tint(.blue) }
                  }
              }
            }
          }
        }
        Color.clear.frame(height: 30).plainRow()
      }
      .listStyle(.plain)
      .scrollContentBackground(.hidden)
      .environment(\.defaultMinListRowHeight, 0)
      .animation(Motion.smooth, value: cat)
      .scrollIndicators(.hidden)
      .tabContentEnter(1)
      .navigationTitle("网站与 App")
      .searchable(text: $query, prompt: "搜索名称、域名、账号名")
      .toolbar { TopButtons() }
      .background(Glow().ignoresSafeArea())
    }
  }

  @ViewBuilder func rowActions(_ a: Account) -> some View {
    if a.handle != nil { Button { copyHandle(a) } label: { Label("复制账号名", systemImage: "doc.on.doc") } }
    Button { store.route = .editAccount(a.id) } label: { Label("编辑", systemImage: "pencil") }
    Button(role: .destructive) { store.deleteAccounts([a.id]) } label: { Label("删除", systemImage: "trash") }
  }
  func copyHandle(_ a: Account) {
    guard let h = a.handle else { return }
    UIPasteboard.general.string = h
    store.show("已复制账号名")
  }

  // Sections come straight from the store's prebuilt per-category lists (already name-sorted);
  // only a search query does any filtering, once per keystroke instead of once per category.
  var query_: String { query.trimmingCharacters(in: .whitespaces).lowercased() }
  func matches(_ a: Account, _ q: String) -> Bool {
    a.name.lowercased().contains(q) || a.domain.lowercased().contains(q) || (a.handle ?? "").lowercased().contains(q) || a.notes.lowercased().contains(q)
      || a.identityIds.compactMap { store.identity($0) }.contains { $0.value.lowercased().contains(q) || $0.label.lowercased().contains(q) }
  }
  func sectionItems(_ c: String) -> [Account] {
    let all = store.index.byCategory[c] ?? []
    let q = query_
    return q.isEmpty ? all : all.filter { matches($0, q) }
  }
  var cats: [String] { store.index.categories }
  var sections: [String] { cat == "全部" || !cats.contains(cat) ? cats : [cat] }

  var chips: some View {
    ScrollView(.horizontal) {
      ChipGlassGroup {
      HStack(spacing: 8) {
        ForEach(["全部"] + cats, id: \.self) { c in
          let n = c == "全部" ? store.data.accounts.count : (store.index.categoryCount[c] ?? 0)
          Button { withAnimation(Motion.snappy) { cat = c } } label: {
            HStack(spacing: 4) { Text(c); Text("\(n)").foregroundStyle(cat == c ? Color.white.opacity(0.75) : Color.secondary) }
              .font(.system(size: 14, weight: .semibold))
              .padding(.horizontal, 13).frame(height: 32)
              .foregroundStyle(cat == c ? Color.white : Color.primary)
              .modifier(ChipChrome(on: cat == c))
          }.buttonStyle(PressStyle(scale: 0.94))
        }
      }.padding(.horizontal, 16)
      }
    }
    .scrollIndicators(.hidden)
    .sensoryFeedback(.selection, trigger: cat)
  }

  var empty: some View {
    let noIds = store.data.identities.isEmpty
    return VStack(spacing: 12) {
      Image(systemName: "square.grid.2x2").font(.system(size: 44, weight: .light)).foregroundStyle(.secondary)
      Text("还没有网站").font(.system(size: 20, weight: .bold))
      Text(noIds ? "先添加一个邮箱或手机号，再记下用它注册的网站与 App。" : "记下一个网站或 App，选上它用的是哪个邮箱、哪个手机号。").font(.system(size: 15)).foregroundStyle(.secondary).multilineTextAlignment(.center)
      if noIds {
        // nothing to pick in the picker yet: the identity comes first
        Button("添加身份") { store.route = .newIdentity(store.kind) }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).padding(.top, 6)
        Button("添加网站或 App") { store.route = .picker(nil) }.buttonStyle(.borderless).font(.system(size: 15, weight: .semibold))
      } else {
        Button("添加网站或 App") { store.route = .picker(nil) }.buttonStyle(.borderedProminent).buttonBorderShape(.capsule).padding(.top, 6)
      }
    }
    .padding(40).frame(maxWidth: .infinity).padding(.top, 60)
  }
}

private extension View {
  /// a List row that looks like part of a plain stack: no separator, no background, the old 16 pt margins
  func plainRow(_ insets: EdgeInsets = EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16)) -> some View {
    listRowInsets(insets).listRowSeparator(.hidden).listRowBackground(Color.clear)
  }
}
