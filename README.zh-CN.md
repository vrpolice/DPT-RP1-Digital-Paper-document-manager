# Digital Paper Manager

<p align="center"><img src="assets/app-icon.png" width="160" alt="Digital Paper Manager 应用图标"></p>

[English](README.md) | 简体中文

Digital Paper Manager 是面向 Sony DPT-RP1 的 macOS 文档管理器。应用基于 Electron，并内置由 [`dpt-rp1-py`](https://github.com/janten/dpt-rp1-py) 构建的 `dptrp1` CLI 与设备通信。

> 本项目是社区开源项目，并非 Sony 官方产品，与 Sony 无关联，也未获得 Sony 的背书。

## 功能

- 启动时通过 Bonjour/mDNS 自动发现 DPT-RP1 并更新变化后的 IP，也可手动输入设备 IP 或序列号辅助发现
- 中英文界面；首次启动跟随 macOS 语言，并可在设置中切换
- 引导首次配对，并使用本机 `deviceid.dat` 与 `privatekey.dat` 完成认证
- 浏览、新建和删除设备文件夹
- 上传、下载和删除 PDF；所有删除操作均需二次确认
- 支持从 Finder 拖入 PDF 上传，并通过 macOS 原生 File Promise 一次拖出下载
- 读取和保存 `~/.dptrp1/config`
- 针对企业网络、缺少命令或凭据提供清晰提示

## 系统要求与安装

- Apple Silicon Mac（arm64）
- Sony DPT-RP1；其他型号未经验证
- 发行版无需另外安装 Python、pipx、后台服务或辅助脚本

从 GitHub Release 下载 ZIP，解压后将应用移入“应用程序”。应用采用 ad-hoc 签名，**未经 Apple 公证**；首次启动可能需要在 Finder 中按住 Control 点击并选择“打开”。

## 从源码构建

```bash
npm install
npm test
npm run build:mac
```

源码构建需要 Node.js/npm、Python 3、Xcode Command Line Tools、Node N-API 头文件和网络连接。Python 用于构建固定版本的 CLI，Objective-C++ 用于构建 macOS 原生 File Promise 组件；目标 Mac 不需要这些构建工具。产物为 `dist/Digital Paper Manager.app`；运行 `npm run release:zip` 可创建本地 ZIP，但不会自动发布。

## 连接与配对

App 启动时优先通过 Bonjour/mDNS 自动发现设备并保存变化后的 IP。自动发现通常只在设备重新开启 Wi-Fi 后的几分钟内有效；失败时会回退到已保存 IP，也可以在“设置”中手动填写地址或序列号。

缺少凭据时选择“配对新设备”，输入设备屏幕显示的配对码。配对码不能反向查询 IP。重新配对前会备份现有凭据，失败时恢复原文件。

企业网络可能屏蔽 mDNS 或启用客户端隔离。此时请手动输入设备 IP；若仍不可达，需要网络管理员允许设备间通信。

## 文件管理、隐私与安全

应用支持浏览文件夹、新建/删除文件夹，以及上传、下载和删除 PDF。除 `Document` 根目录外，可右键点击文件夹并选择“重命名”；应用会校验名称、防止同级重名，并在设备端核验结果。所有删除操作都需要二次确认。

可将 Finder 中的 PDF 一次拖到当前文件夹或侧栏中的指定文件夹上传。设备 PDF 也可以一次拖到 Finder：macOS 通过原生 File Promise 在放下时提供目标位置，App 随后直接下载到该位置，不需要预下载缓存或第二次拖动。

配置和凭据仅保存在 `~/.dptrp1/`，不会打包进 App 或仓库。本项目不包含用户凭据、设备密钥、设备文档列表、Sony 固件或 Sony 专有资源。

## 故障排查

- **无法发现设备**：重新开启设备 Wi-Fi 后尽快重试，或手动填写当前 IP。
- **缺少凭据**：在设置中选择“配对新设备”。
- **认证失败**：确认 `deviceid.dat` 与 `privatekey.dat` 来自同一次成功配对。
- **企业网络**：检查 mDNS 和客户端隔离策略。

## 开发、致谢与许可证

`npm test` 使用保留地址 `192.0.2.10` 和虚构序列号 `5000000`，不会连接真实设备。真实设备测试仅应执行自动发现、`list-folders`、`list-documents` 和界面加载。

### iPhone 和 iPad

原生 SwiftUI 实现的 iPhone / iPad 版本位于 [`ios/`](ios/README.md)。它直接用 Swift 实现了电子纸配对与 HTTPS 协议（不内嵌 Electron 或 Python），支持 Bonjour 自动发现、Keychain 凭据存储、首次连接信任（TOFU）证书固定、文件夹与 PDF 管理、Quick Look 预览、从微信等其他 App 选择目标文件夹上传 PDF，以及中英文界面。

感谢 [janten/dpt-rp1-py](https://github.com/janten/dpt-rp1-py) 与 [Electron](https://www.electronjs.org/)。发行版第三方许可证位于 App 的 `Contents/Resources/dptrp1/THIRD_PARTY_LICENSES/`。

本项目及 `assets/` 中的原创应用图标均以 [MIT License](LICENSE) 发布。该图标未使用 Sony 标志或 Sony 专有美术资源。Sony 和 Digital Paper 是各自权利人的商标。本项目不是 Sony 官方产品，与 Sony 无关联或背书。
