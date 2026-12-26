import SwiftUI
import UniformTypeIdentifiers

struct CSVImportView: View {
  @Environment(Store.self) private var store
  @State private var choosing = false
  @State private var reading = false
  @State private var saving = false
  @State private var visible = false
  @State private var rows: [CSVLogin] = []
  @State private var plan: PasswordCSV.Plan? = nil
  @State private var status: String? = nil

  var body: some View {
    Form {
      Section {
        Button { choosing = true } label: { Label("选择 CSV 文件", systemImage: "doc") }
          .disabled(reading || saving || store.sandbox)
        if reading { ProgressView("正在读取…") }
      } footer: {
        Text("支持 KeePass、KeePassXC、Bitwarden、1Password 和浏览器导出的登录 CSV。文件通常含有明文密码，请妥善处理原文件。")
      }
      if let plan {
        Section {
          LabeledContent("新增账号", value: String(plan.accounts.count))
          LabeledContent("附带密码", value: String(plan.passwords.count))
          LabeledContent("重复跳过", value: String(plan.skipped))
          if saving { ProgressView("正在导入…") }
          else { Button("导入账号") { save(plan) }.disabled(plan.accounts.isEmpty || store.sandbox) }
        } footer: {
          Text("账号会追加到「全部 App」。密码保存在系统钥匙串中，开启加密同步时随密码库同步。")
        }
      }
      if let status { Section { Text(status).foregroundStyle(.secondary) } }
    }
    .navigationTitle("导入密码 CSV").navigationBarTitleDisplayMode(.inline)
    .navigationBarBackButtonHidden(saving)
    .onAppear { visible = true }
    .onDisappear { visible = false; rows = []; plan = nil }
    .onChange(of: store.data.accounts) { if !saving && !rows.isEmpty { updatePlan() } }
    .fileImporter(isPresented: $choosing, allowedContentTypes: [.commaSeparatedText, .tabSeparatedText, .plainText, .data]) { result in
      if case .success(let url) = result { read(url) }
    }
  }

  private func read(_ url: URL) {
    reading = true; status = nil; rows = []; plan = nil
    Task {
      let parsed = await Task.detached(priority: .userInitiated) { () -> Result<[CSVLogin], Error> in
        Result {
          let scoped = url.startAccessingSecurityScopedResource()
          defer { if scoped { url.stopAccessingSecurityScopedResource() } }
          let file = try FileHandle(forReadingFrom: url)
          defer { try? file.close() }
          var data = Data()
          while let part = try file.read(upToCount: 8192), !part.isEmpty {
            guard data.count + part.count <= PasswordCSV.maxBytes else { throw PasswordCSV.Failure.tooLarge }
            data.append(part)
          }
          return try PasswordCSV.parse(data)
        }
      }.value
      reading = false
      guard visible else { return }
      switch parsed {
      case .success(let parsedRows): rows = parsedRows; updatePlan()
      case .failure(let error): status = (error as? PasswordCSV.Failure)?.errorDescription ?? "文件读不出来，请重新选择"
      }
    }
  }

  private func updatePlan() {
    let presets = Presets.all + Presets.directory
    plan = PasswordCSV.plan(rows, existing: store.data.accounts) { login in
      let match = presets.first { $0.name.caseInsensitiveCompare(login.name) == .orderedSame }
        ?? presets.first { !login.domain.isEmpty && cleanDomain($0.domain) == login.domain }
      return store.catOr(match?.category ?? OTHER_CAT)
    }
  }

  private func save(_ plan: PasswordCSV.Plan) {
    guard !saving, !store.sandbox, !plan.accounts.isEmpty else { return }
    saving = true; status = nil
    let existing = store.data.accounts
    Task {
      defer { saving = false }
      if !plan.passwords.isEmpty {
        guard AppLock.available() else { status = "请先在系统设置中设置锁屏密码，再导入密码"; return }
        guard await AppLock.shared.authenticate("导入密码") else { status = "验证未完成，可以重试"; return }
      }
      guard visible, !store.sandbox else { return }
      let passwords = plan.passwords
      let error = await Task.detached(priority: .userInitiated) { () -> String? in
        var written: [String] = []
        for (id, password) in passwords {
          if let error = PwKeychain.store(id, password) {
            written.forEach { PwKeychain.remove($0) }
            return error
          }
          written.append(id)
        }
        return nil
      }.value
      if let error { if visible { status = error }; return }
      guard visible, !store.sandbox, store.data.accounts == existing else {
        for id in plan.passwords.keys { PwKeychain.remove(id) }
        if visible { status = "账号列表有变动，请重新确认导入数量"; updatePlan() }
        return
      }
      store.unhideApps(plan.accounts.map(\.name))
      store.mutate { $0.accounts.append(contentsOf: plan.accounts) }
      PwSync.noteSaved(plan.passwords)
      let passwordIDs = Array(plan.passwords.keys)
      let message = "已导入 \(plan.accounts.count) 条账号"
      store.show(message, action: "撤销") { [weak store] in
        guard let store else { return }
        store.undo()
        let removed = passwordIDs.filter { store.account($0) == nil }
        removed.forEach { PwKeychain.remove($0) }
        PwSync.noteDeleted(removed)
      }
      rows = []; self.plan = nil; status = message
    }
  }
}
