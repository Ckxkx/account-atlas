import SwiftUI
import LocalAuthentication
import UniformTypeIdentifiers

struct BackupDoc: FileDocument {
  static var readableContentTypes: [UTType] { [.json] }
  var data: Data
  init(data: Data) { self.data = data }
  init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
  func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

/// 我的 (3.0): a tab of its own. Up top the 年报 and 分享 cards and the everyday switches as tiles, then the rest
/// in three groups (同步与备份 / 整理 / 帮助与关于). Still opens as a sheet for old routes (inTab: false).
struct SettingsSheet: View {
  var inTab = false
  @Environment(Store.self) var store
  @EnvironmentObject var sync: Sync
  @Environment(\.dismiss) var dismiss
  @State private var importing = false
  @State private var askWipe = false
  @State private var askDemo = false
  @State private var askRestore = false
  @State private var pendingImport: Data? = nil
  // 2.6 password-protected backups
  @State private var exportForm = false
  @State private var encImport: Data? = nil
  @State private var askPass = false
  @State private var encPass = ""
  @State private var encError = ""
  private var lock: AppLock { AppLock.shared }

  var body: some View {
    // split into parts: one long chain was too much for the type checker
    NavigationStack { dataDialogs(importFlow(settingsForm)) }
  }
  private var settingsForm: some View {
    Form {
      heroSection
      privacySection
      lookSection
      dataSection
      aboutSection
      footSection
    }
    .tint(.accentColor)
    .contentMargins(.top, inTab ? 0 : 8, for: .scrollContent)
    .modifier(MeEnter(inTab: inTab))
    .navigationTitle("我的").navigationBarTitleDisplayMode(inTab ? .large : .inline)
    .toolbar { if !inTab { ToolbarItem(placement: .confirmationAction) { Button("完成") { dismiss() }.bold() } } }
    .navigationDestination(isPresented: $exportForm) { ExportView() }
  }

  /// 2.8 新 Logo: 星轨 is the primary AppIcon now and the old 星图 artwork is the alternate AppIconClassic (「经典」).
  /// AppIconStar is kept in the bundle (same 星轨 artwork) for people who picked 星轨 in 2.7: iOS keeps their
  /// alternateIconName "AppIconStar", which still shows 星轨 and counts as 星轨 here — nothing is switched for them.
  static func iconTag(_ alt: String?) -> String { alt == "AppIconClassic" ? "AppIconClassic" : "" }
  @State private var appIcon: String = SettingsSheet.iconTag(UIApplication.shared.alternateIconName)
  private func setAppIcon(_ name: String) {
    guard UIApplication.shared.supportsAlternateIcons else { return }
    appIcon = name
    IconSwitcher.shared.request(name) { now, failed in
      appIcon = now
      if failed { store.show("图标没换成功，稍后再试一次") }
    }
  }
  private func openReport() {
    let y = YearReport.defaultYear()
    if inTab { store.openYearReport(y); return }
    // the report is full screen over the app: close this sheet first, then open it
    store.route = nil
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { store.openYearReport(y) }
  }

  /// the star-map panel (cards, numbers, 分享) and the 年报 strip under it: the only two custom pieces on the page,
  /// the rest is a plain grouped list with Settings-style icons
  @ViewBuilder private var heroSection: some View {
    Section {
      MeHero { store.route = .share }
      Button(action: openReport) { MeReportStrip(year: YearReport.defaultYear()) }.buttonStyle(PressStyle(scale: 0.97))
    }
    .listRowBackground(Color.clear)
    .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
    .listRowSeparator(.hidden)
  }

  @ViewBuilder private var privacySection: some View {
    let ok = AppLock.available()
    Section {
      // 2.6: with the 应用锁 on, showing every value (turning this off) asks for Face ID / passcode first
      Toggle(isOn: Binding(get: { store.maskValues }, set: { v in
        if v { withAnimation(Motion.smooth) { store.maskValues = true } } else { lock.reveal { withAnimation(Motion.smooth) { store.maskValues = false } } }
      })) { MeRow("默认隐藏账号", "eye.slash.fill", "#5e5ce6") }
      Toggle(isOn: Binding(get: { store.hideNames }, set: { v in store.hideNames = v }).animation(Motion.smooth)) { MeRow("隐藏用户名", "person.crop.circle.badge.xmark", "#8e8e93") }
      Toggle(isOn: Binding(get: { lock.enabled }, set: { v in Task { await lock.setEnabled(v) } })) { MeRow("应用锁", "lock.fill", "#30b158") }
        .disabled(!ok && !lock.enabled)
      if lock.enabled {
        Picker(selection: Binding(get: { lock.relockSec }, set: { lock.setRelock($0) })) {
          ForEach(AppLock.relockOptions, id: \.self) { s in Text(AppLock.relockName(s)).tag(s) }
        } label: { MeRow("重新锁定", "timer", "#30b158") }
      }
    } header: { Text("隐私") } footer: {
      Text(ok ? "账号默认打码，卡片上的眼睛可以临时显示，App 退到后台会重新打码。应用锁开启后，打开账号星图和查看完整账号要验证\(AppLock.biometryName == "锁屏密码" ? "" : AppLock.biometryName + "或")锁屏密码。"
           : "账号默认打码，卡片上的眼睛可以临时显示。应用锁要先在系统设置中设置锁屏密码。")
    }
  }

  @ViewBuilder private var lookSection: some View {
    Section {
      Picker(selection: Binding(get: { store.theme }, set: { ThemeFX.set($0, store: store) })) {
        Text("深色").tag("dark")
        Text("浅色").tag("light")
        Text("跟随系统").tag("system")
      } label: { MeRow("外观", "circle.lefthalf.filled", "#0a84ff") }
      // 2.7 可更换图标 / 2.8 新 Logo: 星轨 = AppIcon (or the 2.7 alternate AppIconStar), 经典 = AppIconClassic
      // (all compiled by actool, see ios.yml)
      Picker(selection: Binding(get: { appIcon }, set: { setAppIcon($0) })) {
        Text("星轨").tag("")
        Text("经典").tag("AppIconClassic")
      } label: { MeRow("App 图标", "app.badge.fill", "#ff9f0a") }
      NavigationLink { OrderView() } label: { MeRow("卡片顺序", "rectangle.stack.fill", "#ff375f") }
      NavigationLink { CategoriesView() } label: { MeRow("分类管理", "folder.fill", "#64d2ff") }
    } header: { Text("外观与整理") }
  }

  @ViewBuilder private var dataSection: some View {
    Section {
      NavigationLink { SyncView() } label: {
        HStack {
          MeRow("加密同步", "icloud.fill", "#0a84ff")
          Spacer()
          Text(syncStatus).foregroundStyle(.secondary).font(.system(size: 15))
        }
      }
      NavigationLink { backupPage } label: { MeRow("备份与恢复", "externaldrive.fill", "#8e8e93") }
    } header: { Text("数据") }
  }

  /// 备份与恢复: export / import, the restore point, 示例数据 and 清空 — used now and then, so one level down
  private var backupPage: some View {
    Form {
      Section {
        // 2.6: exporting always asks for Face ID / passcode first, then offers a password for the file
        Button { Task { if await lock.require("导出备份") { exportForm = true } } } label: { Label("导出备份", systemImage: "square.and.arrow.up") }
        Button { importing = true } label: { Label("导入备份", systemImage: "square.and.arrow.down") }
        NavigationLink { CSVImportView() } label: { Label("导入密码 CSV", systemImage: "tablecells") }
        if let t = store.restoreTitle {
          Button { askRestore = true } label: {
            HStack {
              Label(t, systemImage: "arrow.counterclockwise")
              Spacer()
              Text(Date(timeIntervalSince1970: store.restoreAt / 1000).formatted(date: .abbreviated, time: .shortened)).font(.system(size: 13)).foregroundStyle(.secondary)
            }
          }
        }
      } footer: { Text("备份是 JSON 文件，和网页版通用。导入或清空前的数据会先存一份，可以在这里恢复。") }
      Section {
        if store.hasDemo {
          Button(role: .destructive) { store.clearDemo() } label: { Label("清除示例数据", systemImage: "xmark.bin") }
        } else {
          Button { askDemo = true } label: { Label("载入示例", systemImage: "text.badge.plus") }.disabled(!store.canLoadDemo)
        }
      } footer: {
        if !store.hasDemo { Text(sync.on ? "开着同步时不能载入示例。" : store.hasReal ? "已经有自己的数据时不能载入示例，免得和真实数据混在一起。" : "加入几个虚构的邮箱、手机号和 App，看看星图长什么样。") }
      }
      Section {
        Button(role: .destructive) { askWipe = true } label: { Label("清空全部数据", systemImage: "trash") }
      }
    }
    .navigationTitle("备份与恢复").navigationBarTitleDisplayMode(.inline)
  }

  @ViewBuilder private var aboutSection: some View {
    Section {
      Button { store.startTour(firstRun: false) } label: { MeRow("操作演示", "hand.tap.fill", "#bf5af2") }
      // 软件更新: its own page (checks when opened; 自动检查更新 is there too)
      NavigationLink { SoftwareUpdateView() } label: {
        HStack {
          MeRow("软件更新", "arrow.triangle.2.circlepath", "#30b158")
          Spacer()
          Text((Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "").foregroundStyle(.secondary).font(.system(size: 15))
        }
      }
      Link(destination: URL(string: "https://wwbsj.lanzoup.com/b01i61dn1a")!) {
        HStack { MeRow("下载新版本", "arrow.down.circle.fill", "#0a84ff"); Spacer(); MeOut() }
      }
      Link(destination: URL(string: "https://github.com/Ckxkx/account-atlas")!) {
        HStack { MeRow("源代码", "chevron.left.forwardslash.chevron.right", "#1d1d1f"); Spacer(); MeOut() }
      }
    } header: { Text("帮助与关于") } footer: { Text("新版本在蓝奏云下载，密码 0874，直接覆盖安装，数据不会丢失。") }
  }

  @ViewBuilder private var footSection: some View {
    Section {
      VStack(spacing: 4) {
        Text("账号星图").font(.system(size: 13, weight: .semibold)).foregroundStyle(.secondary)
        Text("数据只在本机和你自己的私有 Gist / WebDAV · 密码存本机钥匙串").font(.system(size: 11)).foregroundStyle(.tertiary).multilineTextAlignment(.center)
      }.frame(maxWidth: .infinity)
    }.listRowBackground(Color.clear)
  }

  private func importFlow<V: View>(_ v: V) -> some View {
    v
    .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { r in
      guard case .success(let url) = r else { return }
      let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
      guard let d = try? Data(contentsOf: url) else { store.show("这不是账号星图的备份文件"); return }
      // 2.6: a password-protected backup is opened first, then goes down the same path
      if BackupCrypto.isEnvelope(d) { encImport = d; encPass = ""; encError = ""; askPass = true; return }
      importPlain(d)
    }
    .alert("加密的备份", isPresented: $askPass) {
      SecureField("备份密码", text: $encPass)
      Button("解锁") { openEncrypted() }
      Button("取消", role: .cancel) { encImport = nil; encPass = "" }
    } message: { Text(encError.isEmpty ? "这份备份设置了密码，输入导出时设的密码。" : encError) }
  }
  private func dataDialogs<V: View>(_ v: V) -> some View {
    v
    .confirmationDialog("清空全部数据？", isPresented: $askWipe, titleVisibility: .visible) {
      Button("清空全部数据", role: .destructive) {
        store.saveRestorePoint("wipe")
        PwSync.wipe(Sync.vaultIds(store), propagate: sync.on)   // with sync on, the passwords go on the other devices too
        PwKeychain.deleteAll()   // 本机保存的密码 too (they were never in the restore point)
        store.mutate("已清空") { s in s.identities = []; s.accounts = [] }
        store.setKind(store.kind); dismiss()
      }
    } message: { Text(sync.on ? "所有邮箱、手机号和网站记录都会删除，开了同步的其他设备也会一起清空；这台设备上保存的密码也会删除。建议先导出备份。" : "所有邮箱、手机号、网站记录和这台设备上保存的密码都会删除。建议先导出备份。") }
    .alert("导入备份？", isPresented: Binding(get: { pendingImport != nil }, set: { if !$0 { pendingImport = nil } })) {
      Button("导入") { if let d = pendingImport, store.importBackup(d) { dismiss() }; pendingImport = nil }
      Button("取消", role: .cancel) { pendingImport = nil }
    } message: { Text("导入会替换现在的 \(store.data.identities.count) 个身份和 \(store.data.accounts.count) 个网站与 App。替换前的数据会先存一份，可以在「备份与恢复」里换回来。") }
    .alert("载入示例数据？", isPresented: $askDemo) {
      Button("载入") { store.loadDemo(); dismiss() }
      Button("取消", role: .cancel) {}
    } message: { Text("会加入几个虚构的邮箱、手机号和 App，都带示例标记，「清除示例数据」只会删掉它们。") }
    .alert(store.restoreTitle ?? "恢复数据", isPresented: $askRestore) {
      Button("恢复") { store.restore(); dismiss() }
      Button("取消", role: .cancel) {}
    } message: { Text("会把数据换回那时的样子。现在的数据也会先存一份，可以再换回来。") }
  }
  /// the existing import path: a plain backup (straight from the file, or just decrypted)
  func importPlain(_ d: Data) {
    guard store.readBackup(d) != nil else { store.show("这不是账号星图的备份文件"); return }
    // replacing what is there is asked first; the old data is kept as a restore point either way
    if store.data.identities.isEmpty && store.data.accounts.isEmpty { if store.importBackup(d) { dismiss() } } else { pendingImport = d }
  }
  func openEncrypted() {
    guard let env = encImport else { return }
    let pw = encPass
    encPass = ""
    Task {
      let r = await Task.detached { () -> Result<Data, BackupCrypto.Failure> in
        do { return .success(try BackupCrypto.decrypt(env, pass: pw)) }
        catch let f as BackupCrypto.Failure { return .failure(f) }
        catch { return .failure(.badFormat) }
      }.value
      switch r {
      case .success(let plain):
        encImport = nil; encError = ""
        try? await Task.sleep(for: .milliseconds(350))   // let the password alert go before the next one
        importPlain(plain)
      case .failure(.wrongPassword):
        // 密码错误: ask again
        encError = "密码错误"
        try? await Task.sleep(for: .milliseconds(350))
        askPass = true
      case .failure:
        encImport = nil
        store.show("这不是账号星图的备份文件")
      }
    }
  }

  var syncStatus: String {
    switch sync.state {
    case "off": return "未开启"
    case "syncing": return "同步中…"
    case "error": return "出错了"
    default: return sync.at > 0 ? "已同步 " + Date(timeIntervalSince1970: sync.at / 1000).formatted(.relative(presentation: .named)) : "已开启"
    }
  }
}

struct OrderView: View {
  @Environment(Store.self) var store
  var body: some View {
    List {
      group("email", "邮箱")
      group("phone", "手机号")
      group("login", loginGroupName(store.data))
    }
    .environment(\.editMode, .constant(.active))
    .navigationTitle("卡片顺序").navigationBarTitleDisplayMode(.inline)
  }
  @ViewBuilder func group(_ type: String, _ title: String) -> some View {
    let list = store.data.identities.filter { $0.type == type }
    if !list.isEmpty {
      Section {
        ForEach(list) { i in
          HStack(spacing: 12) {
            IdentityGlyph(identity: i, size: 13).foregroundStyle(.white).frame(width: 46, height: 30)
              .background(skinGradient(cardTint(i)), in: CardShape(sim: i.isPhone))
              .shadow(color: Color(hex: cardTint(i)).opacity(0.35), radius: 5, y: 2)
            VStack(alignment: .leading, spacing: 1) {
              Text(store.title(i)).font(.system(size: 16, weight: .medium))
              if !i.label.isEmpty { Text(store.display(i)).font(.system(size: 13)).foregroundStyle(.secondary) }
            }
          }.padding(.vertical, 2)
        }
        .onMove { from, to in move(type, from, to) }
      } header: { Text(title) } footer: { if type == lastType { Text("拖动右侧把手排序，排在第一位的卡会在卡包里最先出现。") } }
    }
  }
  /// the footer hint goes under the last group shown
  var lastType: String { ["login", "phone", "email"].first { t in store.data.identities.contains { $0.type == t } } ?? "email" }
  func move(_ type: String, _ from: IndexSet, _ to: Int) {
    store.mutate(nil) { s in
      var list = s.identities.filter { $0.type == type }
      list.move(fromOffsets: from, toOffset: to)
      for k in list.indices { list[k].order = Double(k) }
      let others = s.identities.filter { $0.type != type }
      func of(_ t: String) -> [Identity] { t == type ? list : others.filter { $0.type == t } }
      s.identities = of("email") + of("phone") + of("login") + others.filter { !KINDS.contains($0.type) }
    }
  }
}

/// 分类管理: add, rename, delete, drag to reorder. Every change is saved right away (with 撤销);
/// 其他 is always last and can't be renamed or deleted.
struct CategoriesView: View {
  @Environment(Store.self) var store
  @State private var adding = false
  @State private var renaming: String? = nil
  @State private var deleting: String? = nil
  @State private var error = ""
  /// sorting is its own mode: a List that is always in edit mode and also opens a text alert from a
  /// row tap could freeze after a drag (the alert came up but nothing responded)
  @State private var mode: EditMode = .inactive

  var body: some View {
    let all = store.index.allCategories
    let sorting = mode == .active
    List {
      Section {
        ForEach(Array(all.dropLast()), id: \.self) { c in
          row(c, chevron: !sorting)
            .contentShape(Rectangle())
            .onTapGesture { if !sorting { renaming = c } }
        }
        .onMove { from, to in store.moveCategories(from, to) }
        .onDelete { s in if let k = s.first { deleting = all[k] } }
        row(OTHER_CAT, chevron: false).moveDisabled(true).deleteDisabled(true)
      } footer: { Text(sorting ? "拖动右侧把手调整顺序，排在前面的分类在「全部 App」里也排在前面。「其他」总在最后。" : "点分类改名，左滑删除，右上角「排序」调整顺序。「其他」不能改名或删除，总在最后。") }
      if !sorting {
        Section {
          Button { adding = true } label: { Label("添加分类", systemImage: "plus") }
        }
      }
    }
    .environment(\.editMode, $mode)
    .toolbar {
      ToolbarItem(placement: .topBarTrailing) {
        Button(sorting ? "完成" : "排序") { withAnimation { mode = sorting ? .inactive : .active } }.fontWeight(sorting ? .semibold : .regular)
      }
    }
    .navigationTitle("分类管理").navigationBarTitleDisplayMode(.inline)
    .sheet(isPresented: $adding) {
      CategoryNameSheet(title: "添加分类", initial: "", note: "新分类会排在「其他」前面。", action: "添加") { store.addCategory($0) }
    }
    .sheet(item: Binding(get: { renaming.map(CatName.init) }, set: { renaming = $0?.id })) { r in
      CategoryNameSheet(title: "重命名分类", initial: r.id, note: "用这个分类的 App 会一起改过去。", action: "保存") { store.renameCategory(r.id, to: $0) }
    }
    .confirmationDialog(deleting.map { "删除分类「\($0)」？" } ?? "", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
      Button("删除", role: .destructive) { if let c = deleting { store.deleteCategory(c) }; deleting = nil }
      Button("取消", role: .cancel) { deleting = nil }
    } message: {
      let n = deleting.flatMap { store.index.categoryCount[$0] } ?? 0
      Text(n > 0 ? "其中的 \(n) 个 App 会移到「其他」。" : "这个分类里还没有 App。")
    }
  }

  func row(_ c: String, chevron: Bool) -> some View {
    HStack {
      Text(c).foregroundStyle(.primary)
      Spacer()
      Text("\(store.index.categoryCount[c] ?? 0) 个 App").font(.system(size: 14)).foregroundStyle(.secondary)
      if chevron { Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary) }
    }
  }
}

private struct CatName: Identifiable { let id: String }

/// add / rename in a small sheet: the field is focused right away and a refused name shows its
/// reason in place (an alert had to be dismissed and re-shown, which is where it could get stuck)
struct CategoryNameSheet: View {
  let title: String, initial: String, note: String, action: String
  let submit: (String) -> String?
  @Environment(\.dismiss) private var dismiss
  @State private var text = ""
  @State private var error = ""
  @FocusState private var focused: Bool

  var body: some View {
    NavigationStack {
      Form {
        Section {
          TextField("分类名，最多 \(CAT_MAX) 个字", text: $text)
            .focused($focused).submitLabel(.done).onSubmit(save)
        } footer: { Text(error.isEmpty ? note : error).foregroundStyle(error.isEmpty ? Color.secondary : Color.red) }
      }
      .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
        ToolbarItem(placement: .confirmationAction) {
          Button(action) { save() }.disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
        }
      }
    }
    .presentationDetents([.height(240)])
    .onAppear { text = initial; focused = true }
  }
  func save() {
    if let p = submit(text) { error = p } else { dismiss() }
  }
}

struct SyncView: View {
  @Environment(Store.self) var store
  @Environment(\.scenePhase) private var phase
  @EnvironmentObject var sync: Sync
  @State private var prov = "gitee"
  @State private var token = ""
  @State private var pass = ""
  @State private var davUrl = ""
  @State private var davPick = ""
  @State private var davUser = ""
  @FocusState private var urlFocused: Bool
  @State private var busy = false
  @State private var error = ""
  @State private var askOff = false
  @State private var shownPass: String? = nil
  @State private var revealContext: LAContext? = nil
  @State private var saved: [SavedConn] = []
  @State private var joining: String? = nil
  @State private var askForget: SavedConn? = nil
  @State private var unsynced = 0
  @State private var pwCount = 0

  private func reload() {
    saved = SavedConns.all()
    unsynced = sync.on ? PwSync.unsynced(Sync.vaultIds(store)).count : 0
    pwCount = PwSync.book().values.filter { $0.p != nil && !$0.dead }.count
  }
  private func fill(_ s: SavedConn) {
    prov = s.provider; token = ""; pass = ""; davUser = s.user ?? ""; davUrl = s.url ?? ""
    davPick = Sync.DAV_PRESETS.first(where: { !$0.url.isEmpty && $0.url == davUrl })?.id ?? (s.provider == "webdav" ? "custom" : "")
  }
  private func revealPass(savedID: String? = nil) {
    guard phase == .active, revealContext == nil else { return }
    let context = LAContext()
    var failure: NSError?
    guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &failure) else {
      switch failure?.code {
      case LAError.Code.biometryNotEnrolled.rawValue: store.show("请先在系统设置中录入面容 ID 或触控 ID")
      case LAError.Code.biometryLockout.rawValue: store.show("生物识别已锁定，请先解锁设备再重试")
      default: store.show("面容 ID 或触控 ID 暂不可用")
      }
      return
    }
    revealContext = context
    Task {
      let authorized = await AppLock.shared.authenticate("查看同步密码", context: context, biometricsOnly: true)
      guard revealContext === context else { return }
      revealContext = nil
      guard authorized, UIApplication.shared.applicationState != .background, !AppLock.shared.blocking else { return }
      let password: String?
      if let savedID { password = SavedConns.all().first { $0.id == savedID }?.pass }
      else { password = sync.storedPass() }
      if let password, !password.isEmpty { shownPass = password }
      else { store.show("这台设备没有保存同步密码，请在保存过密码的设备上查看") }
    }
  }
  private func hidePass() {
    shownPass = nil
    revealContext?.invalidate()
    revealContext = nil
  }
  private func addPasswords() {
    let ids = PwSync.unsynced(Sync.vaultIds(store))
    guard !ids.isEmpty else { return }
    Task {
      let got = await PwKeychain.readMany(ids, reason: "把本机保存的密码加入同步")
      for (id, p) in got { PwSync.adopt(id, p) }
      reload()
      if !got.isEmpty { store.show("已加入 \(got.count) 个密码，正在同步"); await sync.run(); reload() }
    }
  }
  private func reconnect(_ s: SavedConn) {
    busy = true; joining = s.id; error = ""
    Task {
      do {
        let found = try await sync.reconnect(s)
        store.setKind(store.kind)
        store.show(found ? "已重新连接，云端数据已合并" : "同步已开启")
      } catch {
        fill(s); self.error = ((error as? SyncError)?.errorDescription ?? error.localizedDescription) + "。请重新填写凭据，可在已保存的连接中验证后查看同步密码。"
      }
      busy = false; joining = nil; reload()
    }
  }

  var body: some View {
    Form {
      if sync.on {
        Section {
          HStack {
            Image(systemName: sync.state == "error" ? "exclamationmark.icloud.fill" : sync.state == "syncing" ? "arrow.triangle.2.circlepath.icloud.fill" : "checkmark.icloud.fill")
              .font(.system(size: 30)).foregroundStyle(sync.state == "error" ? Color.orange : Color.accentColor)
              .symbolEffect(.pulse, isActive: sync.state == "syncing")
            VStack(alignment: .leading, spacing: 2) {
              Text(sync.state == "error" ? sync.err : sync.state == "syncing" ? "正在同步…" : "已开启加密同步").font(.system(size: 16, weight: .semibold))
              Text("存放在 " + sync.place + (sync.at > 0 ? " · " + Date(timeIntervalSince1970: sync.at / 1000).formatted(date: .omitted, time: .shortened) : ""))
                .font(.system(size: 13)).foregroundStyle(.secondary)
            }
          }.padding(.vertical, 4)
          Button("立即同步") { Task { await sync.run() } }.disabled(sync.state == "syncing")
          Button("查看同步密码") { revealPass() }
        } footer: {
          if sync.usesLocalHTTP { Text("当前使用局域网 HTTP，WebDAV 凭据会明文传送。建议改用 HTTPS。").foregroundStyle(.orange) }
          else { Text("查看同步密码需要验证面容 ID 或触控 ID。") }
        }
        Section {
          if !sync.passwordSyncWarning.isEmpty { Text(sync.passwordSyncWarning).foregroundStyle(.orange) }
          if unsynced > 0 { Button("把本机的 \(unsynced) 个密码加入同步") { addPasswords() } }
          else if sync.passwordSyncWarning.isEmpty { Text(pwCount > 0 ? "已同步 \(pwCount) 个密码" : "还没有保存密码").foregroundStyle(.secondary) }
        } header: { Text("网站密码") } footer: {
          Text("保存在本机的网站与 App 密码会先用同步密码加密，再单独存一份到你的同步空间，其他设备开同步后就能看到（网页版看不到）。查看和复制仍要验证\(AppLock.biometryName)。" + (unsynced > 0 ? "以前存的密码要验证一次才能加入。" : ""))
        }
        Section { Button("关闭同步", role: .destructive) { askOff = true } } footer: { Text("关闭后这台设备不再同步，云端和本机的数据都会保留。这次的连接会记在本机，下次点一下就能重新开启。") }
      } else {
        if !saved.isEmpty {
          Section {
            ForEach(saved) { s in
              Button { if !busy { reconnect(s) } } label: {
                HStack {
                  Image(systemName: "icloud").foregroundStyle(Color.accentColor)
                  Text(SavedConns.label(s)).foregroundStyle(.primary).lineLimit(1)
                  Spacer()
                  if joining == s.id { ProgressView() } else { Text("连接").bold().foregroundStyle(busy ? Color.secondary : Color.accentColor) }
                }
              }
              .swipeActions(edge: .leading, allowsFullSwipe: false) {
                Button("查看同步密码", systemImage: "eye") { revealPass(savedID: s.id) }
              }
              .swipeActions { Button("忘记", role: .destructive) { askForget = s }.tint(.red) }
              .contextMenu {
                Button("查看同步密码", systemImage: "eye") { revealPass(savedID: s.id) }
                Button("忘记", systemImage: "trash", role: .destructive) { askForget = s }
              }
            }
          } header: { Text("已保存的连接") } footer: { Text("点一下直接重新开启。右滑连接可验证面容 ID 或触控 ID 后查看同步密码，左滑可忘记连接。") }
        }
        Section {
          Picker("同步方式", selection: $prov) {
            Text("Gitee · 国内直连").tag("gitee")
            Text("GitHub Gist").tag("github")
            Text("WebDAV · 坚果云、NAS 等").tag("webdav")
          }.pickerStyle(.inline).labelsHidden()
        } header: { Text("同步方式") }
        if prov == "webdav" {
          let nut = davUrl.contains("jianguoyun")
          let hint = Sync.DAV_PRESETS.first(where: { $0.id == davPick })?.hint ?? ""
          let footer: String = nut ? "坚果云要用「第三方应用密码」，不是登录密码：网页版 账户信息 › 安全选项，或坚果云 App 设置 › 第三方应用管理 里添加。数据先用同步密码加密，再存到服务器的 AccountAtlas/atlas.enc.json，别人看不到内容。每台设备填同样的账号、应用密码和同步密码即可。同步密码忘了就解不开。"
            : (hint.isEmpty ? "" : hint + "\n") + "数据先用同步密码加密，再存到服务器的 AccountAtlas/atlas.enc.json，别人看不到内容。每台设备填同样的服务器地址、账号、密码和同步密码即可。同步密码忘了就解不开。"
          Section {
            ScrollView(.horizontal) {
              HStack(spacing: 8) {
                ForEach(Sync.DAV_PRESETS, id: \.id) { p in
                  Button {
                    davPick = p.id; davUrl = p.url; error = ""
                    if p.template || p.url.isEmpty { urlFocused = true }
                  } label: {
                    Text(p.name).font(.system(size: 14, weight: .semibold)).padding(.horizontal, 13).frame(height: 32)
                      .foregroundStyle(davPick == p.id ? Color.white : Color.primary)
                      .background(davPick == p.id ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(.glass), in: Capsule())
                  }.buttonStyle(PressStyle(scale: 0.94))
                }
              }.padding(.horizontal, 16).padding(.vertical, 4)
            }.scrollIndicators(.hidden).listRowInsets(EdgeInsets())
            TextField("https://example.com/dav/", text: $davUrl).keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
              .focused($urlFocused)
            if davUrl.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().hasPrefix("http://") {
              Text("局域网 HTTP 会明文传送 WebDAV 凭据，建议使用 HTTPS。")
                .font(.footnote).foregroundStyle(.orange)
            }
            TextField(nut ? "账号（坚果云登录邮箱）" : "账号", text: $davUser).keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField(nut || davUrl.contains("koofr") ? "应用密码" : "密码", text: $token).textInputAutocapitalization(.never).autocorrectionDisabled()
            SecureField("同步密码", text: $pass)
            if nut { Link("怎么获取坚果云应用密码", destination: URL(string: "https://help.jianguoyun.com/?p=2064")!) }
          } footer: { Text(footer) }
        } else {
        Section {
          SecureField(prov == "gitee" ? "Gitee 私人令牌（勾选 gists）" : "GitHub 令牌（gist 权限）", text: $token).textInputAutocapitalization(.never).autocorrectionDisabled()
          SecureField("同步密码", text: $pass)
          Link(prov == "gitee" ? "去 Gitee 创建令牌" : "去 GitHub 创建令牌", destination: URL(string: prov == "gitee" ? "https://gitee.com/profile/personal_access_tokens/new" : "https://github.com/settings/tokens/new?scopes=gist&description=账号星图")!)
        } footer: { Text("数据先用同步密码加密，再存进你自己的私有 Gist，别人看不到内容。每台设备填同一个令牌和同步密码即可。同步密码忘了就解不开。") }
        }
        if !error.isEmpty { Section { Text(error).foregroundStyle(.red) } }
        Section {
          Button {
            busy = true; error = ""
            Task {
              do {
                let found = try await sync.enable(token: token, pass: pass, prov: prov, url: davUrl, user: davUser)
                store.setKind(store.kind)
                store.show(found ? "已连接，云端数据已合并" : "同步已开启")
              } catch { self.error = (error as? SyncError)?.errorDescription ?? error.localizedDescription }
              busy = false
            }
          } label: {
            HStack {
              Spacer()
              if busy { ProgressView() } else { Text("开启同步").bold() }
              Spacer()
            }
          }.disabled(busy || token.trimmingCharacters(in: .whitespaces).isEmpty || pass.count < 4
                     || (prov == "webdav" && (davUrl.trimmingCharacters(in: .whitespaces).isEmpty || davUser.trimmingCharacters(in: .whitespaces).isEmpty)))
        }
      }
    }
    .navigationTitle("加密同步").navigationBarTitleDisplayMode(.inline)
    .onAppear { reload() }
    .onChange(of: sync.on) { _, enabled in
      if enabled { token = ""; pass = "" }
      hidePass(); reload()
    }
    .onChange(of: sync.state) { _, _ in reload() }
    .onChange(of: phase) { _, value in
      if value == .inactive { shownPass = nil }
      if value == .background { hidePass() }
    }
    .onDisappear { hidePass() }
    .alert("同步密码", isPresented: Binding(get: { phase == .active && shownPass != nil }, set: { if !$0 { shownPass = nil } }), presenting: shownPass) { password in
      Button("拷贝") {
        guard UIApplication.shared.applicationState == .active else { return }
        PwKeychain.copy(password)
        store.show("已复制同步密码，30 秒后自动清除")
      }
      Button("好", role: .cancel) {}
    } message: { password in Text(password) }
    .confirmationDialog("关闭同步？", isPresented: $askOff, titleVisibility: .visible) {
      Button("关闭同步", role: .destructive) { sync.disable(); reload() }
    } message: { Text("关闭后这台设备不再同步，云端和本机的数据都会保留。这次的连接会记在本机，下次可以一键重新开启。") }
    .confirmationDialog(askForget.map { "忘记「\(SavedConns.label($0))」？" } ?? "", isPresented: Binding(get: { askForget != nil }, set: { if !$0 { askForget = nil } }), titleVisibility: .visible) {
      Button("忘记", role: .destructive) { if let s = askForget { SavedConns.forget(s.id); store.show("已忘记") }; askForget = nil; reload() }
    } message: { Text("会从这台设备删除保存的令牌和同步密码，云端的数据不受影响。以后要连接需要重新填写。") }
  }
}

/// 2.6 导出备份: 「设置密码加密」 is on by default; off exports the plain JSON exactly as before.
struct ExportView: View {
  @Environment(Store.self) var store
  @Environment(\.dismiss) var dismiss
  @State private var encrypt = true
  @State private var p1 = ""
  @State private var p2 = ""
  @State private var error = ""
  @State private var busy = false
  @State private var exporting = false
  @State private var doc = BackupDoc(data: Data())

  var body: some View {
    Form {
      Section {
        Toggle(isOn: $encrypt.animation(Motion.smooth)) { Label("设置密码加密", systemImage: "lock.doc") }
      } footer: {
        if !encrypt { Text("不加密的备份是明文 JSON，拿到文件的人能看到里面所有的邮箱和手机号。") }
      }
      if encrypt {
        Section {
          SecureField("密码（至少 4 位）", text: $p1).textContentType(.newPassword)
          SecureField("再输一次", text: $p2).textContentType(.newPassword)
        } footer: {
          VStack(alignment: .leading, spacing: 6) {
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Text("忘记密码将无法恢复这份备份，我们也无法找回").foregroundStyle(.orange)
          }
        }
      }
      Section {
        Button { go() } label: {
          HStack { Spacer(); if busy { ProgressView() } else { Text("导出").bold() }; Spacer() }
        }.disabled(busy)
      }
    }
    .navigationTitle("导出备份").navigationBarTitleDisplayMode(.inline)
    .fileExporter(isPresented: $exporting, document: doc, contentType: .json, defaultFilename: "账号备份-\(Date().formatted(.iso8601.year().month().day()))") { r in
      if case .success = r { store.show("备份已导出"); dismiss() }
    }
  }

  func go() {
    let plain = store.backupJSON()
    guard encrypt else { doc = BackupDoc(data: plain); exporting = true; return }
    guard p1.count >= 4 else { error = "密码至少 4 位"; return }
    guard p1 == p2 else { error = "两次输入的密码不一样"; return }
    error = ""; busy = true
    let pw = p1
    Task {
      let out = await Task.detached { try? BackupCrypto.encrypt(plain, pass: pw) }.value
      busy = false
      if let out { doc = BackupDoc(data: out); exporting = true } else { error = "加密失败" }
    }
  }
}

/// a list row in the Settings style: white symbol on a small coloured squircle, then the title
private struct MeRow: View {
  let title: String, icon: String, color: String
  init(_ t: String, _ i: String, _ c: String) { title = t; icon = i; color = c }
  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: icon).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
        .frame(width: 29, height: 29)
        .background(Color(hex: color).gradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      Text(title).foregroundStyle(.primary)
    }
  }
}
private struct MeOut: View {
  var body: some View { Image(systemName: "arrow.up.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(.tertiary) }
}

/// 我的 header: the user's own star map in miniature. A night panel tinted by the first card, the first three
/// identity cards fanned out like the wallet, the three numbers that matter and the 分享 button.
private struct MeHero: View {
  @Environment(Store.self) var store
  let share: () -> Void
  @State var editing = false
  var body: some View {
    let name = store.profile.nameText
    let d = store.realData
    let ids = d.identities.filter { !$0.isDemo }
    let accs = d.accounts.filter { $0.demo != true }
    let first = accs.map(\.createdAt).min()
    let days = first.map { max(1, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: Date(timeIntervalSince1970: $0 / 1000)), to: Date()).day ?? 0) } ?? 0
    let fan = Array((store.index.emails + store.index.phones + store.index.logins).filter { !$0.isDemo }.prefix(3))
    let tint = Color(hex: fan.first.map { cardTint($0) } ?? "#5e5ce6")
    VStack(alignment: .leading, spacing: 0) {
      HStack(alignment: .top) {
        Button { editing = true } label: {
          HStack(spacing: 11) {
            AvatarView(size: 48)
            VStack(alignment: .leading, spacing: 2) {
              Text(name.isEmpty ? "给自己起个名字" : name).font(.system(size: 17, weight: .bold)).foregroundStyle(.white.opacity(name.isEmpty ? 0.75 : 1)).lineLimit(1)
              HStack(spacing: 3) {
                Text(name.isEmpty ? "点这里换头像" : "我的星图")
                Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
              }.font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.55))
            }
          }.contentShape(Rectangle())
        }.buttonStyle(PressStyle(scale: 0.96))
        Spacer(minLength: 8)
        MeFan(cards: fan).padding(.top, 2).padding(.trailing, 6)
      }
      Spacer(minLength: 14)
      HStack(alignment: .top) {
        VStack(alignment: .leading, spacing: 4) {
          if accs.isEmpty {
            Text("还没有星星").font(.system(size: 30, weight: .heavy, design: .rounded)).foregroundStyle(.white)
          } else {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
              Text("\(accs.count)").font(.system(size: 36, weight: .heavy, design: .rounded)).foregroundStyle(.white).contentTransition(.numericText())
              Text("个 App").font(.system(size: 15, weight: .bold)).foregroundStyle(.white.opacity(0.9))
            }
            Text("绑定在 \(Set(accs.flatMap(\.identityIds)).intersection(ids.map(\.id)).count) 个身份上 · 相伴 \(days) 天")
              .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.6))
          }
        }
        Spacer(minLength: 0)
      }
      Spacer(minLength: 16)
      HStack(alignment: .bottom, spacing: 0) {
        let logins = ids.filter(\.isLogin)
        num("\(ids.filter { $0.type == "email" }.count)", "邮箱")
        bar
        num("\(ids.filter { $0.type == "phone" }.count)", "手机号")
        if !logins.isEmpty {
          bar
          num("\(logins.count)", loginGroupName(d).replacingOccurrences(of: " ", with: ""))
        }
        Spacer(minLength: 8)
        Button(action: share) {
          Label("分享", systemImage: "square.and.arrow.up").font(.system(size: 14, weight: .semibold)).foregroundStyle(.black)
            .padding(.horizontal, 14).frame(height: 34).background(.white, in: Capsule())
        }.buttonStyle(PressStyle(scale: 0.94)).disabled(accs.isEmpty).opacity(accs.isEmpty ? 0.5 : 1)
      }
    }
    .padding(18)
    .frame(maxWidth: .infinity, minHeight: 230, alignment: .topLeading)
    .background {
      ZStack {
        LinearGradient(colors: [Color(hex: "#0b0b1a"), Color(hex: "#15122e")], startPoint: .top, endPoint: .bottom)
        RadialGradient(colors: [tint.opacity(0.55), .clear], center: UnitPoint(x: 0.95, y: 0.05), startRadius: 0, endRadius: 260)
        MeStars()
      }
    }
    .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(.white.opacity(0.08), lineWidth: 1))
    .environment(\.colorScheme, .dark)
    .sheet(isPresented: $editing) { ProfileEditor().environment(store).presentationDetents([.large]) }
  }
  var bar: some View { Rectangle().fill(.white.opacity(0.14)).frame(width: 1, height: 26).padding(.horizontal, 14) }
  func num(_ n: String, _ l: String) -> some View {
    VStack(alignment: .leading, spacing: 1) {
      Text(n).font(.system(size: 19, weight: .bold, design: .rounded)).foregroundStyle(.white).contentTransition(.numericText())
      Text(l).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.55))
    }
  }
}

/// up to three mini cards fanned like a hand of cards; empty outlines when there are none yet
private struct MeFan: View {
  let cards: [Identity]
  var body: some View {
    ZStack {
      if cards.isEmpty {
        ForEach(0..<3, id: \.self) { k in
          RoundedRectangle(cornerRadius: 6, style: .continuous).stroke(.white.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            .frame(width: 74, height: 48).rotationEffect(.degrees(Double(k - 1) * 11), anchor: .bottom).offset(x: CGFloat(k - 1) * 16)
        }
      } else {
        ForEach(Array(cards.enumerated().reversed()), id: \.element.id) { k, i in
          let n = cards.count, c = Double(k) - Double(n - 1) / 2
          IdentityGlyph(identity: i, size: 15).foregroundStyle(.white).frame(width: 74, height: 48)
            .background(skinGradient(cardTint(i)), in: CardShape(sim: i.isPhone))
            .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
            .rotationEffect(.degrees(c * 11), anchor: .bottom)
            .offset(x: CGFloat(c) * 16, y: CGFloat(abs(c)) * 3)
        }
      }
    }
    .frame(width: 120, height: 64)
  }
}

private struct MeStars: View {
  var body: some View {
    Canvas { ctx, size in
      var g = SplitMix(seed: 7)
      for _ in 0..<38 {
        let x = g.next() * size.width, y = g.next() * size.height, r = 0.4 + g.next() * 1.1, a = 0.15 + g.next() * 0.45
        ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(a)))
      }
    }.allowsHitTesting(false)
  }
}

/// the 年报 strip: one slim line, the report's own sunset gradient
private struct MeReportStrip: View {
  let year: Int
  var body: some View {
    HStack(spacing: 12) {
      Text(String(year)).font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(Color(hex: "#241046"))
        .padding(.horizontal, 8).frame(height: 26).background(Color(hex: "#ffd60a"), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
      VStack(alignment: .leading, spacing: 1) {
        Text("星图年报").font(.system(size: 16, weight: .bold)).foregroundStyle(.white)
        Text(YearReport.inSeason() ? "这一年你在哪里留下了账号" : "这一年到现在").font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.8))
      }
      Spacer(minLength: 0)
      Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.8))
    }
    .padding(.horizontal, 16).frame(height: 62)
    .background(LinearGradient(colors: [Color(hex: "#3b1a7a"), Color(hex: "#c0306a"), Color(hex: "#ff8a00")], startPoint: .leading, endPoint: .trailing),
                in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
  }
}

/// the tab's content slides in like 卡包 / 全部 App; as a sheet nothing extra
private struct MeEnter: ViewModifier {
  let inTab: Bool
  func body(content: Content) -> some View { if inTab { content.tabContentEnter(3) } else { content } }
}


/// 3.0: switching the App 图标 several times in a row failed ("多次更换图标会失败"). iOS rejects a
/// setAlternateIconName that arrives while the previous change (and its system alert) is still in flight,
/// usually with "Resource temporarily unavailable", and the old code then put the picker back to a stale value.
/// Now calls go one at a time: taps while one is running only replace the pending target, the latest one wins,
/// and a failed call is retried twice after a short pause before the picker shows what is really on the icon.
@MainActor final class IconSwitcher {
  static let shared = IconSwitcher()
  private var busy = false
  private var target: String? = nil
  private var tries = 0
  private var done: ((String, Bool) -> Void)? = nil

  func request(_ name: String, done: @escaping (String, Bool) -> Void) {
    target = name; tries = 0; self.done = done
    if !busy { next() }
  }
  private var current: String { SettingsSheet.iconTag(UIApplication.shared.alternateIconName) }
  private func next() {
    guard let want = target else { return }
    if want == current { target = nil; done?(want, false); return }
    busy = true
    UIApplication.shared.setAlternateIconName(want.isEmpty ? nil : want) { err in
      let failed = err != nil
      Task { @MainActor in
        // give the system alert a moment to go before the next change
        try? await Task.sleep(nanoseconds: failed ? 800_000_000 : 350_000_000)
        IconSwitcher.shared.finished(want, failed: failed)
      }
    }
  }
  private func finished(_ want: String, failed: Bool) {
    busy = false
    if failed && target == want {
      tries += 1
      if tries > 2 { target = nil; done?(current, true); return }
    }
    next()
  }
}
