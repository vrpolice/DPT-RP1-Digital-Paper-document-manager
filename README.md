# Digital Paper Manager

Digital Paper Manager 是面向 Sony DPT-RP1 的 macOS 文档管理器。应用基于 Electron，并内置由 [`dpt-rp1-py`](https://github.com/janten/dpt-rp1-py) 构建的 `dptrp1` CLI 与设备通信。

> 本项目是社区开源项目，并非 Sony 官方产品，与 Sony 无关联，也未获得 Sony 的背书。

## 功能

- 启动时通过 Bonjour/mDNS 自动发现 DPT-RP1 并更新变化后的 IP，也可手动输入设备 IP 或序列号辅助发现
- 引导首次配对，并使用本机 `deviceid.dat` 与 `privatekey.dat` 完成认证
- 浏览、新建和删除设备文件夹
- 上传、下载和删除 PDF；所有删除操作均需二次确认
- 读取和保存 `~/.dptrp1/config`
- 针对企业网络、缺少命令或凭据提供中文提示

## 截图

截图将在后续 Release 中补充。仓库不包含可能泄露设备或文档信息的 QA 截图。

## 系统要求与支持设备

- Apple Silicon Mac（当前构建脚本输出 arm64 应用）
- macOS 及 Node.js/npm
- Sony DPT-RP1；其他 Digital Paper 型号未经验证
- 安装发行版 App 时不需要另外安装 Python、pipx、后台服务或辅助脚本

发行版内置固定上游提交构建的 `dptrp1`、Python 运行时及所需 Python 包。设置中仍可指定外部 `dptrp1` 作为高级覆盖选项。应用不包含 Sony 固件。

## 安装与 Gatekeeper

从 GitHub Release 下载 ZIP，解压后将应用移入“应用程序”。本地构建采用 ad-hoc 签名，**未经 Apple 公证**；首次启动可能需要在 Finder 中按住 Control 点击应用并选择“打开”。

## 从源码构建

```bash
npm install
npm test
npm run build:mac
```

源码构建还需要 Python 3 和网络连接，以安装固定版本的 PyInstaller 并从上游固定提交构建 CLI；这些只属于构建依赖，目标 Mac 不需要安装。构建缓存位于被 Git 忽略的 `.bundled-tools/`。

产物位于 `dist/Digital Paper Manager.app`，业务代码封装在 `app.asar`，独立 CLI 位于 App 的 Resources 中。可用 `npm run release:zip` 在本机创建 arm64 ZIP；该命令不会上传或发布任何内容。

## 首次连接与配对

配置文件不存在时应用仍可启动。打开“设置”，选择以下方式之一：

1. 保持设备唤醒，关闭后重新开启 Wi-Fi，再点击“查找设备”。Bonjour/mDNS 的发现窗口通常只有几分钟。
2. 自动发现失败时，直接填写设备当前 IP。
3. 可填写序列号帮助自动发现锁定目标；配对码本身不能反向查询 IP。
4. 缺少凭据时选择“配对新设备”，按提示输入设备屏幕显示的配对码。

如果现有凭据有效，无需重新配对。重新配对会先为已有凭据创建带时间戳的备份；失败时应用恢复原凭据，不会用不完整结果覆盖它们。

## 企业网络限制

企业 Wi-Fi 可能屏蔽 mDNS，或通过客户端隔离阻止 Mac 与设备互访。此时请手动输入设备 IP；若 IP 仍不可达，需要网络管理员允许同一网络内的设备通信。

## 文件夹与文档管理

连接成功后可浏览文件夹、上传或下载 PDF。应用只将 `list-documents` 中以 `.pdf` 结尾的设备路径显示为文档。删除文档或文件夹前都会显示确认对话框；请注意设备端删除通常无法撤销。

## 隐私

凭据和配置仅保存在用户目录下的 `~/.dptrp1/`，不会复制进应用或仓库。本项目不包含用户凭据、设备密钥、设备文档列表、Sony 官方固件或 Sony 专有资源。请勿将 `*.dat`、配置内容、日志或含设备信息的截图提交到 issue。

## 故障排查

- **未找到 dptrp1**：发行版应已内置该命令；请重新安装完整 App。源码开发模式也可在设置中填写外部命令路径。
- **缺少凭据**：在设置中选择“配对新设备”。
- **无法发现设备**：重新开启设备 Wi-Fi 后尽快重试，或填写 IP；检查企业网络限制。
- **认证失败**：确认 `deviceid.dat` 和 `privatekey.dat` 属于同一次成功配对。
- **Finder 启动失败**：确认使用完整的 `dptrp1` 路径，并按 Gatekeeper 步骤首次打开。

## 开发与测试

运行 `npm test`。测试使用文档保留地址 `192.0.2.10` 和虚构序列号 `5000000`，不会连接真实设备。真实设备验证应仅限自动发现、`list-folders`、`list-documents` 和界面加载；不要用测试执行上传、删除或重新配对。

## GitHub Release

维护者可运行 `npm run release:zip` 创建 `dist/Digital-Paper-Manager-mac-arm64.zip`，检查签名与内容后手动上传到 GitHub Release。`dist/` 被 Git 忽略，构建和 ZIP 脚本都不会自动发布。

## 致谢与许可证

感谢 [janten/dpt-rp1-py](https://github.com/janten/dpt-rp1-py) 与 [Electron](https://www.electronjs.org/)。本项目通过独立的 `dptrp1` CLI 子进程通信，不冒充上游作者，也不主张拥有上游代码版权。发行版中的 Python 组件及依赖许可证收录于 App 内的 `Contents/Resources/dptrp1/THIRD_PARTY_LICENSES/`。

本项目采用 [MIT License](LICENSE)。Sony 和 Digital Paper 是各自权利人的商标。本项目不包含 Sony 官方固件或 Sony 专有资源，且不是 Sony 官方产品。
