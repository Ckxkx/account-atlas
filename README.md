<p align="center"><img src="docs/logo-star.png" width="112" alt="账号星图"></p>
<h1 align="center">账号星图 · Atlas</h1>
<p align="center">这个邮箱注册过什么？那个手机号绑了哪些 App？一眼看清。</p>
<p align="center">网页 · iOS · 安卓 三端可用，iOS 用 SwiftUI、安卓用 Jetpack Compose 原生编写，数据加密同步互通</p>
<p align="center">
  <a href="https://huichen.dev/account-atlas/">在线使用</a> ·
  <a href="https://github.com/Ckxkx/account-atlas/releases/latest">下载 App（安卓 APK · iOS IPA）</a> ·
  备用下载：<a href="https://huichen.dev/downloads/Atlas.apk">APK</a> · <a href="https://huichen.dev/downloads/Atlas.ipa">IPA</a>
</p>

<p align="center">
  <img src="docs/wallet.gif" width="30%">
  <img src="docs/map.gif" width="30%">
  <img src="docs/theme.gif" width="30%">
</p>

> **源码公开**：完整源码和提交历史都在本仓库，欢迎[提 Issue](https://github.com/Ckxkx/account-atlas/issues)和 Pull Request。可以免费使用、修改和分享，但禁止商用和上架应用商店，具体见[许可](#许可)。
> 官方安装包只从本仓库 [Releases](https://github.com/Ckxkx/account-atlas/releases/latest) 和 [huichen.dev](https://huichen.dev/) 发布。App 永久免费，任何收费渠道都不是官方的。

## 它能做什么
- **卡包**：每个邮箱、手机号都是一张 Wallet 风格的卡，左右翻看，手机号做成 SIM 卡
- **点选添加**：内置 100+ 常用网站和 App（官方图标），多选后再选用哪个邮箱或手机号，同一网站可记多个账号名
- **关系图**：左边身份、右边 App，自动连线；点一张卡片，连着的 App 排到它旁边，双击只看它和它连着的 App
- **深色 / 浅色**：从按钮扩散开的圆形切换
- **隐私模式**：号码和账号名一键打码，截图分享也安心
- **密码（App 版）**：可以给网站与 App 存一个密码，放在这台设备的系统钥匙串里（iOS Keychain / Android Keystore），查看和复制都要先验证面容 / 指纹或锁屏密码，复制 30 秒后自动清除；开启加密同步后，会用同步密码端到端加密、单独存一份到你自己的同步空间，换手机或在 iOS / 安卓之间都能带过去（网页版不读取）；不备份、不导出
- **加密同步（可选）**：数据用你的同步密码在本地 AES-GCM 加密后，存进你自己的 Gitee（国内直连）或 GitHub 私密 Gist
- 拖动排序、撤销删除、JSON 导入导出、离线可用

## 下载
最新版在 [Releases](https://github.com/Ckxkx/account-atlas/releases/latest)，同一个版本里有两个文件：
- **Atlas.apk**：安卓（Android 8.0+）原生版，下载后直接安装；以后的版本签名相同，覆盖安装，数据保留
- **Atlas.ipa**：iOS 原生版（未签名），用 SideStore / 爱思助手 / Sideloadly 等自签后安装

GitHub 下载慢的话，可以从 huichen.dev/downloads 下载：[Atlas.apk](https://huichen.dev/downloads/Atlas.apk) · [Atlas.ipa](https://huichen.dev/downloads/Atlas.ipa)。只认这两个地方，别处的都不是官方包。

## 不想自签？用网页版装到桌面（PWA）
网页版本身就能“安装”成 App：有桌面图标，全屏打开没有地址栏，断网也能用。

**iPhone / iPad**
1. 用 **Safari** 打开 https://huichen.dev/account-atlas/
2. 点「分享」按钮（方框加向上的箭头；iOS 26 先点右下角「⋯」）
3. 往下滑，选「添加到主屏幕」，再点「添加」

**安卓**
1. 用 Chrome 或 Edge 打开同一个网址
2. 右上角「⋮」→「添加到主屏幕」或「安装应用」

数据存在这台设备的浏览器里，换手机前记得用「加密同步」或「导出」备份。

## 隐私
数据默认只存在你自己的设备上，没有任何服务器。开启同步时，云端只有加密后的文件。

**关于密码**：网页端和备份导出永远不含密码。iOS / 安卓 App 内可以选择把某个网站的密码存在本机系统钥匙串（iOS Keychain / Android Keystore），查看要面容 / 指纹或锁屏密码解锁。开着加密同步时，密码会用同步密码（AES-GCM）加密后存进同步空间里单独的文件（Gist 用另一个私有 Gist 里的 `atlas.pw.enc.json`，WebDAV 用 `AccountAtlas/atlas.pw.enc.json`），云端没有明文，网页版不读也不会改它；新设备开同步后自动出现，修改和删除也会同步。升级前就存好的密码，需要在旧设备的 设置 › 加密同步 里点「把本机的 N 个密码加入同步」验证一次才会上传。删除这条记录或「清空全部数据」时一起删除。

## 三个版本
| | 网页版 | iOS 原生版 | 安卓原生版 |
|---|---|---|---|
| 技术 | 纯 HTML/CSS/JS，零依赖 | SwiftUI，iOS 17+ | Kotlin + Jetpack Compose，Android 8.0+ |
| 安装 | 打开网址，Safari「添加到主屏幕」 | 从 Releases 下载 IPA，用 SideStore / 爱思助手 / Sideloadly 等自签安装 | 从 Releases 下载 APK 直接安装 |
| 代码 | 根目录 `index.html` `app.js` `styles.css` | `native/` | `android/` |

三个版本的数据格式相同，可以通过同步或 JSON 互通。

## 自己运行 / 构建
- 网页版：`python3 -m http.server 8080`，打开 `http://localhost:8080`
- 安卓版：`cd android && ./gradlew assembleRelease`（JDK 17 + Android SDK）；没有配置签名密钥（`ATLAS_KEYSTORE`）时会自动用调试密钥签名。启动图标的源文件是 `android/icon-src/icon-star-1024.png`（「星轨」，可选的「经典」图标是 `icon-classic-1024.png`），换图后重新构建即可
- iOS 版：需要 macOS + Xcode，用 `swiftc` 编译 `native/*.swift`，步骤见 `.github/workflows/ios.yml`
- 推送到 `main` 后，GitHub Actions 只做构建检查：`web.yml` 部署网页版，`android.yml` / `ios.yml` 构建 APK 和 IPA（放在 Actions 产物里，不发 Release）。发版只在打版本标签时进行，规则见 [RELEASING.md](RELEASING.md)

二次创作或自己打包发布时，请把 Logo 和应用图标换成你自己的（见[许可](#许可)）。

## 参与
发现 bug、想要新功能，欢迎[提 Issue](https://github.com/Ckxkx/account-atlas/issues)；代码改进欢迎直接提 Pull Request。

## 请我吃包花生米
觉得好用的话，可以用微信扫码赞赏，随意就好。

<p align="center"><img src="docs/wechat-reward.jpg" width="240" alt="微信赞赏码"></p>

## Star History
<a href="https://www.star-history.com/#Ckxkx/account-atlas&Date">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="https://api.star-history.com/svg?repos=ckxkx/account-atlas&type=Date&theme=dark" />
    <source media="(prefers-color-scheme: light)" srcset="https://api.star-history.com/svg?repos=ckxkx/account-atlas&type=Date" />
    <img alt="Star History Chart" src="https://api.star-history.com/svg?repos=ckxkx/account-atlas&type=Date" />
  </picture>
</a>

## 许可
采用[《账号星图 Atlas 非商业许可协议 1.0》](LICENSE)，版权所有 © 2026 Ckxkx（阿chen）。
- ✅ 可以：下载使用、学习、修改、二次创作，并免费分享源码或安装包（GitHub、个人网站、网盘等）
- ⚠️ 条件：分享改版时必须同样采用本协议、公开完整源码、注明改动，保留版权和许可声明，并换成你自己的 Logo 和图标
- ❌ 禁止：任何商用（收费、内购、广告、打包进付费产品或服务等），以及上架任何应用商店（App Store、Google Play、各安卓商店等，免费也不行）
- ❌ 例外：项目自己的 Logo 和应用图标（`logo.svg`、`icon.png`、`icon-512.png`、安卓 `android/icon-src/` 里的图标源文件及生成的启动图标、iOS `AppIcon`）不在许可范围内，保留所有权利
- `icons/` 下的第三方网站、App 图标归各自所有者
- 提交 PR 即表示同意你的贡献按本协议授权，并允许作者以其他条款使用

需要商用或上架授权请[联系作者](https://github.com/Ckxkx/account-atlas/issues)。详见 [NOTICE](NOTICE.md)。v3.0.1 及更早的版本仍适用发布时附带的 GPL-3.0。
