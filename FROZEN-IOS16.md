# ios16 分支：冻结，不再更新

这是账号星图 3.0.1 的 iOS 16 专用版，一次性构建，**以后不更新**。

- 不要把 dev/main 合并进来，也不要把这个分支合并到 dev/main。
- 不要从这里发版本（release.yml 已删除），App 内不检查更新。
- 唯一的 CI 是 `.github/workflows/ios.yml`（只在本分支运行，产出 Atlas-iOS16-ipa）。
- 正式版继续以 iOS 17 为最低版本，在 dev/main 上开发。
