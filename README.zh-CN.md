# Digital Paper Manager

<p align="center"><img src="assets/app-icon.png" width="160" alt="Digital Paper Manager 应用图标"></p>

[English](README.md) | 简体中文

Digital Paper Manager 是面向 **Sony DPT-RP1** 的开源局域网无线文档管理器，同时提供 **macOS** 与 **iOS（iPhone / iPad）** 两个客户端，无需安装 Sony 官方软件即可在局域网内管理文件夹和无线收发 PDF。

> 本项目是独立社区开源项目，并非 Sony 官方产品，与 Sony 无关联，也未获得 Sony 的背书。

## 平台概览

| | macOS 版 | iOS 版（iPhone / iPad） | Docker MCP Server（AI Agent 集成） |
|---|---|---|---|
| **源码位置** | 仓库根目录 | [`ios/`](ios/README.md) | [`mcp/`](mcp/README.md) |
| **技术栈** | Electron + 内置 `dptrp1` CLI（[`janten/dpt-rp1-py`](https://github.com/janten/dpt-rp1-py)） | 原生 SwiftUI + 纯 Swift 协议层 `DPTCore`（不内嵌 Electron/Python） | Python + `FastMCP`（Streamable HTTP）+ `dpt-rp1-py` |
| **系统要求** | Apple Silicon Mac（arm64） | iOS 17.0+，源码构建需 Xcode 与 XcodeGen | Docker（GHCR 自动发布 `linux/arm64` & `linux/amd64`） |
| **凭据存储** | 本机 `~/.dptrp1/`（`deviceid.dat`、`privatekey.dat`） | iOS Keychain（仅本机）+ 首次连接信任（TOFU）证书固定 | 只读挂载 `~/.dptrp1/`（直接复用现有配对凭据） |
| **平台特色** | Finder 拖入上传、macOS 原生 File Promise 一次拖出下载 | Quick Look 预览/分享 PDF、从微信/文件等 App 发送 PDF 并自选目标文件夹 | 通过 Hermes / Claude / Cursor 直接发送本地 PDF、在线 PDF 链接（如 arXiv）或 Base64 到电子纸 |

## 功能特性

### macOS 与 iOS 共同支持
- **自动发现设备**：通过 Bonjour/mDNS 自动发现 DPT-RP1 并保存变化后的 IP，也支持手动输入 IP
- **内置配对向导**：引导完成首次 Wi-Fi 配对与 PIN 码校验
- **完整文件夹与 PDF 管理**：浏览、新建、重命名和删除文件夹；上传、下载和删除 PDF
- **删除保护**：所有删除操作均需二次确认，防止误删
- **中英文界面**：默认跟随系统语言

### macOS 版特色
- 发行版自带打包好的 `dpt-rp1-py` 运行环境，无需另外安装 Python、pipx 或后台服务（也可在设置中指定外部 `dptrp1` 路径）
- 支持从 Finder 一次拖入 PDF 上传，并通过 macOS 原生 File Promise 一次拖出下载到 Finder，无需预下载缓存
- 支持序列号辅助发现，重新配对前自动备份 `~/.dptrp1/` 凭据，失败时自动恢复

### iOS 版特色（iPhone / iPad）
- 用纯 Swift 实现电子纸配对（DH / PBKDF2 / HMAC / AES / RSA-2048）与 HTTPS REST 协议（`DPTCore`）
- 点击任意 PDF 即可下载并用系统 **Quick Look** 预览、转发或存到「文件」
- **从其他 App 发送 PDF**：在微信、文件等 App 中选择「用其他应用打开 → 电子纸」，可浏览并选择电子纸上的任意目标文件夹上传
- **导入 Mac 凭据**：支持从「文件」App 直接导入 Mac 上 `~/.dptrp1/` 中的 `deviceid.dat` 和 `privatekey.dat`

> 目前仅在 Sony DPT-RP1 上完成验证，其他 Digital Paper / Quaderno 型号尚未验证。

---

## macOS 版

### 安装与 Gatekeeper 说明

从 GitHub Releases 下载 ZIP，解压后将 **Digital Paper Manager.app** 移入「应用程序」。本地发行版采用 ad-hoc 签名，**未经 Apple 公证**；首次启动时可能需要在 Finder 中按住 Control 点击应用并选择「打开」。

### 从源码构建

```bash
npm install
npm test
npm run build:mac
```

源码构建需要 Node.js/npm、Python 3、Xcode Command Line Tools、Node N-API 头文件和网络连接（仅构建时需要，目标 Mac 不需要）。构建产物输出到 `dist/Digital Paper Manager.app`。

运行 `npm run release:zip` 可在本地生成 `dist/Digital-Paper-Manager-mac-arm64.zip` 供手动上传至 GitHub Releases，脚本不会自动发布。

---

## iOS 版（iPhone / iPad）

详细说明见 [`ios/README.md`](ios/README.md)。

### 方式一：通过 SideStore / AltStore 源直接安装（无需 Mac 和 Xcode）

> **为什么不上架 App Store？** Apple 开发者计划每年需要 **\$99（约 700 元人民币/年）** 的年费，哪怕只是想免费分享一个零广告、零收费的开源小工具，也必须年年交这笔钱。对于只想“用爱发电”发布免费 App 的独立开发者来说，这个门槛实在太贵了。因此目前选择通过 SideStore / AltStore 开源订阅源免费分发未签名 `.ipa`，既省去高昂年费，也能自动推送更新。

1. 在 iPhone / iPad 上安装 [SideStore](https://sidestore.io/)（或 [AltStore](https://altstore.io/)）。
2. 打开 **SideStore → Sources → 右上角 `+`**，粘贴本仓库的订阅源地址：
   ```text
   https://raw.githubusercontent.com/vrpolice/DPT-RP1-Digital-Paper-document-manager/main/sidestore-source.json
   ```
3. 在源中找到 **Digital Paper**，点击安装即可；后续发布新版本时 SideStore 会自动提示更新。
4. 使用免费 Apple ID 安装的应用需要每 7 天续签一次（连着 Wi-Fi 打开 LocalDevVPN 点一下刷新即可，也可以用 iPhone 自带的「快捷指令 → 自动化」配成每周自动续签）。

> GitHub Releases 中发布的 `.ipa` 由 GitHub Actions 自动编译为**未签名包**，不含任何个人 Apple ID、证书或描述文件；安装时由 SideStore / AltStore 使用你自己的 Apple ID 在本地签名。

### 方式二：使用 Xcode 从源码编译

#### 环境准备
- 完整版 **Xcode**（包含 iOS 17.0+ SDK）
- **XcodeGen**（`brew install xcodegen`）
- Apple ID（免费个人账号即可安装到自己的 iPhone/iPad 上使用；如需通过 TestFlight 或 App Store 分发，则需要付费 Apple Developer 账号）

#### 生成工程并安装到真机

```bash
cd ios
xcodegen generate
open DigitalPaperManager.xcodeproj
```

1. 在 Xcode 中选中 **DigitalPaperManager** target → **Signing & Capabilities** → 选择你的 Team。如果默认 Bundle ID（`com.vrpolice.digital-paper-manager`）被占用，请改为自定义唯一标识。
2. 用数据线连接 iPhone/iPad，在设备上开启 **设置 → 隐私与安全性 → 开发者模式**，按 **⌘R** 编译运行。
3. 首次启动前，在设备的 **设置 → 通用 → VPN 与设备管理** 中信任开发者证书；首次连接局域网时弹窗请点 **允许**。

> `ios/DigitalPaperManager.xcodeproj` 已被 `.gitignore` 忽略，你在 Xcode 中配置的个人签名与 Team ID 不会被提交到仓库。

### 从微信等 App 发送 PDF
在微信里打开 PDF → 点右上角 **`...`** → **用其他应用打开** → 往右滑（或点 **更多**）选择 **电子纸**，App 会弹出目标文件夹列表，选好文件夹点 **上传** 即可。

---

## Docker MCP Server（Hermes / AI Agent 集成）

详细说明见 [`mcp/README.md`](mcp/README.md)。

[`mcp/`](mcp/) 目录提供了一个常驻型 Streamable HTTP MCP Server，并通过 GitHub Actions 自动发布双架构 Docker 镜像（`ghcr.io/vrpolice/dpt-rp1-mcp:latest`）。可直接接入 **Hermes Agent**、Claude、Cursor 等支持 MCP 的客户端，复用本机 `~/.dptrp1/` 凭据，在对话中直接把本地 PDF 或在线 PDF/arXiv 链接发送到电子纸。

```bash
cd mcp
cp .env.example .env
docker compose pull && docker compose up -d
```

---

## 连接、配对与网络说明

### 首次配对
1. 确保 Mac / iPhone 与电子纸连接在同一个 Wi-Fi 局域网下。
2. 在电子纸上**关闭再重新打开 Wi-Fi**（自动发现与配对窗口通常只开放几分钟）。
3. 打开 App 的 **设置**，搜索局域网设备（或手动输入设备 IP），启动配对。
4. 输入电子纸屏幕上显示的 PIN 码即可完成。

### Mac 与 iPhone 同时使用
部分固件支持多客户端同时配对；如果一端新配对导致另一端认证失败，建议让两端共用同一套凭据：把 Mac 上 `~/.dptrp1/` 里的 `deviceid.dat` 和 `privatekey.dat` 复制到 iCloud 云盘/「文件」App，再在 iOS 版的 **设置 → 从 Mac 导入凭据** 中同时选中这两个文件。

### 企业网络限制
公司或校园 Wi-Fi 可能屏蔽 mDNS 或开启客户端隔离。自动发现失败时请手动输入设备 IP；若仍无法连接，需要网络管理员允许局域网内设备互访。

---

## 隐私与安全

- **纯本地局域网通信**：所有文件传输与设备交互仅在局域网内进行，不包含任何统计、追踪、广告或远端服务器。
- **凭据保护**：
  - macOS 版将配置与凭据仅保存在 `~/.dptrp1/`；
  - iOS 版将凭据存储在系统 Keychain（`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`），并在首次成功连接时固定设备证书（TOFU）。
- **切勿公开凭据**：提交 Issue 时请勿附上 `*.dat` 文件、配置内容、日志或包含设备信息的截图。

---

## 故障排查

- **无法发现设备**：在电子纸上重新开关 Wi-Fi 后尽快重试，或手动填写当前 IP。
- **认证失败**：确认 `deviceid.dat` 与 `privatekey.dat` 来自同一次成功配对，或重新配对。
- **iOS 提示证书变化**：如果更换或重置了电子纸，请在设置中点击「忘记此设备」后重新配对。
- **企业网络连不上**：检查是否屏蔽了 mDNS 或开启了客户端隔离。
- **macOS Gatekeeper 阻止打开**：在 Finder 中按住 Control 点击应用并选择「打开」。

---

## 开发与测试

- **macOS 测试**：
  ```bash
  npm test
  ```
  测试使用保留地址 `192.0.2.10` 与虚构序列号 `5000000`，不会连接真实设备。
- **iOS 协议与加密自检**（DH 密钥交换、PBKDF2、HMAC、AES Key Wrap、RSA PEM 签名、响应解析）：
  ```bash
  cd ios/DPTCore
  swift run DPTCoreChecks
  ```

---

## 致谢与许可证

感谢 [janten/dpt-rp1-py](https://github.com/janten/dpt-rp1-py) 与 [Electron](https://www.electronjs.org/)。macOS 版以独立进程调用 `dptrp1`，发行版第三方许可证位于 `Contents/Resources/dptrp1/THIRD_PARTY_LICENSES/`；iOS 版使用 Swift 独立实现了通信协议。

本项目及 `assets/` 中的原创应用图标均以 [MIT License](LICENSE) 发布。该图标未使用 Sony 标志或 Sony 专有美术资源。Sony 和 Digital Paper 是各自权利人的商标。本项目不含 Sony 官方固件或专有资源，并非 Sony 官方产品。
