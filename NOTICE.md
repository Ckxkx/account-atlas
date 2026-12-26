# NOTICE · 账号星图 Atlas

Copyright (C) 2026 Ckxkx (阿chen) — https://github.com/Ckxkx/account-atlas

## Code and other content: Non-Commercial License / 代码及其他内容：非商业许可

The code and other content are licensed under the Account Atlas Non-Commercial
License 1.0 (see [LICENSE](LICENSE)): free to use, modify and share for
non-commercial purposes; no commercial use and no app-store publishing, even
for free. Provided WITHOUT ANY WARRANTY.

本项目代码及其他内容采用《账号星图 Atlas 非商业许可协议 1.0》（见 [LICENSE](LICENSE)）：
可以免费下载使用、修改和分享改版（须同协议、公开源码），但禁止任何商业用途，
禁止上架任何应用商店（免费也不行）。

## BRAND ASSETS — not covered by the license, all rights reserved / 品牌素材：不在许可范围内，保留所有权利

The project's own logo and app icons are **not** licensed under the project license or any
other license. Copyright (C) 2026 Ckxkx (阿chen). All rights reserved.
They may not be used, in original or modified form, in forks, derivatives or
redistributed builds:

| Path | What it is |
|---|---|
| `logo.svg` | Web logo / favicon |
| `icon.png`, `icon-512.png` | Web app / PWA icons, README logo |
| `android/icon-src/icon-star-1024.png`, `android/icon-src/icon-star.svg`, `docs/logo-star.png` | 「星轨」 logo / Android launcher icon source |
| `android/icon-src/icon-classic-1024.png` | 「经典」 (old 星图) Android launcher icon source |
| `res/mipmap-*/ic_launcher*`, `res/drawable-nodpi/atlas_*` (generated at build time from the files above) | Android launcher / in-app icons |
| `ios/Assets.xcassets/AppIcon*.appiconset/`, `LaunchIcon*.imageset/`, `LogoStar.imageset/` | iOS app icons, launch and in-app logo |
| `docs/wechat-reward.jpg` | The author's personal WeChat reward QR code |

This also covers any copy, resized or recoloured version of these files,
wherever it appears. Forks and derivatives must replace them with their own
logo and icons, and must not present themselves as the official 账号星图 / Atlas.
Official packages are published only from this repository's Releases and huichen.dev.

二次创作或分发时，请把上表中的文件换成你自己的 Logo 和图标，不要以官方版名义发布。
官方安装包只从本仓库 Releases 和 huichen.dev 发布。

## Third-party icons / 第三方图标

The website and app icons under `icons/` (e.g. `icons/github.com.png`) used by
the presets are trademarks and artwork of their respective owners. They are
used only to identify those services and are not covered by this project's license.
`icons/` 下的各网站、App 图标归各自所有者，不在本项目许可范围内。

## Animated avatars / 动态头像

`avatars/` holds animated emoji from Google's Noto Emoji animation set
(https://googlefonts.github.io/noto-emoji-animation/), licensed CC BY 4.0
(https://creativecommons.org/licenses/by/4.0/). They were resized to 128 px animated WebP.
`avatars/` 中的动态表情来自 Google Noto Emoji 动画，按 CC BY 4.0 许可使用，已缩放为 128 px 动态 WebP。
The iOS app bundles them as `avatars/`, the Android app as `assets/avatars/` (copied at build time, unchanged).
iOS 和安卓 App 原样打包这些文件（安卓在构建时复制到 `assets/avatars/`）。

## Earlier releases / 早期版本

v3.0.1 and all earlier releases (and their source code) remain under the
GNU GPL v3.0 they shipped with. The non-commercial license applies to later commits and releases.
v3.0.1 及更早已发布的版本（含源代码）继续适用发布时附带的 GPL-3.0；之后的提交和版本适用非商业许可。
