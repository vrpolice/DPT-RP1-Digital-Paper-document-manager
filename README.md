# Digital Paper Manager

<p align="center"><img src="assets/app-icon.png" width="160" alt="Digital Paper Manager app icon"></p>

English | [简体中文](README.zh-CN.md)

Digital Paper Manager is an open-source wireless document manager for the **Sony DPT-RP1** on **macOS** and **iOS (iPhone & iPad)**. Manage folders and transfer PDFs over your local Wi-Fi network without installing Sony's official desktop software.

> This is an independent community project. It is not an official Sony product and is not affiliated with or endorsed by Sony.

## Platforms at a Glance

| | macOS App | iOS App (iPhone & iPad) | Docker MCP Server (AI Agents) |
|---|---|---|---|
| **Location** | Repository root | [`ios/`](ios/README.md) | [`mcp/`](mcp/README.md) |
| **Stack** | Electron + bundled `dptrp1` CLI ([`janten/dpt-rp1-py`](https://github.com/janten/dpt-rp1-py)) | Native SwiftUI + Swift `DPTCore` (no Electron/Python) | Python + `FastMCP` (Streamable HTTP) + `dpt-rp1-py` |
| **Requirements** | Apple Silicon Mac (arm64) | iOS 17.0+, Xcode + XcodeGen for source build | Docker (`linux/arm64` & `linux/amd64` on GHCR) |
| **Credentials** | Local `~/.dptrp1/` (`deviceid.dat`, `privatekey.dat`) | iOS Keychain (this-device-only) + TOFU TLS cert pinning | Mounts `~/.dptrp1/` read-only (reuses Mac credentials) |
| **Platform Highlights** | Finder drag-in upload & native File Promise one-step drag-out download | Quick Look PDF preview/share, import PDFs from WeChat/Files with destination folder picker | Send local PDFs, arXiv/HTTP URLs, or base64 PDFs to DPT-RP1 directly from Hermes / Claude / Cursor |

## Features

### Shared Across macOS & iOS
- **Automatic discovery**: Discovers DPT-RP1 devices via Bonjour/mDNS and saves updated IP addresses, with manual IP fallback
- **Built-in pairing**: Guides first-time Wi-Fi pairing with PIN verification
- **Full folder & PDF management**: Browse, create, rename, and delete folders; upload, download, and delete PDF documents
- **Delete safety**: Requires confirmation before every delete operation
- **Bilingual UI**: English and Simplified Chinese, following the system language

### macOS-Specific
- Self-contained release app with a bundled `dpt-rp1-py` runtime (no separate Python or pipx required; an external `dptrp1` path can still be set in Settings)
- Drag PDFs from Finder directly into a folder to upload, and drag PDFs out to Finder in one step via native macOS File Promises
- Serial-assisted discovery and automatic backup/restore of `~/.dptrp1/` credentials on re-pairing

### iOS-Specific (iPhone & iPad)
- Pure Swift implementation of the Digital Paper pairing (DH/PBKDF2/HMAC/AES/RSA-2048) and HTTPS REST protocol (`DPTCore`)
- Tap any PDF to download and open in **Quick Look** (with system share/save to Files)
- **Open in Digital Paper**: Send PDFs from WeChat, Files, or other apps directly to Digital Paper and choose any destination folder
- **Import Mac credentials**: Optionally import `deviceid.dat` and `privatekey.dat` from `~/.dptrp1/` via the Files app

> Only the Sony DPT-RP1 has been verified; other Digital Paper / Quaderno models are untested.

---

## macOS App

### Installation and Gatekeeper

Download the ZIP from GitHub Releases, extract it, and move **Digital Paper Manager.app** to Applications. The release build uses an ad-hoc signature and is **not notarized by Apple**. On first launch, Control-click the app in Finder and choose **Open**.

### Building from Source

```bash
npm install
npm test
npm run build:mac
```

Source builds require Node.js/npm, Python 3, Xcode Command Line Tools, Node N-API headers, and network access (build-time only; the target Mac does not need them). The app is written to `dist/Digital Paper Manager.app`.

Run `npm run release:zip` to create `dist/Digital-Paper-Manager-mac-arm64.zip` locally for manual upload to GitHub Releases. No build script publishes automatically.

---

## iOS App (iPhone & iPad)

See [`ios/README.md`](ios/README.md) for full details.

### Option 1: Install via SideStore / AltStore (No Mac or Xcode Required)

> **Why not the App Store?** Apple charges **\$99/year** for the Apple Developer Program just to distribute an app on the App Store or TestFlight. For an independent, completely free, open-source community tool with no ads or monetization, paying \$99 every single year just to give software away is unreasonably steep. Until that changes, distributing an unsigned `.ipa` via a SideStore / AltStore source is the cleanest free alternative.

1. Install [SideStore](https://sidestore.io/) (or [AltStore](https://altstore.io/)) on your iPhone/iPad.
2. Open **SideStore → Sources → `+`** and add this repository's source URL:
   ```text
   https://raw.githubusercontent.com/vrpolice/DPT-RP1-Digital-Paper-document-manager/main/sidestore-source.json
   ```
3. Find **Digital Paper** in the source and tap **GET** to install. Future updates will appear automatically in SideStore.
4. With a free Apple ID, sideloaded apps need a quick refresh every 7 days (turn on LocalDevVPN on Wi-Fi and tap Refresh, or set up a weekly iOS Shortcuts automation to do it automatically).

> The `.ipa` distributed via GitHub Releases is **unsigned** and built automatically on GitHub Actions; it contains no personal Apple ID, certificate, or provisioning profile. SideStore / AltStore signs it locally with your own Apple ID during installation.

### Option 2: Build from Source with Xcode

#### Prerequisites
- Full **Xcode** (iOS 17.0+ SDK)
- **XcodeGen** (`brew install xcodegen`)
- An Apple ID (a free Personal Team works for local installation on your own iPhone/iPad; a paid Apple Developer account is required for TestFlight / App Store distribution)

#### Build and Run on Device

```bash
cd ios
xcodegen generate
open DigitalPaperManager.xcodeproj
```

1. In Xcode, select the **DigitalPaperManager** target → **Signing & Capabilities** → choose your Team. If `com.vrpolice.digital-paper-manager` is unavailable for your account, change the Bundle Identifier.
2. Connect your iPhone/iPad, enable **Settings → Privacy & Security → Developer Mode**, and press **⌘R**.
3. On first launch, trust your developer certificate under **Settings → General → VPN & Device Management**, and allow **Local Network** access when prompted.

> `ios/DigitalPaperManager.xcodeproj` is ignored by git so personal signing settings (such as your Apple Team ID) are never committed.

### Sending PDFs from WeChat or Other Apps
Open a PDF in WeChat → tap **`...`** → **Open in Other App** → scroll right (or tap **More**) and choose **Digital Paper**. The app opens a destination folder picker showing all folders on your Digital Paper so you can upload directly to the folder you want.

---

## Docker MCP Server (Hermes / AI Agents)

See [`mcp/README.md`](mcp/README.md) for full details.

The [`mcp/`](mcp/) directory provides an always-on Streamable HTTP MCP Server packaged as a multi-arch Docker image (`ghcr.io/vrpolice/dpt-rp1-mcp:latest`) so AI assistants such as **Hermes Agent**, **Claude**, or **Cursor** can browse folders and send PDFs (local files, direct PDF/arXiv URLs, or base64 payloads) to your Sony DPT-RP1 over the local network while reusing your existing `~/.dptrp1/` credentials.

```bash
cd mcp
cp .env.example .env
docker compose pull && docker compose up -d
```

---

## Connection, Pairing, and Network

### First-Time Pairing
1. Connect your Mac or iPhone and the Digital Paper to the same Wi-Fi network.
2. Turn Wi-Fi off and on again on the Digital Paper (the discovery/pairing window is usually open for only a few minutes).
3. Open **Settings**, search the local network (or enter the device IP manually), and start pairing.
4. Enter the PIN displayed on the Digital Paper screen.

### Using Both Mac and iPhone Together
Some DPT-RP1 firmware versions allow multiple paired clients, while others may overwrite an older pairing. If pairing one device causes the other to fail authentication, share the same credentials: copy `deviceid.dat` and `privatekey.dat` from `~/.dptrp1/` on your Mac to the Files app (e.g. iCloud Drive), then use **Settings → Import Credentials from Mac** in the iOS app.

### Corporate Network Limitations
Corporate Wi-Fi often blocks mDNS or enables client isolation. Enter the device IP manually when discovery fails; if the IP is still unreachable, ask your network administrator to allow device-to-device traffic.

---

## Privacy and Security

- **Local-only**: All file transfers and device communications stay on your local Wi-Fi network. Neither app contains analytics, tracking, ads, or remote servers.
- **Credential storage**:
  - macOS stores config and credentials in `~/.dptrp1/`.
  - iOS stores credentials in the Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`) and pins the device's TLS certificate on first successful connection (TOFU).
- **No private data in repo**: Never attach `*.dat` files, configuration files, logs, or screenshots containing device information to public issues.

---

## Troubleshooting

- **Device not found**: Toggle Wi-Fi off and on on the Digital Paper, retry promptly, or enter its IP manually.
- **Authentication failed**: Ensure `deviceid.dat` and `privatekey.dat` come from the same pairing, or pair again.
- **iOS certificate mismatch warning**: If you replaced or reset the Digital Paper, choose **Forget This Device** in Settings and pair again.
- **Corporate network**: Check mDNS blocking and client isolation.
- **macOS Gatekeeper blocks launch**: Control-click the app in Finder and choose **Open**.

---

## Development and Testing

- **macOS tests**:
  ```bash
  npm test
  ```
  Uses documentation address `192.0.2.10` and fictional serial `5000000`; does not contact a real device.
- **iOS core checks** (DH key exchange, PBKDF2, HMAC, AES key wrap, RSA PEM signing, response decoding):
  ```bash
  cd ios/DPTCore
  swift run DPTCoreChecks
  ```

---

## Acknowledgements and License

Thanks to [janten/dpt-rp1-py](https://github.com/janten/dpt-rp1-py) and [Electron](https://www.electronjs.org/). The macOS app invokes `dptrp1` as a separate CLI process and bundles third-party licenses at `Contents/Resources/dptrp1/THIRD_PARTY_LICENSES/`. The iOS app implements the protocol independently in Swift.

This project, including the original application icon in `assets/`, is distributed under the [MIT License](LICENSE). Sony and Digital Paper are trademarks of their respective owners. The icon does not use Sony logos or proprietary Sony artwork. This project contains no official Sony firmware or proprietary Sony resources and is not an official Sony product.
